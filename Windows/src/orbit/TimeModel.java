package orbit;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.time.*;
import java.util.*;

/** Millisecond precision. Ticks observe the clock without modifying saved state. */
final class TimeModel {
    final boolean focus, watch;
    final Properties data;
    final TimeHistory history;
    private long started, carried;
    private String segment;
    private boolean running, done;
    private int phase;
    private final List<Long> laps=new ArrayList<>();

    TimeModel(String kind, Properties data, TimeHistory history) {
        this.data=data;
        this.history=history;
        focus="pomodoro".equals(kind);
        watch="stopwatch".equals(kind);
        phase=focus ? (int)number("phase",0,0,7) : 0;
        carried=number("carried",0,0,watch ? Long.MAX_VALUE/2 : length());
        started=number("start",0,0,Long.MAX_VALUE/2);
        running="running".equals(data.getProperty("time.state"));
        done=!watch && !focus && "done".equals(data.getProperty("time.state"));
        segment=data.getProperty("time.segment","");
        if (running && studying() && !segment.matches("[a-f0-9-]{36}")) segment=UUID.randomUUID().toString();
        if (watch) {
            for (String item:data.getProperty("time.laps","").split(",")) {
                try {
                    long split=Long.parseLong(item);
                    if (split>lastSplit() && laps.size()<1000) laps.add(split);
                } catch (NumberFormatException ignored) {}
            }
        }
    }

    private long number(String key,long fallback,long min,long max) {
        try {
            long n=Long.parseLong(data.getProperty("time."+key,""));
            return n>=min && n<=max ? n:fallback;
        } catch (NumberFormatException ignored) {return fallback;}
    }

    static long parse(String input) {
        String[] parts=input.trim().split(":",-1);
        if (parts.length>3) throw new IllegalArgumentException();
        long seconds=0;
        for (int i=0;i<parts.length;i++) {
            if (!parts[i].matches("[0-9]{1,4}")) throw new IllegalArgumentException();
            int value=Integer.parseInt(parts[i]);
            if (i>0 && value>=60) throw new IllegalArgumentException();
            seconds=seconds*60+value;
        }
        if (parts.length==1) seconds*=60;
        if (seconds<1 || seconds>86400) throw new IllegalArgumentException();
        return seconds*1000;
    }
    private static String two(long value) {return (value<10 ? "0":"")+value;}
    static String clock(long ms,boolean stopwatch) {
        long s=stopwatch ? ms/1000:(ms+999)/1000;
        String main=(s>=3600 ? (s/3600)+":"+two(s/60%60):Long.toString(s/60))+":"+two(s%60);
        return stopwatch ? main+"."+two(ms/10%100) : main;
    }
    static String editable(long ms) {return ms%60000==0 ? Long.toString(ms/60000):clock(ms,false);}
    long duration(int i) {
        long minutes=focus ? (i==0 ? 25:i==1 ? 5:15):5;
        return number("duration"+i,minutes*60000,1000,86400000);
    }
    int stageIndex(){return !focus || phase%2==0?0:phase==7?2:1;}
    long length() {return duration(stageIndex());}
    /** Editing total duration must never discard completed study, change phase or restart a pause. */
    boolean updateDurations(long[] ms,long now){
        if(watch || ms.length!=(focus?3:1))return false;
        for(long value:ms)if(value<1000||value>86400000)return false;
        if(active() && (running && deadline()<=now || ms[stageIndex()]<=elapsed(now)))return false;
        if(done && ms[0]!=length())reset(now);
        for(int i=0;i<ms.length;i++)data.setProperty("time.duration"+i,Long.toString(ms[i]));
        return true;
    }
    long deadline() {return started+length()-carried;}
    long elapsed(long now) {
        long ms=carried+(running?Math.max(0,now-started):0);
        return watch ? ms : Math.min(ms,length());
    }
    long value(long now) {return watch ? elapsed(now) : length()-elapsed(now);}
    boolean studying() {return focus && phase%2==0;}
    String topic() {
        String value=data.getProperty("time.label","").strip();
        return value.isBlank() && focus ? "Odak":value;
    }
    boolean running() {return running;}
    boolean done() {return done;}
    boolean active() {return running || (!done && carried>0);}
    int phase() {return phase;}
    String stage() {return studying()?"Odak":phase==7?"Uzun mola":"Mola";}
    List<Long> laps() {return Collections.unmodifiableList(laps);}
    private long lastSplit() {return laps.isEmpty()?0:laps.get(laps.size()-1);}
    boolean split(long now) {
        long value=elapsed(now);
        if (!watch || !running || value<=lastSplit() || laps.size()>=1000) return false;
        laps.add(value);
        data.setProperty("time.laps",data.getProperty("time.laps","")+(laps.size()==1?"":",")+value);
        return true;
    }

