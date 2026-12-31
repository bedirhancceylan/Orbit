package orbit;

import java.io.IOException;
import java.net.http.HttpRequest;
import java.nio.file.*;
import java.time.Instant;
import java.util.*;
import java.util.concurrent.atomic.*;
import javax.swing.*;

/** Invented answers only. No network, no real profile and no real count. */
public final class ActiveCountTest {
    private static int checks;
    private static void check(boolean value,String why){checks++;if(!value)throw new AssertionError(why);}
    private static Instant at(String time){return Instant.parse(time);}

    private static void names(){
        var last=List.of("day-2026-12-30","week-2026-53","month-2026-12");
        check(ActiveCount.names(at("2026-12-30T22:30:00Z")).equals(last),"UTC names");
        // The first days of January still belong to the last week of the old year.
        check(ActiveCount.names(at("2027-01-02T12:00:00Z")).equals(List.of("day-2027-01-02","week-2026-53","month-2027-01")),"turn of the year");
        check(ActiveCount.names(at("1999-01-02T12:00:00Z")).isEmpty(),"a clock that was never set");
        var before=Locale.getDefault();
        try{
            Locale.setDefault(Locale.forLanguageTag("ar-EG"));
            check(ActiveCount.names(at("2026-12-30T22:30:00Z")).equals(last),"names without local digits");
        }finally{Locale.setDefault(before);}
        check(ActiveCount.address("week-2026-53").toString().equals(
            "https://github.com/bedirhancceylan/Orbit/releases/download/orbit-active-2026/week-2026-53"),"address");
        for(var bad:List.of("day-2026","day-2026-12-30?x=1","../day-2026-12-30","year-2026-12","day-2026-12-30/a",""))
            check(ActiveCount.address(bad)==null,"refused "+bad);
        var request=ActiveCount.request("day-2026-12-30");
        check(request.headers().map().equals(Map.of("User-Agent",List.of("Orbit"))),"only the word Orbit is added");
        check(request.method().equals("GET")&&request.bodyPublisher().map(b->b.contentLength()==0).orElse(true),"no body");
    }

