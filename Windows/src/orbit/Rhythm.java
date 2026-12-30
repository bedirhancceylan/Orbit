package orbit;

import java.io.IOException;
import java.nio.channels.FileChannel;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.nio.file.StandardOpenOption;
import java.time.*;
import java.util.*;

/** Local-only rolling week. Rows are actual focus intervals, not timers, breaks or estimates. */
final class Rhythm {
    record Span(long from,long to,String topic){
        long duration(){return to-from;}
    }
    record Day(LocalDate date,boolean known,long net,List<Span> spans){
        long overlap(){return spans.stream().mapToLong(Span::duration).sum()-net;}
        boolean triple(){
            PriorityQueue<Long> ends=new PriorityQueue<>();
            for(var interval:spans){
                while(!ends.isEmpty()&&ends.element()<=interval.from())ends.remove();
                ends.add(interval.to());
                if(ends.size()>=3)return true;
            }
            return false;
        }
        long lengthMinutes(ZoneId zone){
            return Duration.between(date.atStartOfDay(zone),date.plusDays(1).atStartOfDay(zone)).toMinutes();
        }
    }
    enum Status { READY, EMPTY, UNREADABLE, LOCKED }
    record Week(Status status,ZoneId zone,List<Day> days){
        Day today(){return days.get(6);}
    }
    static Week week(TimeHistory history,Collection<TimeModel> live,ZoneId zone,long now,boolean locked){
        if(locked)return new Week(Status.LOCKED,zone,List.of());
        if(history.warning())return new Week(Status.UNREADABLE,zone,List.of());
        LocalDate today=Instant.ofEpochMilli(now).atZone(zone).toLocalDate();
        long weekStart=today.minusDays(6).atStartOfDay(zone).toInstant().toEpochMilli();
        long first=history.earliest();
        var entries=new ArrayList<TimeHistory.Entry>();
        for(var e:history.endingAfter(weekStart))if(e.from()<now)entries.add(e);
        var active=new HashMap<String,TimeHistory.Entry>();
        for(var clock:live){
            var e=clock.activeEntry(now);
            if(e==null || history.contains(e.id()))continue;
            first=Math.min(first,e.from());
            if(e.to()>weekStart)active.merge(e.id(),e,(a,b)->a.to()>=b.to()?a:b);
        }
        if(first>=now)return new Week(Status.EMPTY,zone,List.of());
        entries.addAll(active.values());
        entries.sort(Comparator.comparingLong(TimeHistory.Entry::from)
                .thenComparingLong(TimeHistory.Entry::to).thenComparing(TimeHistory.Entry::id));
        var days=new ArrayList<Day>(7);
        long start=weekStart;
        for(int i=6;i>=0;i--){
            LocalDate date=today.minusDays(i);
            long end=Math.min(now,date.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli());
            var spans=new ArrayList<Span>();
            long through=start,net=0;
            for(var e:entries){
                if(e.from()>=end)break;
                long from=Math.max(start,e.from()),to=Math.min(end,e.to());
                if(to<=from)continue;
                spans.add(new Span(from,to,e.topic()));
                net+=Math.max(0,to-Math.max(through,from));
                through=Math.max(through,to);
            }
            days.add(new Day(date,first<end || i==0,net,List.copyOf(spans)));
            start=end;
        }
        return new Week(Status.READY,zone,List.copyOf(days));
    }

    /** A single per-device preference. No mutation of study rows or accounts. Commit only after atomic replacement. */
    static final class Goal {
        private final Path file;
        record Snapshot(int minutes,boolean unreadable,long version){}
        enum Problem { EMPTY, WHOLE, MIN, MAX, NONE }
        private volatile Snapshot current=new Snapshot(0,false,0);
        Goal(Path home){
            file=home==null?null:home.resolve("focus-goal.txt");
            if(file==null)return;
            try{
                if(Files.notExists(file))return;
                if(!Files.isRegularFile(file)||Files.size(file)>32)throw new IOException();
                String raw=Files.readString(file,StandardCharsets.UTF_8).strip();
                current=new Snapshot(raw.equals("0")?0:parse(raw),false,0);
            }catch(IOException|RuntimeException invalid){current=new Snapshot(0,true,0);}
        }
        static Problem problem(String value){
            String raw=value.strip();
            if(raw.isEmpty())return Problem.EMPTY;
            if(!raw.matches("[0-9]+"))return Problem.WHOLE;
            if(raw.length()>4)return Problem.MAX;
            int n=Integer.parseInt(raw);
            return n<1?Problem.MIN:n>1440?Problem.MAX:Problem.NONE;
        }
        static int parse(String raw){
            if(problem(raw)!=Problem.NONE)throw new IllegalArgumentException();
            return Integer.parseInt(raw.strip());
        }
        int minutes(){return current.minutes();}
        boolean unreadable(){return current.unreadable();}
        Snapshot snapshot(){return current;}
        int save(int next)throws IOException{return save(next,current);}
        synchronized int save(int next,Snapshot expected)throws IOException{
            if(expected!=current)throw new IOException("Goal changed");
            if(next==current.minutes()&&!current.unreadable())return next;
            if(next<0||next>1440)throw new IllegalArgumentException();
            if(file==null)throw new IOException();
            Files.createDirectories(file.getParent());
            Path temp=Files.createTempFile(file.getParent(),".goal-",".tmp");
            try{
                Files.writeString(temp,Integer.toString(next),StandardCharsets.UTF_8);
                try(FileChannel channel=FileChannel.open(temp,StandardOpenOption.WRITE)){channel.force(true);}
                if(Thread.currentThread().isInterrupted())throw new IOException();
                Files.move(temp,file,StandardCopyOption.ATOMIC_MOVE,StandardCopyOption.REPLACE_EXISTING);
                current=new Snapshot(next,false,current.version()+1);return next;
            }finally{Files.deleteIfExists(temp);}
        }
    }
}