    private void store() {
        data.setProperty("time.state",running?"running":done?"done":"idle");
        data.setProperty("time.carried",Long.toString(carried));
        data.setProperty("time.start",Long.toString(started));
        data.setProperty("time.phase",Integer.toString(phase));
        if (running && studying()) data.setProperty("time.segment",segment);
        else data.remove("time.segment");
    }
    private void start(long now) {
        if (done) {done=false;carried=0;}
        started=now;
        running=true;
        if (studying()) segment=UUID.randomUUID().toString();
    }
    TimeHistory.Entry activeEntry(long now) {
        if (!running || !studying() || started>=now) return null;
        return new TimeHistory.Entry(segment,started,Math.min(now,deadline()),topic());
    }
    private void stop(long now) {
        if (!running) return;
        TimeHistory.Entry entry=activeEntry(now);
        if (entry!=null) history.save(entry);
        carried=elapsed(now);
        running=false;
    }
    void toggle(long now) {
        if (running) stop(now); else start(now);
        store();
    }
    void reset(long now) {
        stop(now);
        phase=0;carried=0;done=false;
        laps.clear();
        data.remove("time.laps");
        store();
    }
    void skip(long now) {
        if (!focus) return;
        boolean resume=running;
        stop(now);
        phase=(phase+1)%8;
        carried=0;
        if (resume) start(now);
        store();
    }
    /** Returns the finished deadline exactly once. No synthetic study time
     * is recorded for unattended phases after a long sleep or restart. */
    OptionalLong expire(long now) {
        if (watch || !running || now<deadline()) return OptionalLong.empty();
        long end=deadline();
        stop(end);
        if (focus) {
            phase=(phase+1)%8;
            carried=0;
            if (now-end<=5000 && Boolean.parseBoolean(data.getProperty("time.auto","true"))) start(now);
        } else done=true;
        store();
        return OptionalLong.of(end);
    }
    boolean audible(long end,long now) {return now>=end && now-end<=(focus?5000:60000);}
}

/** Append the actual start/end instants of completed segments only. Identifiers
 * make replay safe if the app exits between logging a segment and saving a card. */
final class TimeHistory {
    record Entry(String id,long from,long to,String topic) {}
    private final Path path;
    private final Map<String,Entry> entries=new LinkedHashMap<>();
    private final Set<String> pending=new LinkedHashSet<>();
    private boolean readError;

    TimeHistory(Path directory) {
        path=directory==null ? null:directory.resolve("focus-history.tsv");
        if (path==null) return;
        try {
            if (Files.exists(path)) try (var lines=Files.newBufferedReader(path,StandardCharsets.UTF_8)) {
                String line;
                while ((line=lines.readLine())!=null) {
                    try {
                        String[] p=line.split("\\t",4);
                        if (p.length!=4) {readError=true;continue;}
                        long from=Long.parseLong(p[1]), to=Long.parseLong(p[2]);
                        if (from<0 || to<=from || to-from>86400000L) {readError=true;continue;}
                        entries.put(p[0],new Entry(p[0],from,to,p[3]));
                    } catch (NumberFormatException invalid) {readError=true;}
                }
            }
        } catch (IOException | SecurityException ex) {readError=true;}
    }
    List<String> recent() {
        LinkedHashSet<String> names=new LinkedHashSet<>();
        for (Entry e:entries.values()) {names.remove(e.topic());names.add(e.topic());}
        ArrayList<String> list=new ArrayList<>(names);
        Collections.reverse(list);
        return list.subList(0,Math.min(20,list.size()));
    }
    boolean warning() {return readError || !pending.isEmpty();}
    void save(Entry item) {
        if (entries.putIfAbsent(item.id(),item)==null) pending.add(item.id());
        flush();
    }
    boolean flush() {
        if (pending.isEmpty()) return true;
        if (path==null) return false;
        try {
            Files.createDirectories(path.getParent());
            Iterator<String> it=pending.iterator();
            while (it.hasNext()) {
                Entry e=entries.get(it.next());
                String topic=e.topic().replaceAll("[\\r\\n\\t]"," ");
                String line=e.id()+"\t"+e.from()+"\t"+e.to()+"\t"+topic+"\n";
                Files.writeString(path,line,StandardCharsets.UTF_8,StandardOpenOption.CREATE,StandardOpenOption.APPEND);
                it.remove();
            }
        } catch (IOException | SecurityException ignored) { /* retain unsaved rows for retry */ }
        return pending.isEmpty();
    }
    Map<String,Long> totals(LocalDate day,ZoneId zone,Collection<TimeModel> live,long now) {
        long start=day.atStartOfDay(zone).toInstant().toEpochMilli();
        long end=day.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli();
        var result=new TreeMap<String,Long>();
        for (Entry entry:entries.values()) add(result,entry,start,end);
        for (TimeModel model:live) {
            Entry entry=model.activeEntry(now);
            if (entry!=null && !entries.containsKey(entry.id())) add(result,entry,start,end);
        }
        return result;
    }
    private static void add(Map<String,Long> result,Entry e,long start,long end) {
        long duration=Math.min(end,e.to())-Math.max(start,e.from());
        if (duration>0) result.merge(e.topic(),duration,Long::sum);
    }
}
