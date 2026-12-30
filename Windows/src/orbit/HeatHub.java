package orbit;

import java.awt.event.HierarchyEvent;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.Supplier;
import javax.swing.*;
import javax.swing.Timer;

/** One reader for every temperature card. It runs only while a card is on
 * screen and asks as a normal user, never as an administrator. The graphics
 * driver reports the chip itself. Windows reports a thermal zone of the
 * firmware, which is not the processor and is never called that. */
final class HeatHub {
    /** Degrees Celsius. NaN means that the computer gave no measurement. */
    record Reading(double gpu,double limit,int fan,double zone,double load){
        boolean any(){return !Double.isNaN(gpu)||!Double.isNaN(zone);}
        double value(boolean graphics){return graphics?gpu:zone;}
        Reading withLoad(double share){return new Reading(gpu,limit,fan,zone,share);}
    }
    record Sample(long time,Reading reading){}
    interface Source {
        Reading read() throws IOException;
        void close();
    }
    static final int WINDOW=300_000,INTERVAL=5000;
    static final HeatHub shared=new HeatHub(Worker::new,()->ToolVisual.sample("cpu")[0]);

    private final Map<Tools.Card,Runnable> visible=new IdentityHashMap<>();
    private final Deque<Sample> samples=new ArrayDeque<>();
    private final Supplier<Source> connector;
    private final Supplier<Double> load;
    private final Timer next=new Timer(INTERVAL,e->request());
    private SwingWorker<Reading,Void> job;
    private Source source;
    private long version;
    private int failures;
    private boolean hidden;

