package orbit;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.channels.FileChannel;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.nio.file.StandardOpenOption;
import java.time.*;
import java.util.*;
import java.util.regex.Pattern;
import java.util.stream.Stream;

/** Millisecond precision. Ticks observe the clock without modifying saved state. */
final class TimeModel {
    final boolean focus, watch;
    final Properties data;
    final TimeHistory history;
    private long started, carried;
    private String segment;
    // The countdown uses a wall-clock deadline. Its local study log additionally requires observed activity.
    private long observedFrom,lastObservation;
    private boolean observing,shielded;
    private static final long MAX_GAP=5000L;
    private boolean running, done;
    // In-memory control generation, deliberately independent of the saved format.
    private long revision;
    long revision(){return revision;}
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
    /** Names the work from this moment on. The time before keeps its topic and the
     * deadline stays. Other capital letters are the same topic, so they end nothing. */
    void rename(String label,long now){
        boolean split=running&&studying()&&!StudyTopics.id(StudyTopics.named(label)).equals(StudyTopics.id(StudyTopics.named(topic())));
        if(split)stop(now);
        data.setProperty("time.label",label);
        if(split){start(now);store();}
    }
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
        revision++;
        data.setProperty("time.state",running?"running":done?"done":"idle");
        data.setProperty("time.carried",Long.toString(carried));
        data.setProperty("time.start",Long.toString(started));
        data.setProperty("time.phase",Integer.toString(phase));
        if (running && studying()) data.setProperty("time.segment",segment);
        else data.remove("time.segment");
    }
    private String segmentId(){
        String session=data.getProperty("time.session","");
        return (session.isEmpty()?"":session+"/")+UUID.randomUUID();
    }
    private void start(long now) {
        if (done) {done=false;carried=0;}
        started=now;
        running=true;
        if (studying()) {
            segment=segmentId();
            observedFrom=lastObservation=now;
        }
    }
    void attach(long now,boolean hidden){
        if(!focus)return;
        observing=true;shielded=hidden;lastObservation=now;
        // A restored timer may still be counting down. Its previous process was not observing the gap.
        observedFrom=Math.max(started,now);
        if(running&&studying()&&history.contains(segment))rotateSegment();
    }
    private void rotateSegment(){
        segment=segmentId();
        data.setProperty("time.segment",segment);
    }
    void observe(long now,boolean hidden){
        if(!observing)return;
        if(hidden!=shielded||now<lastObservation||now-lastObservation>MAX_GAP){
            checkpoint(now);
            shielded=hidden;
        }
        lastObservation=now;
    }
    void checkpoint(long now){
        if(!observing)return;
        var entry=activeEntry(now);
        if(entry!=null){history.save(entry);rotateSegment();}
        observedFrom=Math.max(started,now);
        lastObservation=now;
    }
    TimeHistory.Entry activeEntry(long now) {
        if (!running || !studying() || shielded) return null;
        long from=observing?observedFrom:started;
        long confirmed=observing && now-lastObservation>MAX_GAP?lastObservation:now;
        long to=Math.min(confirmed,deadline());
        return from<to?new TimeHistory.Entry(segment,from,to,topic()):null;
    }
    private void stop(long now) {
        if (!running) return;
        TimeHistory.Entry entry=activeEntry(now);
        if (entry!=null) history.save(entry);
        carried=elapsed(now);
        running=false;
    }
    // Restore elapsed time without claiming any unattended interval as study.
    void pauseRestored(long now){
        if(!running)return;
        carried=elapsed(now);
        running=false;
        store();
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
    private final NavigableMap<Long,List<Entry>> ending=new TreeMap<>();
    private long earliest=Long.MAX_VALUE;
    private boolean readError,blocked,recheck;
    /** Half a row stands in the file, and one was found at this start. */
    private boolean torn,lost;
    private StudyTopics.Palette colors;
    private List<Entry> open=List.of();

    TimeHistory(Path directory) {
        path=directory==null ? null:directory.resolve("focus-history.tsv");
        if (path==null) return;
        try {
            for(var line:lines()){
                if(line.row!=null)load(line.row);
                else if(line.cut)torn=lost=true;
                else if(line.raw.length>0)readError=true;
                if(!line.intact)torn=true;
            }
        } catch (IOException | SecurityException ex) {readError=blocked=true;}
    }
    // The start of a row as it is written, up to the tab before its topic.
    private static final String UUID="[0-9a-f-]{36}";
    private static final Pattern START=Pattern.compile("[0-9a-f-]{0,36}|"+UUID+"/[0-9a-f-]{0,36}|"+UUID+"(?:/"+UUID+")?(?:\\t\\d{0,19}){1,2}");
    /** One line with its own bytes. A power cut or a full disk can leave half
     * a row, zero bytes behind it, or half a letter. */
    private static final class Line {
        final byte[] raw,end;
        final Entry row;
        /** Not a row, and nothing but the beginning of one. */
        final boolean cut;
        /** The bytes say exactly what was read from them. */
        final boolean intact;
        Line(byte[] raw,byte[] end){
            this.raw=raw;this.end=end;
            String text=new String(raw,StandardCharsets.UTF_8);
            boolean clean=Arrays.equals(raw,text.getBytes(StandardCharsets.UTF_8));
            String whole=text.replaceAll("^\0+|\0+$","");
            if(!clean)whole=whole.replaceAll("\ufffd+$","");
            row=parse(whole);
            cut=row==null&&raw.length>0&&(end.length==0||START.matcher(whole).matches());
            intact=clean&&whole.length()==text.length();
        }
        private static Entry parse(String text){
            String[] p=text.split("\t",4);
            if(p.length!=4||p[0].isBlank())return null;
            try{
                long from=Long.parseLong(p[1]),to=Long.parseLong(p[2]);
                return from<0||to<=from||to-from>86400000L?null:new Entry(p[0],from,to,p[3]);
            }catch(NumberFormatException invalid){return null;}
        }
    }
    // Lines are split before their letters are decoded, so one bad byte stays the matter of its own line.
    private List<Line> lines()throws IOException{
        var lines=new ArrayList<Line>();
        if(Files.notExists(path))return lines;
        byte[] all=Files.readAllBytes(path);
        for(int at=0;at<all.length;){
            int end=at;
            while(end<all.length&&all[end]!='\n'&&all[end]!='\r')end++;
            int next=Math.min(all.length,end+1);
            lines.add(new Line(Arrays.copyOfRange(all,at,end),Arrays.copyOfRange(all,end,next)));
            at=next;
        }
        return lines;
    }
    private void load(Entry row){
        if(index(row))return;
        Entry old=entries.get(row.id());
        if(row.equals(old))return;
        // The same interval, written once more after its topic had been cut.
        if(!sameInterval(old,row)||!row.topic().startsWith(old.topic())&&!old.topic().startsWith(row.topic()))readError=true;
        else if(row.topic().length()>old.topic().length()){remove(old);index(row);}
    }
    /** Moves half rows to a file of their own and leaves every other byte as
     * it is. If that is not possible now, reading still passes over them. */
    private void setAside(){
        Path fresh=null;
        try{
            var lines=lines();
            var rest=new ByteArrayOutputStream();var apart=new ByteArrayOutputStream();
            for(var line:lines){
                if(line.row!=null&&line.intact||line.row==null&&!line.cut){rest.write(line.raw);rest.write(line.end);continue;}
                apart.write(line.raw);apart.write('\n');
                // The interval is whole and only its topic is damaged. It stays, unless it was written again.
                var row=line.row;
                if(row!=null&&lines.stream().noneMatch(l->l!=line&&l.row!=null&&l.row.id().equals(row.id())))rest.write(text(row));
            }
            if(apart.size()>0){
                try(var file=FileChannel.open(path.resolveSibling("focus-history.tsv.fragment"),
                        StandardOpenOption.CREATE,StandardOpenOption.WRITE,StandardOpenOption.APPEND)){write(file,apart.toByteArray());}
                fresh=Files.createTempFile(path.getParent(),".history-",".tmp");
                try(var file=FileChannel.open(fresh,StandardOpenOption.WRITE)){write(file,rest.toByteArray());}
                Files.move(fresh,path,StandardCopyOption.ATOMIC_MOVE,StandardCopyOption.REPLACE_EXISTING);
            }
            torn=false;
        }catch(IOException|SecurityException later){/* The next interval tries again. */}
        finally{if(fresh!=null)try{Files.deleteIfExists(fresh);}catch(IOException ignored){/* only a copy */}}
    }
    private static byte[] text(Entry e){
        String topic=e.topic().replaceAll("[\\r\\n\\t]"," ");
        return (e.id()+"\t"+e.from()+"\t"+e.to()+"\t"+topic+"\n").getBytes(StandardCharsets.UTF_8);
    }
    private static void write(FileChannel file,byte[] content)throws IOException{
        var bytes=ByteBuffer.wrap(content);
        while(bytes.hasRemaining())if(file.write(bytes)<=0)throw new IOException();
        file.force(true);
    }
    private boolean index(Entry entry){
        if(entries.putIfAbsent(entry.id(),entry)!=null)return false;
        colors=null;
        earliest=Math.min(earliest,entry.from());
        ending.computeIfAbsent(entry.to(),k->new ArrayList<>()).add(entry);
        return true;
    }
    boolean contains(String id){return entries.containsKey(id);}
    long earliest(){return earliest;}
    List<Entry> endingAfter(long start){
        return ending.tailMap(start,false).values().stream().flatMap(Collection::stream).toList();
    }
    /** Topics studied last, the newest spelling of each. */
    List<String> recent() {
        var names=new LinkedHashMap<String,String>();
        for (Entry e:entries.values()) {
            String topic=StudyTopics.named(e.topic());
            if (topic!=null) {names.remove(StudyTopics.key(topic));names.put(StudyTopics.key(topic),topic);}
        }
        ArrayList<String> list=new ArrayList<>(names.values());
        Collections.reverse(list);
        return list;
    }
    /** Replays every interval, so a topic has the same colour after each start.
     * Made once per change of the rows or of a running topic, not once per second. */
    StudyTopics.Palette palette(Collection<TimeModel> live,long now){
        var running=new ArrayList<Entry>();
        for(var clock:live){
            var e=clock.activeEntry(now);
            if(e!=null&&!contains(e.id()))running.add(new Entry(e.id(),e.from(),e.from(),e.topic()));
        }
        if(colors==null||!running.equals(open)){
            open=running;
            colors=new StudyTopics.Palette(Stream.concat(entries.values().stream(),running.stream())
                .map(e->new Rhythm.Span(e.from(),e.to(),e.topic())).toList());
        }
        return colors;
    }
    boolean warning() {return readError || !pending.isEmpty();}
    boolean unreadable(){return readError;}
    /** An interval that was being written when Orbit ended may be missing. */
    boolean lost(){return lost;}
    /** Another program held the file at the last look. Nothing is known to be wrong in it. */
    boolean blocked(){return blocked;}
    boolean pending(){return !pending.isEmpty();}
    long recorded(String session){
        return entries.values().stream().filter(e->e.id().startsWith(session+"/")).mapToLong(e->e.to()-e.from()).sum();
    }
    Entry unsaved(String session){
        for(String key:pending)if(key.startsWith(session+"/"))return entries.get(key);
        return null;
    }
    Entry stored(String key){return pending.contains(key)?null:entries.get(key);}
    private static boolean sameInterval(Entry a,Entry b){return a.from()==b.from()&&a.to()==b.to();}
    boolean verifiable(String session,Entry item,long expected){
        if(unreadable())return false;
        Entry existing=entries.get(item.id());
        if(existing!=null&&!sameInterval(existing,item))return false;
        if(recorded(session)+(existing==null?item.to()-item.from():0)!=expected)return false;
        return entries.values().stream().noneMatch(e->e.id().startsWith(session+"/")&&!e.id().equals(item.id())
            &&e.from()<item.to()&&e.to()>item.from());
    }
    private void forgetPending(Entry item){
        if(!pending.remove(item.id()))return;
        remove(entries.get(item.id()));
    }
    private void remove(Entry old){
        entries.remove(old.id());colors=null;
        var rows=ending.get(old.to());rows.remove(old);if(rows.isEmpty())ending.remove(old.to());
        if(earliest==old.from())earliest=entries.values().stream().mapToLong(Entry::from).min().orElse(Long.MAX_VALUE);
    }
    boolean retryTask(String session,Entry item,long expected){
        if(path==null)return false;
        var disk=new TimeHistory(path.getParent());
        blocked=disk.blocked;if(blocked)return false;
        if(!disk.verifiable(session,item,expected)){
            forgetPending(item);
            if(!disk.unreadable())for(var row:disk.entries.values())index(row);
            return false;
        }
        // Recovery is offered before inserting anything into the shared history.
        // A committed row, including the topic chosen by its author, always wins.
        if(disk.contains(item.id()))forgetPending(item);
        for(var row:disk.entries.values())index(row);
        if(!contains(item.id()))enqueue(item);
        flush();return true;
    }
    // Replaying a task snapshot never replaces an existing history row.
    void enqueue(Entry item){
        if(index(item))pending.add(item.id());
        recheck=true;
    }
    void save(Entry item) {
        if(index(item))pending.add(item.id());
        flush();
    }
    // A previous write can have reached the file just before an I/O error
    // or a stale workspace snapshot. Never append a second logged interval.
    private boolean reconcile(){
        var disk=new TimeHistory(path.getParent());
        // One line that nobody can read must not hold back the time studied since.
        if(disk.blocked)return false;
        for(Entry entry:disk.entries.values()){
            if(pending.contains(entry.id())){
                if(!sameInterval(entries.get(entry.id()),entry))return false;
                forgetPending(entry);
            }
            index(entry);
        }
        recheck=false;return true;
    }
    private void append(byte[] line)throws IOException{
        // Keep even a valid last record without its trailing newline intact.
        // Roll a short write back to the last good boundary before a retry.
        try(var channel=FileChannel.open(path,StandardOpenOption.CREATE,StandardOpenOption.READ,StandardOpenOption.WRITE)){
            long size=channel.size();
            boolean open=false;
            if(size>0){
                var last=ByteBuffer.allocate(1);
                if(channel.read(last,size-1)!=1)throw new IOException();
                open=last.get(0)!='\n';
            }
            var bytes=new ByteArrayOutputStream();
            if(open)bytes.write('\n');
            bytes.write(line);
            channel.position(size);
            try{write(channel,bytes.toByteArray());}
            catch(IOException ex){
                if(channel.position()==channel.size())channel.truncate(size);
                throw ex;
            }
        }
    }
    boolean flush() {
        if (pending.isEmpty()) return true;
        if (path==null) return false;
        try {
            Files.createDirectories(path.getParent());
            if(torn||recheck)setAside();
            if(recheck&&!reconcile())return false;
            Iterator<String> it=pending.iterator();
            while (it.hasNext()) {
                Entry e=entries.get(it.next());
                append(text(e));
                it.remove();
            }
        } catch (IOException | SecurityException ignored) { recheck=true; }
        return pending.isEmpty();
    }
}
