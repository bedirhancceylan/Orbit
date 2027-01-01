package orbit;

import java.io.IOException;
import java.nio.channels.FileChannel;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.nio.file.StandardOpenOption;
import java.time.*;
import java.time.temporal.TemporalAdjusters;
import java.util.*;

/** Local-only weeks. Rows are actual focus intervals, not timers, breaks or estimates. */
final class Rhythm {
    record Span(long from,long to,String topic){
        long duration(){return to-from;}
    }
    /** The pieces are the net time in the order of the day. */
    record Day(LocalDate date,boolean known,long net,List<Span> spans,List<StudyTopics.Piece> pieces){
        Day(LocalDate date,boolean known,long net,List<Span> spans){
            this(date,known,net,spans,StudyTopics.pieces(spans,0,Long.MAX_VALUE));
        }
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
    /** What a week adds up to. Days before the first record are not counted as days without work. */
    record Total(long net,long average){}
    /** Seven days in a row. The present day can lie outside of them. The first record began on a day of its own,
     * which is null as long as there is none. */
    record Week(Status status,ZoneId zone,LocalDate now,LocalDate first,List<Day> days,StudyTopics.Palette colors){
        Week(Status status,ZoneId zone,LocalDate now,List<Day> days){this(status,zone,now,null,days);}
        Week(Status status,ZoneId zone,LocalDate now,LocalDate first,List<Day> days){
            this(status,zone,now,first,days,new StudyTopics.Palette(days.stream().flatMap(d->d.spans().stream()).toList()));
        }
        /** Null for a day outside of this week. */
        Day day(LocalDate date){
            for(var day:days)if(day.date().equals(date))return day;
            return null;
        }
        Day today(){return day(now);}
        /** Whether the week before has anything to show. There is nothing to find before the one with the first record. */
        boolean earlier(){return first!=null&&!days.isEmpty()&&first.isBefore(days.get(0).date());}
        boolean coming(Day day){return day.date().isAfter(now);}
        /** The same figures for one topic. Null stands for everything. The average is negative without a day to count. */
        Total total(String id){
            long net=0;int counted=0;
            for(var day:days){
                if(day.known())counted++;
                for(var piece:day.pieces())if(id==null||StudyTopics.id(piece.topic()).equals(id))net+=piece.net();
            }
            return new Total(net,counted==0?-1:net/counted);
        }
    }
    /** The week that holds a day. Without one it is the present week, and no later week is ever shown. */
    static Week week(TimeHistory history,Collection<TimeModel> live,ZoneId zone,long now,boolean locked,LocalDate day,DayOfWeek opening){
        LocalDate today=Instant.ofEpochMilli(now).atZone(zone).toLocalDate(),present=opening(today,opening);
        LocalDate first=day==null||day.isAfter(present)?present:opening(day,opening);
        if(locked)return new Week(Status.LOCKED,zone,today,List.of());
        if(history.warning())return new Week(Status.UNREADABLE,zone,today,List.of());
        long start=first.atStartOfDay(zone).toInstant().toEpochMilli();
        var entries=entries(history,live,start,now);
        long earliest=Math.min(history.earliest(),entries.isEmpty()?Long.MAX_VALUE:entries.get(0).from());
        var days=new ArrayList<Day>(7);
        for(int i=0;i<7;i++){
            LocalDate date=first.plusDays(i);
            long next=date.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli(),end=Math.min(now,next);
            days.add(cut(date,!date.isAfter(today)&&(earliest<end||date.equals(today)),start,end,entries));
            start=next;
        }
        LocalDate began=earliest<now?Instant.ofEpochMilli(earliest).atZone(zone).toLocalDate():null;
        return new Week(began==null?Status.EMPTY:Status.READY,zone,today,began,List.copyOf(days),history.palette(live,now));
    }
    static LocalDate opening(LocalDate day,DayOfWeek first){return day.with(TemporalAdjusters.previousOrSame(first));}
    /** One hour of the clock on the wall. A day with a clock change has 23 or 25 of them. */
    record Hour(long from,long to,List<StudyTopics.Piece> pieces){
        long net(){return pieces.stream().mapToLong(StudyTopics.Piece::net).sum();}
    }
    static List<Hour> hours(Day day,ZoneId zone){
        var hours=new ArrayList<Hour>();
        long end=day.date().plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli();
        for(long from=day.date().atStartOfDay(zone).toInstant().toEpochMilli();from<end;from+=3_600_000L){
            long to=Math.min(end,from+3_600_000L);
            hours.add(new Hour(from,to,StudyTopics.pieces(day.spans(),from,to)));
        }
        return hours;
    }
    /** Any single day, with the same intervals and the same net time as in the week. */
    static Day day(TimeHistory history,Collection<TimeModel> live,ZoneId zone,LocalDate date,long now){
        long start=date.atStartOfDay(zone).toInstant().toEpochMilli();
        long end=Math.min(now,date.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli());
        return cut(date,true,start,end,entries(history,live,start,now));
    }
    /** Recorded and running intervals that end after a moment, ordered by their start. */
    private static List<TimeHistory.Entry> entries(TimeHistory history,Collection<TimeModel> live,long after,long now){
        var entries=new ArrayList<TimeHistory.Entry>();
        for(var e:history.endingAfter(after))if(e.from()<now)entries.add(e);
        var active=new HashMap<String,TimeHistory.Entry>();
        for(var clock:live){
            var e=clock.activeEntry(now);
            if(e!=null&&!history.contains(e.id())&&e.to()>after)active.merge(e.id(),e,(a,b)->a.to()>=b.to()?a:b);
        }
        entries.addAll(active.values());
        entries.sort(Comparator.comparingLong(TimeHistory.Entry::from)
                .thenComparingLong(TimeHistory.Entry::to).thenComparing(TimeHistory.Entry::id));
        return entries;
    }
    private static Day cut(LocalDate date,boolean known,long start,long end,List<TimeHistory.Entry> entries){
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
        return new Day(date,known,net,List.copyOf(spans));
    }

    /** A single per-device preference. No mutation of study rows or accounts. Commit only after atomic replacement. */
    static final class Goal {
        private final Path file;
        record Snapshot(int minutes,boolean unreadable,long version){}
        enum Problem { EMPTY, WHOLE, MIN, MAX, NONE }
        private volatile Snapshot current=new Snapshot(0,false,0);
        /** Only for a picture. It has no file and can never be saved. */
        static Goal sample(int minutes){var goal=new Goal(null);goal.current=new Snapshot(minutes,false,0);return goal;}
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
