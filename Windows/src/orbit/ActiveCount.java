package orbit;

import java.io.IOException;
import java.net.URI;
import java.net.http.*;
import java.nio.channels.FileChannel;
import java.nio.file.*;
import java.time.*;
import java.time.temporal.IsoFields;
import java.util.*;
import java.util.function.BooleanSupplier;
import java.util.regex.Pattern;

/** Counts running installations without knowing any of them. Once a day, a week
 * and a month Orbit asks GitHub for an empty file that has the name of that
 * period, and GitHub counts the request. Nothing is sent: no name, no number of
 * this computer, no settings. The file only exists to be counted. */
final class ActiveCount {
    interface Sender{int send(HttpRequest request)throws Exception;}
    private static final Pattern NAME=Pattern.compile("(day|week|month)-([0-9]{4})(-[0-9]{2}){1,2}");
    private final Path file;
    private final BooleanSupplier wanted;
    private final Sender sender;
    /** One name for each kind, so no diary of use exists either. */
    private Map<String,String> last;
    private Thread worker;
    ActiveCount(Path home,BooleanSupplier wanted,Sender sender){
        file=home.resolve("active-count.txt");this.wanted=wanted;this.sender=sender;
    }

    /** The same names in every time zone and language, so one day has one file. */
    static List<String> names(Instant now){
        LocalDate day=LocalDate.ofInstant(now,ZoneOffset.UTC);
        if(day.getYear()<2026||day.getYear()>2100)return List.of();
        return List.of("day-"+day,String.format(Locale.ROOT,"week-%d-%02d",day.get(IsoFields.WEEK_BASED_YEAR),
            day.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR)),"month-"+YearMonth.from(day));
    }
    /** The tag has the year of the name. A week can belong to the year before its day. */
    static URI address(String name){
        var part=NAME.matcher(name);
        return part.matches()?URI.create("https://github.com"+ReleaseChannel.ROOT+"download/orbit-active-"+part.group(2)+"/"+name):null;
    }
    static HttpRequest request(String name){
        return HttpRequest.newBuilder(address(name)).timeout(Duration.ofSeconds(15)).header("User-Agent","Orbit").GET().build();
    }

    synchronized List<String> due(Instant now){
        return wanted.getAsBoolean()?names(now).stream().filter(name->!last().containsValue(name)).toList():List.of();
    }
    /** A disk that refuses the file is no reason to ask again before the next start. */
    synchronized void finish(String name){
        last().put(kind(name),name);
        try{
            Path tmp=Files.createTempFile(file.getParent(),".active-",".tmp");
            try{
                Files.write(tmp,last.values());
                try(FileChannel channel=FileChannel.open(tmp,StandardOpenOption.WRITE)){channel.force(true);}
                Files.move(tmp,file,StandardCopyOption.REPLACE_EXISTING,StandardCopyOption.ATOMIC_MOVE);
            }finally{Files.deleteIfExists(tmp);}
        }catch(IOException|RuntimeException ignored){}
    }
    private static String kind(String name){return name.substring(0,name.indexOf('-'));}
    private Map<String,String> last(){
        if(last!=null)return last;
        last=new TreeMap<>();
        try{
            if(Files.size(file)<=256)for(String name:Files.readAllLines(file))
                if(NAME.matcher(name).matches())last.put(kind(name),name);
        }catch(IOException|RuntimeException ignored){/* missing or damaged, so nothing is counted yet */}
        return last;
    }

    /** GitHub answers an existing file with its place (302) and has counted the request
     * by then. That second address is never opened. A missing file or no network waits
     * for the next hourly check. */
    synchronized void report(Instant now){
        for(String name:due(now))try{
            if(!wanted.getAsBoolean())return;
            int status=sender.send(request(name));
            if(status==302||status==200)finish(name);
        }catch(Exception offline){return;}
    }
    /** Neither the start nor the exit of Orbit waits for this thread. */
    void start(){
        worker=new Thread(()->report(Instant.now()),"Orbit active count");
        worker.setDaemon(true);worker.start();
    }
    /** Also ends a request that is still on its way. */
    void stop(){if(worker!=null)worker.interrupt();}

    /** No cookies and no redirect. Only the status matters, the content stays unread. */
    static int send(HttpRequest request)throws IOException,InterruptedException{
        var client=HttpClient.newBuilder().followRedirects(HttpClient.Redirect.NEVER).connectTimeout(Duration.ofSeconds(12)).build();
        var response=client.send(request,HttpResponse.BodyHandlers.ofInputStream());
        response.body().close();
        return response.statusCode();
    }
}
