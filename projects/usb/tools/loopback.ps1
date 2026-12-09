param(
    [ValidateRange(1,1000000)][int]$Rounds = 10,
    [ValidateRange(0,64)][int]$Size = 0,
    [ValidateRange(0,10000)][int]$DelayMs = 250,
    [switch]$Quiet
)
$ErrorActionPreference = 'Stop'
$source = @'
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

public static class PglUsbLoopback {
    static readonly Guid InterfaceGuid = new Guid("8D372D73-41DF-4B81-B62D-972E3C9B0771");
    const byte EpOut=0x01, EpIn=0x81;
    [StructLayout(LayoutKind.Sequential)]
    struct SP_DEVICE_INTERFACE_DATA {
        public int cbSize;
        public Guid InterfaceClassGuid;
        public int Flags;
        public IntPtr Reserved;
    }
    [DllImport("setupapi.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern IntPtr SetupDiGetClassDevsW(ref Guid guid, IntPtr enumerator, IntPtr hwnd, uint flags);
    [DllImport("setupapi.dll", SetLastError=true)]
    static extern bool SetupDiEnumDeviceInterfaces(IntPtr set, IntPtr device, ref Guid guid, uint index, ref SP_DEVICE_INTERFACE_DATA data);
    [DllImport("setupapi.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern bool SetupDiGetDeviceInterfaceDetailW(IntPtr set, ref SP_DEVICE_INTERFACE_DATA data, IntPtr detail, uint size, out uint required, IntPtr device);
    [DllImport("setupapi.dll", SetLastError=true)]
    static extern bool SetupDiDestroyDeviceInfoList(IntPtr set);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern SafeFileHandle CreateFileW(string name, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);
    [DllImport("winusb.dll", SetLastError=true)]
    static extern bool WinUsb_Initialize(SafeFileHandle device, out IntPtr handle);
    [DllImport("winusb.dll", SetLastError=true)]
    static extern bool WinUsb_Free(IntPtr handle);
    [DllImport("winusb.dll", SetLastError=true)]
    static extern bool WinUsb_SetPipePolicy(IntPtr handle, byte pipe, uint policy, uint length, ref uint value);
    [DllImport("winusb.dll", SetLastError=true)]
    static extern bool WinUsb_WritePipe(IntPtr handle, byte pipe, byte[] buffer, uint length, out uint transferred, IntPtr overlapped);
    [DllImport("winusb.dll", SetLastError=true)]
    static extern bool WinUsb_ReadPipe(IntPtr handle, byte pipe, [Out] byte[] buffer, uint length, out uint transferred, IntPtr overlapped);

    static Exception Error(string step) {
        int code=Marshal.GetLastWin32Error();
        return new Win32Exception(code, step+" (Win32 "+code+"): "+new Win32Exception(code).Message);
    }
    static string FindDevice() {
        Guid g=InterfaceGuid;
        IntPtr set=SetupDiGetClassDevsW(ref g, IntPtr.Zero, IntPtr.Zero, 0x12);
        if(set==new IntPtr(-1)) throw Error("SetupDiGetClassDevs");
        try {
            string found=null;
            for(uint index=0;;index++) {
                SP_DEVICE_INTERFACE_DATA d=new SP_DEVICE_INTERFACE_DATA();
                d.cbSize=Marshal.SizeOf(typeof(SP_DEVICE_INTERFACE_DATA));
                if(!SetupDiEnumDeviceInterfaces(set,IntPtr.Zero,ref g,index,ref d)) {
                    if(Marshal.GetLastWin32Error()==259) break;
                    throw Error("SetupDiEnumDeviceInterfaces");
                }
                uint required;
                bool ok=SetupDiGetDeviceInterfaceDetailW(set,ref d,IntPtr.Zero,0,out required,IntPtr.Zero);
                if(!ok && Marshal.GetLastWin32Error()!=122) throw Error("Get interface size");
                if(required<8) throw new Exception("Invalid interface detail size");
                IntPtr p=Marshal.AllocHGlobal(checked((int)required));
                try {
                    Marshal.WriteInt32(p,IntPtr.Size==8 ? 8 : 6);
                    if(!SetupDiGetDeviceInterfaceDetailW(set,ref d,p,required,out required,IntPtr.Zero))
                        throw Error("Get interface path");
                    string path=Marshal.PtrToStringUni(IntPtr.Add(p,4));
                    if(path.IndexOf("VID_1209&PID_0001",StringComparison.OrdinalIgnoreCase)<0) continue;
                    if(found!=null) throw new Exception("Multiple matching FPGA devices; connect only one.");
                    found=path;
                } finally { Marshal.FreeHGlobal(p); }
            }
            if(found==null) throw new Exception("PGL50G WinUSB interface not found.");
            return found;
        } finally { SetupDiDestroyDeviceInfoList(set); }
    }
    public static void Run(int rounds,int fixedSize,int delayMs,bool quiet) {
        string path=FindDevice();
        Console.WriteLine("DEVICE "+path);
        // WinUSB requires a file handle opened with FILE_FLAG_OVERLAPPED,
        // even when individual WinUSB calls use synchronous NULL OVERLAPPED.
        using(SafeFileHandle file=CreateFileW(path,0xc0000000u,3,IntPtr.Zero,3,0x40000080u,IntPtr.Zero)) {
            if(file.IsInvalid) throw Error("CreateFile");
            IntPtr h;
            if(!WinUsb_Initialize(file,out h)) throw Error("WinUsb_Initialize");
            try {
                uint timeout=500;
                if(!WinUsb_SetPipePolicy(h,EpOut,3,4,ref timeout)) throw Error("OUT timeout policy");
                if(!WinUsb_SetPipePolicy(h,EpIn,3,4,ref timeout)) throw Error("IN timeout policy");
                // Disable automatic extra OUT ZLPs: one mailbox per write.
                uint zero=0;
                if(!WinUsb_SetPipePolicy(h,EpOut,1,1,ref zero)) throw Error("SHORT_PACKET_TERMINATE policy");
                int[] sizes={1,7,16,32,63,64,64,64};
                Random rng=new Random(3588);
                long total=0;
                int completed=0;
                Console.WriteLine("MODE: sequential verified loopback, delay={0} ms, quiet={1}",delayMs,quiet);
                Stopwatch timer=Stopwatch.StartNew();
                try {
                for(int i=0;i<rounds;i++) {
                    int n=fixedSize==0 ? sizes[i%sizes.Length] : fixedSize;
                    if(!quiet) Console.WriteLine("START round {0}/{1} len={2}",i+1,rounds,n);
                    byte[] send=new byte[n], recv=new byte[n];
                    rng.NextBytes(send);
                    if(i%8==6) for(int j=0;j<n;j++) send[j]=0xff;
                    if(i%8==7) for(int j=0;j<n;j++) send[j]=0x00;
                    uint count;
                    if(!WinUsb_WritePipe(h,EpOut,send,(uint)n,out count,IntPtr.Zero))
                        throw Error("OUT round "+(i+1)+" size "+n);
                    if(count!=(uint)n) throw new Exception("Short OUT round "+(i+1)+": "+count+"/"+n);
                    if(!WinUsb_ReadPipe(h,EpIn,recv,(uint)n,out count,IntPtr.Zero))
                        throw Error("IN round "+(i+1)+" size "+n);
                    if(count!=(uint)n) throw new Exception("Short IN round "+(i+1)+": "+count+"/"+n);
                    for(int j=0;j<n;j++) if(send[j]!=recv[j])
                        throw new Exception(String.Format("Mismatch round {0}, byte {1}: sent {2:X2}, received {3:X2}",i+1,j,send[j],recv[j]));
                    total+=n;
                    completed++;
                    if(!quiet) Console.WriteLine("PASS round {0}/{1} len={2}",i+1,rounds,n);
                    if(delayMs>0 && i+1<rounds) System.Threading.Thread.Sleep(delayMs);
                }
                } finally {
                    timer.Stop();
                    double seconds=Math.Max(timer.Elapsed.TotalSeconds,0.000001);
                    Console.WriteLine("{0}: {1}/{2} verified round trips, {3} bytes each direction, {4:F3} s",completed==rounds?"PASS":"INCOMPLETE",completed,rounds,total,timer.Elapsed.TotalSeconds);
                    Console.WriteLine("Verified OUT: {0:F2} KiB/s; IN: {0:F2} KiB/s",total/1024.0/seconds,total/1024.0/seconds);
                    Console.WriteLine("Aggregate OUT+IN: {0:F2} KiB/s ({1:F3} Mbit/s)",2.0*total/1024/seconds,16.0*total/1000000/seconds);
                    Console.WriteLine("Round trips/s: {0:F1}",completed/seconds);
                    Console.WriteLine("Rates use completed verified payload only, over total elapsed time; sequential round trips, not bus saturation.");
                }
            } finally { WinUsb_Free(h); }
        }
    }
}
'@
Add-Type -TypeDefinition $source -Language CSharp
[PglUsbLoopback]::Run($Rounds,$Size,$DelayMs,[bool]$Quiet)
