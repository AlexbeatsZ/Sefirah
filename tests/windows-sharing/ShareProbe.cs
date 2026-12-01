using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
[ComImport, Guid("a08ce4d0-fa25-44ab-b57c-c7b1c323e0b9"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface ExplorerCommand {
 [PreserveSig] int GetTitle(IntPtr items,out IntPtr title);
 [PreserveSig] int GetIcon(IntPtr items,out IntPtr icon);
 [PreserveSig] int GetToolTip(IntPtr items,out IntPtr tip);
 [PreserveSig] int GetCanonicalName(out Guid id);
 [PreserveSig] int GetState(IntPtr items,[MarshalAs(UnmanagedType.Bool)]bool slow,out uint state);
 [PreserveSig] int Invoke(IntPtr items,IntPtr context);
 [PreserveSig] int GetFlags(out uint flags);
 [PreserveSig] int EnumSubCommands(out IntPtr commands);
}
public static class ShareProbe {
 [DllImport("ole32.dll")] static extern int CoCreateInstance(ref Guid clsid,IntPtr outer,uint context,ref Guid iid,[MarshalAs(UnmanagedType.Interface)] out ExplorerCommand command);
 [DllImport("shell32.dll",CharSet=CharSet.Unicode)] static extern int SHParseDisplayName(string name,IntPtr context,out IntPtr pidl,uint mask,out uint attrs);
 [DllImport("shell32.dll")] static extern int SHCreateShellItemArrayFromIDLists(uint count,IntPtr[] pidls,out IntPtr array);
 [DllImport("user32.dll")] static extern bool EnumWindows(EnumCallback callback,IntPtr data);
 delegate bool EnumCallback(IntPtr hwnd,IntPtr data);
 [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hwnd);
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd,out uint pid);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr hwnd,StringBuilder name,int max);
 [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hwnd,int command);
 [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd,uint msg,IntPtr wp,IntPtr lp);
 public static string[] Windows(int processId) {
  var windows=new List<string>();EnumWindows((h,d)=>{uint p;GetWindowThreadProcessId(h,out p);if(p==processId&&IsWindowVisible(h)){var n=new StringBuilder(512);GetWindowText(h,n,512);windows.Add(h.ToInt64()+"|"+n);}return true;},IntPtr.Zero);return windows.ToArray();
 }
 public static uint Run(string[] paths,bool invoke) {
  Guid clsid=new Guid("4d70a2ae-01d3-4c2a-b3d6-b3d72f6d59da"), iid=typeof(ExplorerCommand).GUID;
  ExplorerCommand command;Marshal.ThrowExceptionForHR(CoCreateInstance(ref clsid,IntPtr.Zero,4,ref iid,out command));
  var pidls=new List<IntPtr>();IntPtr items=IntPtr.Zero;
  try{
   foreach(var path in paths){IntPtr pidl;uint attrs;Marshal.ThrowExceptionForHR(SHParseDisplayName(path,IntPtr.Zero,out pidl,0,out attrs));pidls.Add(pidl);}
   Marshal.ThrowExceptionForHR(SHCreateShellItemArrayFromIDLists((uint)pidls.Count,pidls.ToArray(),out items));
   uint state;Marshal.ThrowExceptionForHR(command.GetState(items,true,out state));
   if(invoke)Marshal.ThrowExceptionForHR(command.Invoke(items,IntPtr.Zero));return state;
  } finally {if(items!=IntPtr.Zero)Marshal.Release(items);foreach(var p in pidls)Marshal.FreeCoTaskMem(p);Marshal.ReleaseComObject(command);}
 }
}
