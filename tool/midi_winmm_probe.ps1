# Receive-only Windows diagnostic. No MIDI output, configuration or SysEx.
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Collections.Concurrent;
using System.Runtime.InteropServices;
using System.Threading;
public static class MidiLiveCheck {
 [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)] public struct Caps { public ushort mid,pid;public uint version;[MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)]public string name;public uint support;}
 delegate void Callback(IntPtr h,uint message,UIntPtr instance,UIntPtr data,UIntPtr time);
 [DllImport("winmm.dll")]static extern uint midiInGetNumDevs();
 [DllImport("winmm.dll",CharSet=CharSet.Unicode)]static extern uint midiInGetDevCapsW(UIntPtr id,out Caps caps,uint size);
 [DllImport("winmm.dll")]static extern uint midiInOpen(out IntPtr handle,uint id,Callback callback,UIntPtr instance,uint flags);
 [DllImport("winmm.dll")]static extern uint midiInStart(IntPtr handle);
 [DllImport("winmm.dll")]static extern uint midiInStop(IntPtr handle);
 [DllImport("winmm.dll")]static extern uint midiInClose(IntPtr handle);
 static ConcurrentQueue<string> packets=new ConcurrentQueue<string>();
 static Callback callback=(h,msg,id,data,time)=>{if(msg==0x3C3||msg==0x3CC)packets.Enqueue("port="+id+" data="+data.ToUInt64().ToString("X6")+" time="+time);};
 public static void Listen(){
  var handles=new List<IntPtr>();
  try{
   for(uint id=0;id<midiInGetNumDevs();id++){
    Caps c;midiInGetDevCapsW((UIntPtr)id,out c,(uint)Marshal.SizeOf<Caps>());
    if(c.name.IndexOf("launchkey",StringComparison.OrdinalIgnoreCase)<0)continue;
    IntPtr h;var code=midiInOpen(out h,id,callback,(UIntPtr)id,0x30000);
    Console.WriteLine(c.name+" open="+code);
    if(code==0){handles.Add(h);Console.WriteLine("start="+midiInStart(h));}
   }
   int total=0;
   for(int second=0;second<90;second++){
    Thread.Sleep(1000); string line;
    while(packets.TryDequeue(out line)){total++;Console.WriteLine(line);}
    if(second%10==0)Console.WriteLine("Windows packets="+total);
   }
   Console.WriteLine("FINAL Windows packets="+total);
  }finally{foreach(var h in handles){midiInStop(h);midiInClose(h);}}
 }
}
'@
[MidiLiveCheck]::Listen()