    HeatHub(Supplier<Source> connector,Supplier<Double> load){
        this.connector=connector;this.load=load;next.setRepeats(false);
    }
    void watch(Tools.Card c,Runnable changed){
        if(c.preview)return;
        c.addHierarchyListener(e->{
            if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)==0)return;
            if(c.isShowing()&&!c.closed())join(c,changed);else leave(c);
        });
        if(c.isShowing()&&!c.closed())join(c,changed);
    }
    void join(Tools.Card c,Runnable changed){
        if(c.preview||visible.put(c,changed)!=null)return;
        failures=0;changed.run();schedule(0);
    }
    void leave(Tools.Card c){if(visible.remove(c)!=null&&visible.isEmpty())stop();}
    void privacy(boolean locked){
        if(!SwingUtilities.isEventDispatchThread()){SwingUtilities.invokeLater(()->privacy(locked));return;}
        hidden=locked;
        if(locked)stop();else schedule(0);
    }
    private void stop(){
        version++;next.stop();
        if(source!=null){source.close();source=null;}
    }
    private void schedule(int delay){
        if(hidden||visible.isEmpty()||job!=null)return;
        next.setInitialDelay(delay);next.restart();
    }
    /** Three failures in a row end the attempts until a card appears again. */
    boolean failed(){return failures>=3;}
    void retry(){if(failed()){failures=0;schedule(0);}}
    List<Sample> samples(){return List.copyOf(samples);}
    Reading latest(){return samples.isEmpty()?null:samples.peekLast().reading;}

    private void request(){
        if(hidden||visible.isEmpty()||job!=null||failed())return;
        if(source==null)source=connector.get();
        long token=version;Source reader=source;
        job=new SwingWorker<>(){
            @Override protected Reading doInBackground() throws IOException {
                Reading reading=reader.read();
                // Without a sensor the card shows a value that is real.
                return reading.any()?reading:reading.withLoad(load.get());
            }
            @Override protected void done(){
                job=null;
                if(token!=version){schedule(0);return;}
                try{accept(get(),System.currentTimeMillis());failures=0;}
                catch(Exception failure){
                    failures++;
                    if(source!=null){source.close();source=null;}
                }
                visible.values().forEach(Runnable::run);
                if(!failed())schedule(INTERVAL);
            }
        };
        job.execute();
    }
    void accept(Reading reading,long now){
        if(!samples.isEmpty()&&now<samples.peekLast().time)samples.clear();
        samples.addLast(new Sample(now,reading));
        while(now-samples.peekFirst().time>WINDOW)samples.removeFirst();
    }

    /** graphics temperature:warning:fan, comma separated | zone kelvin:tenths */
    static Reading parse(String line) throws IOException {
        String[] parts=line.split("\\|",-1);
        if(parts.length!=3||!parts[0].equals("heat")||line.length()>2000)throw new IOException("heat");
        double gpu=Double.NaN,limit=Double.NaN,zone=Double.NaN;int fan=0;
        try{
            for(String row:parts[1].split(",")){
                if(row.isEmpty())continue;
                long[] n=numbers(row,3);double celsius=n[0]/10.;
                // Drivers without a sensor answer zero.
                if(!(celsius>0&&celsius<=130)||celsius<=gpu)continue;
                gpu=celsius;limit=n[1]>=500&&n[1]<=1300?n[1]/10.:Double.NaN;
                fan=n[2]>0&&n[2]<=20_000?(int)n[2]:0;
            }
            for(String row:parts[2].split(",")){
                if(row.isEmpty())continue;
                long[] n=numbers(row,2);double celsius=n[1]>0?n[1]/10.-273.15:n[0]-273.15;
                if(celsius>5&&celsius<=130&&!(celsius<=zone))zone=Math.round(celsius*10)/10.;
            }
        }catch(NumberFormatException invalid){throw new IOException("heat");}
        return new Reading(gpu,limit,fan,zone,-1);
    }
    private static long[] numbers(String row,int count) throws IOException {
        String[] parts=row.split(":",-1);
        if(parts.length!=count)throw new IOException("heat");
        long[] result=new long[count];
        for(int i=0;i<count;i++)result[i]=Long.parseLong(parts[i]);
        return result;
    }

    // Java passes this as one argument, so it contains no double quotes. The
    // structures and query numbers 62 and 63 come from d3dkmthk.h.
    static final String SCRIPT="""
        $ErrorActionPreference='Stop'
        $ProgressPreference='SilentlyContinue'
        $code=@'
        using System;
        using System.Runtime.InteropServices;
        using System.Text;
        public static class OrbitHeat {
          [StructLayout(LayoutKind.Sequential)] struct Info { public uint Handle; public uint Low; public int High; public uint Sources; public int Regions; }
          [StructLayout(LayoutKind.Sequential)] struct Adapters { public uint Count; public IntPtr Items; }
          [StructLayout(LayoutKind.Sequential)] struct Query { public uint Handle; public int Type; public IntPtr Data; public uint Size; }
          [StructLayout(LayoutKind.Sequential)] struct Perf { public uint Index; public ulong A; public ulong B; public ulong C; public ulong D; public ulong E; public uint Fan; public uint Power; public uint Temperature; public byte State; }
          [StructLayout(LayoutKind.Sequential)] struct Caps { public uint Index; public ulong A; public ulong B; public uint Fan; public uint Max; public uint Warning; }
          [DllImport(~gdi32.dll~)] static extern int D3DKMTEnumAdapters2(ref Adapters list);
          [DllImport(~gdi32.dll~)] static extern int D3DKMTQueryAdapterInfo(ref Query query);
          [DllImport(~gdi32.dll~)] static extern int D3DKMTCloseAdapter(ref uint handle);
          static object Ask(uint handle, int type, object value) {
            int size = Marshal.SizeOf(value);
            IntPtr data = Marshal.AllocHGlobal(size);
            try {
              Marshal.StructureToPtr(value, data, false);
              Query query = new Query();
              query.Handle = handle; query.Type = type; query.Data = data; query.Size = (uint)size;
              return D3DKMTQueryAdapterInfo(ref query) == 0 ? Marshal.PtrToStructure(data, value.GetType()) : null;
            } finally { Marshal.FreeHGlobal(data); }
          }
          public static string Read() {
            StringBuilder text = new StringBuilder();
            Adapters list = new Adapters();
            if (D3DKMTEnumAdapters2(ref list) != 0 || list.Count == 0 || list.Count > 32) return String.Empty;
            int size = Marshal.SizeOf(typeof(Info));
            list.Items = Marshal.AllocHGlobal(size * (int)list.Count);
            try {
              if (D3DKMTEnumAdapters2(ref list) != 0) return String.Empty;
              for (int i = 0; i < (int)list.Count; i++) {
                Info info = (Info)Marshal.PtrToStructure(new IntPtr(list.Items.ToInt64() + i * size), typeof(Info));
                try {
                  object perf = Ask(info.Handle, 62, new Perf());
                  if (perf == null || ((Perf)perf).Temperature == 0) continue;
                  object caps = Ask(info.Handle, 63, new Caps());
                  if (text.Length > 0) text.Append(',');
                  text.Append(((Perf)perf).Temperature).Append(':').Append(caps == null ? 0 : ((Caps)caps).Warning).Append(':').Append(((Perf)perf).Fan);
                } finally { D3DKMTCloseAdapter(ref info.Handle); }
              }
            } finally { Marshal.FreeHGlobal(list.Items); }
            return text.ToString();
          }
        }
        '@
        $graphics=$true
        try { Add-Type -TypeDefinition ($code.Replace([string][char]126,[string][char]34)) } catch { $graphics=$false }
        $misses=0
        while ($null -ne [Console]::ReadLine()) {
          $gpu=''
          $zones=''
          if ($graphics) { try { $gpu=[OrbitHeat]::Read() } catch { $graphics=$false } }
          if ($misses -lt 3) {
            try {
              $zones=@(Get-CimInstance -ClassName Win32_PerfFormattedData_Counters_ThermalZoneInformation -OperationTimeoutSec 5 | ForEach-Object { [string][long]$_.Temperature+':'+[string][long]$_.HighPrecisionTemperature }) -join ','
              $misses=0
            } catch { $misses++ }
          }
          [Console]::WriteLine('heat|'+$gpu+'|'+$zones)
        }
        """;

    private static final ScheduledExecutorService TIMEOUT=Executors.newSingleThreadScheduledExecutor(r->{
        Thread t=new Thread(r,"Orbit heat timeout");t.setDaemon(true);return t;
    });
    static final class Worker implements Source {
        private volatile boolean closed;
        private volatile Process process;
        private InputStream input;
        @Override public void close(){
            closed=true;
            Process p=process;if(p!=null)p.destroyForcibly();
        }
        @Override public Reading read() throws IOException {
            if(closed)throw new IOException();
            if(process==null){
                String root=System.getenv("SystemRoot");
                if(!System.getProperty("os.name","").startsWith("Windows")||root==null||!Path.of(root).isAbsolute())throw new IOException("Windows");
                Path shell=Path.of(root,"System32","WindowsPowerShell","v1.0","powershell.exe");
                process=new ProcessBuilder(shell.toString(),"-NoLogo","-NoProfile","-NonInteractive","-WindowStyle","Hidden","-Command",SCRIPT)
                    .redirectError(ProcessBuilder.Redirect.DISCARD).start();
                if(closed){close();throw new IOException();}
                input=new BufferedInputStream(process.getInputStream());
            }
            var timeout=TIMEOUT.schedule(this::close,20,TimeUnit.SECONDS);
            try{
                OutputStream pipe=process.getOutputStream();
                pipe.write("1\n".getBytes(StandardCharsets.US_ASCII));pipe.flush();
                return parse(MediaCard.readLine(input));
            }finally{timeout.cancel(false);}
        }
    }
}