    interface Answer{int status(String name)throws Exception;}
    private static final class World {
        final List<String> asked=new ArrayList<>();
        Answer answer=name->302;
        final Path home;
        ActiveCount count;
        World(Path home){this.home=home;restart();}
        void restart(){
            count=new ActiveCount(home,(HttpRequest request)->{
                String path=request.uri().getPath(),name=path.substring(path.lastIndexOf('/')+1);
                asked.add(name);return answer.status(name);
            });
        }
        List<String> report(String time){asked.clear();count.report(at(time));return List.copyOf(asked);}
        List<String> file()throws IOException{return Files.readAllLines(home.resolve("active-count.txt"));}
    }
    private static void once(Path home)throws Exception{
        var world=new World(home);
        world.answer=name->{throw new IOException("offline");};
        check(world.report("2026-12-30T10:00:00Z").equals(List.of("day-2026-12-30")),"one attempt while offline");
        check(Files.notExists(home.resolve("active-count.txt")),"nothing counted while offline");
        world.answer=name->name.startsWith("week")?404:302;
        check(world.report("2026-12-30T10:00:00Z").size()==3,"all three periods");
        world.answer=name->200;
        check(world.report("2026-12-30T11:00:00Z").equals(List.of("week-2026-53")),"the missing file is tried again");
        check(world.report("2026-12-30T12:00:00Z").isEmpty(),"every period once");
        world.restart();
        check(world.report("2026-12-30T13:00:00Z").isEmpty(),"also after a restart");
        world.answer=name->503;
        check(world.report("2026-12-31T10:00:00Z").equals(List.of("day-2026-12-31")),"a new day");
        world.answer=name->302;
        check(world.report("2026-12-31T11:00:00Z").equals(List.of("day-2026-12-31")),"an error is not a count");
        check(Set.copyOf(world.file()).equals(Set.of("day-2026-12-31","week-2026-53","month-2026-12"))&&world.file().size()==3,"no diary of use");
        try(var files=Files.list(home)){check(files.count()==1,"no temporary file stays behind");}
        check(world.report("2026-12-30T10:00:00Z").isEmpty(),"a clock that ran a day ahead counts no day twice");
        check(world.report("2027-01-01T10:00:00Z").equals(List.of("day-2027-01-01","month-2027-01")),"the week goes on in January");

        // Leaving ends the count between two requests and keeps it ended.
        world.answer=name->{world.count.choose(false);return 302;};
        check(world.report("2027-02-01T10:00:00Z").equals(List.of("day-2027-02-01")),"left during a request");
        check(world.report("2027-02-02T10:00:00Z").isEmpty(),"no request after leaving");
        world.restart();
        check(!world.count.wanted()&&world.report("2027-02-02T10:00:00Z").isEmpty(),"also after a restart");
        check(world.file().contains("off")&&world.count.choose(true)&&!world.file().contains("off"),"coming back");
        check(world.report("2027-02-02T10:00:00Z").contains("day-2027-02-02"),"counted again after coming back");
        Files.writeString(home.resolve("active-count.txt"),"../secret\nday-9999\n\u0000\n");
        world.restart();world.answer=name->302;
        check(world.report("2027-02-02T10:00:00Z").size()==3,"a damaged file only counts again");
        Files.writeString(home.resolve("active-count.txt"),"x".repeat(5000));
        world.restart();
        check(world.report("2027-02-02T11:00:00Z").size()==3,"a file that is too long is ignored");
    }
    private static void hours(){
        var hourly=new ReleaseMenu.Hourly();long start=1_798_600_000_000L,minute=60_000,now=start;
        check(hourly.due(now),"at the start");
        int due=0;for(int i=1;i<60;i++)if(hourly.due(now=start+i*minute))due++;
        check(due==0&&hourly.due(start+60*minute),"once an hour");
        now=start+61*minute;check(!hourly.due(now),"not twice");
        // Asleep for three hours, awake for two minutes.
        now+=180*minute;check(!hourly.due(now),"the network is not back at the first tick");
        now+=minute;check(hourly.due(now),"one minute after waking");
        now+=20*minute;check(!hourly.due(now),"asleep for less than an hour");now+=minute;check(!hourly.due(now),"nothing new yet");
        now-=500*minute;hourly.due(now);now+=minute;check(hourly.due(now),"a clock that was set back starts anew");
    }
    private static void setting(Path home)throws Exception{
        ActiveCount.Sender none=request->{throw new AssertionError("no request");};
        check(new ActiveCount(home,none).wanted(),"on by default");
        check(new ActiveCount(home,none).choose(false)&&!new ActiveCount(home,none).wanted(),"the choice survives a restart");
        // An older Orbit writes its workspace without knowing this choice.
        try(var board=new Board(home)){board.save(board.snapshot());}
        check(!new ActiveCount(home,none).wanted(),"an older version cannot undo the choice");
        Path full=Files.createDirectory(home.resolve("full"));
        Files.createDirectories(full.resolve("active-count.txt").resolve("x"));
        var refused=new ActiveCount(full,none);
        check(!refused.choose(false)&&!refused.wanted()&&refused.due(at("2027-02-02T10:00:00Z")).isEmpty(),"a refused file still ends the count of this start");
        SwingUtilities.invokeAndWait(()->{
            var chosen=new AtomicReference<Boolean>();
            var item=ReleaseMenu.countChoice(chosen::set);
            var note=ReleaseMenu.countNote();
            Ui.activate(Ui.Mode.TR);
            check(item.getText().equals("Etkin kurulum sayımına katıl")&&note.getText().contains("cihaz kimliği")&&note.getText().contains("IP adresini görür"),"Turkish words");
            Ui.activate(Ui.Mode.EN);
            check(item.getText().equals("Take part in the count of active installations")&&note.getText().contains("No name, account")&&note.getText().contains("sees the IP address"),"English words");
            check(item.getAccessibleContext().getAccessibleDescription().equals(ReleaseMenu.countHelp()),"the explanation is read aloud");
            check(note.getPreferredSize().width<420&&note.getPreferredSize().height<160,"the explanation fits beside the menu: "+note.getPreferredSize());
            check(Ui.t("Gizlilik").equals("Privacy"),"name of the menu");
            item.doClick(0);
            check(Boolean.FALSE.equals(chosen.get())&&!item.isSelected(),"one click leaves the count");
            Ui.activate(Ui.Mode.TR);
        });
    }
    public static void main(String[] args)throws Exception{
        Path dir=Files.createTempDirectory("orbit-count-");
        try{
            names();
            hours();
            once(Files.createDirectory(dir.resolve("count")));
            setting(Files.createDirectory(dir.resolve("board")));
            System.out.println("Active count · "+checks+" checks passed, including offline, missing file, restart and leaving");
        }finally{
            try(var all=Files.walk(dir)){for(Path p:all.sorted(Comparator.reverseOrder()).toList())Files.delete(p);}
        }
    }
}
