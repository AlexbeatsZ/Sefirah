param([ValidateSet('Validate','Invoke','Snapshot','Cancel','Hide','Stop','Send','Settings','SystemShare','PickTarget')][string]$Action='Validate',[switch]$Interactive)
$ErrorActionPreference='Stop'
$stage=Join-Path $env:LOCALAPPDATA 'Temp\.agents\sefirah-windows-sharing'
New-Item -ItemType Directory -Force $stage | Out-Null
$receipt=Join-Path $stage ('test-'+$Action+'.json')
if(-not $Interactive){
 Remove-Item -LiteralPath $receipt -Force -ErrorAction SilentlyContinue
 $task='SefirahShareTest'+$Action
 $principal=New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
 $command=New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -ExecutionPolicy Bypass -File "'+$PSCommandPath+'" -Action '+$Action+' -Interactive')
 Register-ScheduledTask -TaskName $task -Action $command -Principal $principal -Force | Out-Null
 try{
  Start-ScheduledTask -TaskName $task
  $deadline=(Get-Date).AddSeconds(50)
  while(-not(Test-Path $receipt)){if((Get-Date)-gt $deadline){throw 'UI test timed out'};Start-Sleep -Milliseconds 500}
  $content=[IO.File]::ReadAllText($receipt)
  $parsed=$content|ConvertFrom-Json
  $parsed|Select-Object ok,action,host,detail,windows,requests,error|ConvertTo-Json -Depth 6 -Compress
  if(-not $parsed.ok){throw 'UI test failed'}
 }finally{Unregister-ScheduledTask -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue}
 exit
}
try{
 Add-Type -Path (Join-Path $PSScriptRoot 'ShareProbe.cs')
 Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
 $package=Get-AppxPackage AlexbeatsZ.Sefirah
 $state=Join-Path $env:LOCALAPPDATA ('Packages\'+$package.PackageFamilyName+'\LocalState')
 $marker=Join-Path $state 'WindowsShareMenu.disabled'
 $file=Join-Path $stage ('share-'+[char]0x4e2d+[char]0x6587+'.txt')
 $file2=Join-Path $stage 'share-second.txt'
 [IO.File]::WriteAllText($file,'Sefirah Windows sharing acceptance - Unicode filename.')
 [IO.File]::WriteAllText($file2,'Sefirah Windows sharing acceptance - second file.')
 $detail=@{}
 switch($Action){
 'Validate'{
  $wasDisabled=Test-Path $marker
  try{
   Remove-Item $marker -Force -ErrorAction SilentlyContinue
   $enabled=[ShareProbe]::Run(@($file,$file2),$false)
   if($enabled -ne 0){throw "Enabled command state=$enabled"}
   [IO.File]::WriteAllText($marker,'')
   $disabled=[ShareProbe]::Run(@($file),$false)
   if($disabled -ne 2){throw "Disabled command state=$disabled"}
   Remove-Item $marker -Force
   $folder=[ShareProbe]::Run(@($stage),$false)
   if($folder -ne 2){throw "Folder command state=$folder"}
   Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem
   $archive=Join-Path $stage 'share-archive.zip'
   Remove-Item $archive -Force -ErrorAction SilentlyContinue
   $zip=[IO.Compression.ZipFile]::Open($archive,[IO.Compression.ZipArchiveMode]::Create)
   $zip.CreateEntry('sample.txt')|Out-Null
   $zip.Dispose()
   $archiveState=[ShareProbe]::Run(@($archive),$false)
   if($archiveState -ne 0){throw "Archive file command state=$archiveState"}
   $detail=@{enabled=$enabled;disabled=$disabled;folder=$folder;archive=$archiveState;nativeCOM=$true}
  }finally{if($wasDisabled){[IO.File]::WriteAllText($marker,'')}else{Remove-Item $marker -Force -ErrorAction SilentlyContinue}}
 }
 'Invoke'{ $detail.state=[ShareProbe]::Run(@($file,$file2),$true);Start-Sleep -Seconds 6 }
 'Stop'{ Get-Process Sefirah -ErrorAction SilentlyContinue | Stop-Process -Force;Start-Sleep -Seconds 1 }
 'Hide'{ foreach($process in Get-Process Sefirah -ErrorAction SilentlyContinue){foreach($entry in [ShareProbe]::Windows($process.Id)){$parts=$entry.Split('|');if($parts[1]-eq 'Sefirah'){[ShareProbe]::ShowWindow([IntPtr][long]$parts[0],0)|Out-Null}}} }
 'Cancel'{
  foreach($process in Get-Process Sefirah -ErrorAction SilentlyContinue){foreach($entry in [ShareProbe]::Windows($process.Id)){$parts=$entry.Split('|');if($parts[1].StartsWith('Sefirah ')){[ShareProbe]::PostMessage([IntPtr][long]$parts[0],0x10,[IntPtr]::Zero,[IntPtr]::Zero)|Out-Null}}};Start-Sleep -Seconds 1
 }
 'Settings'{
  $label=([string][char]0x6587)+[char]0x4ef6+[char]0x53f3+[char]0x952e+[char]0x5206+[char]0x4eab
  $condition=New-Object System.Windows.Automation.AndCondition(
   (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty,$label)),
   (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))
  $control=[System.Windows.Automation.AutomationElement]::RootElement.FindFirst([System.Windows.Automation.TreeScope]::Descendants,$condition)
  if(-not $control){throw 'Settings toggle not found'}
  $toggle=$control.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
  if($toggle.Current.ToggleState -ne [System.Windows.Automation.ToggleState]::On){$toggle.Toggle()}
  $toggle.Toggle();Start-Sleep -Milliseconds 500
  if(-not(Test-Path $marker)){throw 'UI did not disable menu'}
  if([ShareProbe]::Run(@($file),$false)-ne 2){throw 'Disabled UI setting did not hide command'}
  $toggle.Toggle();Start-Sleep -Milliseconds 500
  if(Test-Path $marker){throw 'UI did not enable menu'}
  if([ShareProbe]::Run(@($file),$false)-ne 0){throw 'Enabled UI setting did not restore command'}
  $detail.settingsToggle=$true
 }
 'SystemShare'{ Start-Process (Join-Path $stage 'share-source.exe') -ArgumentList $file;Start-Sleep -Seconds 5 }
 'PickTarget'{
  $condition=New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty,'Sefirah')
  $matches=[System.Windows.Automation.AutomationElement]::RootElement.FindAll([System.Windows.Automation.TreeScope]::Descendants,$condition)
  $target=$matches|Where-Object {$_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button -or $_.Current.ControlType -eq [System.Windows.Automation.ControlType]::ListItem}|Select-Object -First 1
  if(-not $target){throw 'Sefirah system share target not found'}
  $target.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke();Start-Sleep -Seconds 6
 }
 'Send'{
  $condition=New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty,'Meta-Redmi K70')
  $device=[System.Windows.Automation.AutomationElement]::RootElement.FindFirst([System.Windows.Automation.TreeScope]::Descendants,$condition)
  if(-not $device){throw 'K70 checkbox not found'}
  $toggle=$device.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
  $toggle.Toggle()
  $window=[System.Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($device)
  while($window.Current.ControlType -ne [System.Windows.Automation.ControlType]::Window){$window=[System.Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($window)}
  $buttons=$window.FindAll([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))
  $button=$buttons|Where-Object {$_.Current.IsEnabled -and $_.Current.Name -match 'Start|\u5f00\u59cb'}|Select-Object -First 1
  if(-not $button){throw 'Send button not found'}
  $button.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke();Start-Sleep -Seconds 6
 }
 }
 $windows=@();$uia=@()
 foreach($process in Get-Process Sefirah,ShareHost,ShareExperienceHost,share-source -ErrorAction SilentlyContinue){
  foreach($entry in [ShareProbe]::Windows($process.Id)){
   $parts=$entry.Split('|');$windows+=@{pid=$process.Id;handle=$parts[0];title=$parts[1]}
   $root=[System.Windows.Automation.AutomationElement]::FromHandle([IntPtr][long]$parts[0])
   foreach($element in $root.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition)){
    $uia+=@{name=$element.Current.Name;type=$element.Current.ControlType.ProgrammaticName;id=$element.Current.AutomationId;enabled=$element.Current.IsEnabled}
   }
  }
 }
 if($Action -eq 'Invoke'){
  $own=@($windows|Where-Object {$_.title -like 'Sefirah*' -and $_.title -ne 'Sefirah system share test source'})
  if($own.Count -ne 1 -or $own[0].title -eq 'Sefirah'){throw 'Expected only the independent picker window'}
 }
 $requests=@(Get-ChildItem (Join-Path $state 'ShareRequests') -Filter '*.share' -ErrorAction SilentlyContinue).Count
 $result=@{ok=$true;action=$Action;host=$env:COMPUTERNAME;detail=$detail;windows=$windows;ui=$uia;requests=$requests}
}catch{$result=@{ok=$false;error=$_.Exception.Message;detail=$_.ScriptStackTrace}}
[IO.File]::WriteAllText($receipt,($result|ConvertTo-Json -Depth 8 -Compress),(New-Object Text.UTF8Encoding($false)))
