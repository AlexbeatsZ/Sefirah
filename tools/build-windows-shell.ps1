param([Parameter(Mandatory=$true)][string]$OutputDirectory, [string]$Architecture = 'x64')
$ErrorActionPreference = 'Stop'
$output = [IO.Path]::GetFullPath($OutputDirectory)
New-Item -ItemType Directory -Force $output | Out-Null
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$installation = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $installation) { throw 'MSVC C++ tools are required for the Explorer extension.' }
$vcvars = Join-Path $installation 'VC\Auxiliary\Build\vcvarsall.bat'
$source = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\src\Sefirah\Platforms\Windows\ShellExtension\share-command.cpp'))
$definition = [IO.Path]::ChangeExtension($source, '.def')
$arch = if ($Architecture -eq 'ARM64') { 'amd64_arm64' } else { 'amd64' }
$dll = Join-Path $output 'SefirahShellExtension.dll'
$object = Join-Path $output 'share-command.obj'
$library = Join-Path $output 'SefirahShellExtension.lib'
$batch = Join-Path $output 'compile-shell.cmd'
$commands = @(
    '@echo off',
    ('call "{0}" {1}' -f $vcvars,$arch),
    'if errorlevel 1 exit /b %errorlevel%',
    ('cl /nologo /std:c++17 /EHsc /W4 /WX /O2 /MT /LD /DUNICODE /D_UNICODE "{0}" /Fo"{1}" /link /DEF:"{2}" /OUT:"{3}" /IMPLIB:"{4}" shell32.lib shlwapi.lib ole32.lib advapi32.lib' -f $source,$object,$definition,$dll,$library),
    'exit /b %errorlevel%'
)
[IO.File]::WriteAllLines($batch, $commands, [Text.Encoding]::Default)
& $env:ComSpec /d /c $batch
if ($LASTEXITCODE -ne 0) { throw 'Explorer extension compilation failed.' }
