package orbit;

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import javax.swing.JOptionPane;

import static java.nio.file.LinkOption.NOFOLLOW_LINKS;
import static orbit.ReleaseInfo.*;

/** Two-process handoff. Windows locks the running EXE, JAR and runtime DLLs.
 * The helper uses a private copy of the installed JAR on a verified runtime,
 * never a shell, PATH lookup, downloaded script or an elevated process. */
final class UpdateInstaller {
    private UpdateInstaller(){}
    private static final String TICKET="ORBIT_UPDATE_TICKET";
    private static final String WORKER="worker.jar";
    private static final String BOOT="bootstrap/Orbit";
    private static final String JAVA="runtime/bin/javaw.exe";

    record Prepared(UpdateLayout layout,Path work,Process helper){
        void approve(String saved)throws IOException{
            require(helper.isAlive() && saved.matches("[a-f0-9]{64}"));
            Files.writeString(work.resolve("approval.tmp"),saved,StandardOpenOption.CREATE_NEW);
            Files.move(work.resolve("approval.tmp"),work.resolve("approval"),StandardCopyOption.ATOMIC_MOVE);
        }
        void cancel(){
            // The helper cannot pass its wait loop without approval and parent exit.
            helper.destroy();
            helper.onExit().thenRunAsync(()->UpdateLayout.delete(work));
        }
    }

    private static ProcessBuilder process(Path directory,List<String> argv){
        var child=new ProcessBuilder(argv).directory(directory.toFile());
        var env=child.environment();
        for(String var:List.of("JAVA_HOME","JAVA_TOOL_OPTIONS","_JAVA_OPTIONS","JDK_JAVA_OPTIONS","CLASSPATH",TICKET))env.remove(var);
        child.redirectError(ProcessBuilder.Redirect.DISCARD).redirectOutput(ProcessBuilder.Redirect.DISCARD);
        return child;
    }
    private static Path javaw(){
        return Path.of(System.getProperty("java.home"),"bin","javaw.exe");
    }
    private static List<String> launch(UpdateLayout installed,Path target){
        return installed.portable()
            ?List.of(javaw().toString(),
                "-Dfile.encoding=UTF-8","-jar",target.toString())
            :List.of(target.resolve("Orbit.exe").toString());
    }
    private static void smoke(UpdateLayout installed,Path target,Path scratch)throws Exception{
        Files.createDirectory(scratch);
        var marker=scratch.resolve("ok");
        var command=new ArrayList<>(launch(installed,target));
        command.add("--self-test");
        command.add(marker.toString());
        var test=process(scratch,command);
        for(String var:List.of("USERPROFILE","APPDATA","LOCALAPPDATA","TEMP","TMP"))
            test.environment().put(var,scratch.toString());
        Process check=test.start();
        if(!check.waitFor(45,TimeUnit.SECONDS)){
            // This is only our headless --self-test, never a desktop process.
            check.destroyForcibly().waitFor(5,TimeUnit.SECONDS);
            throw new IOException("Orbit self-test timed out");
        }
        require(check.exitValue()==0);
        UpdateLayout.regular(marker);
        require(Files.size(marker)==2 && Files.readString(marker).equals("OK"));
    }

    static Prepared prepare(UpdateLayout app,Path home,byte[] envelope)throws Exception{
        ReleaseInfo release=verified(envelope,app.stamp());
        require(release.newerThan(app.stamp()));
        Path work=app.workspace(home);
        Process helper=null;
        try{
            require(!work.toString().contains(";"));
            Files.write(work.resolve(JSON),envelope,StandardOpenOption.CREATE_NEW);
            Path zip=work.resolve(ZIP);
            ReleaseChannel.download(release,zip);
            Map<String,String> hashes=UpdateLayout.extract(zip,work.resolve("bootstrap"),release,app.stamp());
            Path boot=work.resolve(BOOT);
            // Portable users keep their installed Java and their own .cmd.
            smoke(app,app.portable()?boot.resolve("app/Orbit.jar"):boot,work.resolve("test"));
            UpdateLayout.verifyFiles(boot,hashes);
            Path worker=Files.copy(app.jar(app.target()),work.resolve(WORKER));
            require(app.trustedJar().equals(digest(worker)) && Files.mismatch(worker,app.jar(app.target()))==-1);
            var args=List.of((app.portable()?javaw():boot.resolve(JAVA)).toString(),"-Dfile.encoding=UTF-8","-cp",worker.toString(),
                "orbit.UpdateInstaller",app.jar(app.target()).toString(),Long.toString(ProcessHandle.current().pid()),
                Ui.en()?"en":"tr");
            helper=process(work,args).start();
            var ready=work.resolve("ready");
            for(int i=0;i<900 && helper.isAlive();i++){
                if(Files.isRegularFile(ready,NOFOLLOW_LINKS))return new Prepared(app,work,helper);
                Thread.sleep(100);
            }
            throw new IOException("Update helper unavailable");
        }catch(Exception failure){
            if(helper==null)UpdateLayout.delete(work);
            else new Prepared(app,work,helper).cancel();
            throw failure;
        }
    }

    @FunctionalInterface interface Check {void run() throws Exception;}

    /** Refuse copies across file systems. On a failed final check, restore the
     * exact previous object. Never delete the backup when a reverse move fails. */
    static void replace(Path current,Path next,Path backup,Check check)throws Exception{
        require(Files.notExists(backup,NOFOLLOW_LINKS));
        Files.move(current,backup,StandardCopyOption.ATOMIC_MOVE);
        boolean promoted=false;
        try{
            require(Files.notExists(current,NOFOLLOW_LINKS));
            Files.move(next,current,StandardCopyOption.ATOMIC_MOVE);
            promoted=true;
            check.run();
        }catch(Exception failure){
            if(promoted)Files.move(current,next,StandardCopyOption.ATOMIC_MOVE);
            require(Files.notExists(current,NOFOLLOW_LINKS));
            Files.move(backup,current,StandardCopyOption.ATOMIC_MOVE);
            throw failure;
        }
    }

    private static void validateWork(Path work,UpdateLayout layout)throws IOException{
        UpdateLayout.localDirectory(work);
        require(work.getParent().equals(layout.parent()) && work.getFileName().toString().matches(
            "[.]orbit-update-[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}"));
    }
    private static void checkBoard(Path home,Board board,String saved)throws IOException{
        require(!UpdateGuard.busy(board));
        require(saved.equals(UpdateGuard.saved(home,board.snapshot())));
    }
    static void install(UpdateLayout app,Path home,Path work,long pid)throws Exception{
        var parent=ProcessHandle.current().parent().orElseThrow(IOException::new);
        require(parent.pid()==pid);
        validateWork(work,app);
        app.writable(home);
        Path worker=work.resolve(WORKER), envelope=work.resolve(JSON);
        UpdateLayout.regular(worker);
        require(app.trustedJar().equals(digest(worker)) && Files.mismatch(worker,app.jar(app.target()))==-1);
        UpdateLayout.regular(envelope);
        require(Files.size(envelope)<=MAX_JSON);
        var release=verified(Files.readAllBytes(envelope),app.stamp());
        // Independently verify and extract into an unused folder. The runtime
        // executing this helper must never be the object that gets moved.
        var hashes=UpdateLayout.extract(work.resolve(ZIP),work.resolve("incoming"),release,app.stamp());
        Path image=work.resolve("incoming/Orbit");
        Path next=app.portable()?image.resolve("app/Orbit.jar"):image;
        Path backup=work.resolve(app.portable()?"previous.jar":"previous");
        Files.createFile(work.resolve("ready"));
        parent.onExit().get(60,TimeUnit.SECONDS);
        Path approval=work.resolve("approval");
        UpdateLayout.regular(approval);
        require(Files.size(approval)==64);
        String saved=Files.readString(approval);
        Map<String,String> original=app.installedFiles();
        try {
            try(Board board=new Board(home)){
                checkBoard(home,board,saved);
                app.writable(home);
                require(app.trustedJar().equals(digest(worker)) && Files.mismatch(worker,app.jar(app.target()))==-1);
                UpdateLayout.verifyFiles(image,hashes);
                replace(app.target(),next,backup,()->{
                    app.verifyCurrent(release,hashes);
                    smoke(app,app.target(),work.resolve("final-test"));
                    app.verifyCurrent(release,hashes);
                    checkBoard(home,board,saved);
                });
            }
            restart(app,home,work,saved,next,backup,original);
        }catch(Exception failure){
            // Never try an unverified replacement or a file at an unrelated
            // location. A failed restore leaves 'previous' for recovery.
            if(Files.notExists(backup,NOFOLLOW_LINKS) && original.equals(app.installedFiles()) &&
                    Files.mismatch(worker,app.jar(app.target()))==-1 && app.equals(UpdateLayout.identify(app.jar(app.target())))){
                process(app.parent(),launch(app,app.target())).start();
            }
            throw failure;
        }
    }
    private static void restart(UpdateLayout app,Path home,Path work,String saved,Path next,Path backup,Map<String,String> original)throws Exception{
        Process child=null;
        try{
            var command=process(app.parent(),launch(app,app.target()));
            command.environment().put(TICKET,work.getFileName().toString());
            child=command.start();
            for(int i=0;i<600;i++){
                if(Files.isRegularFile(work.resolve("started"),NOFOLLOW_LINKS))return;
                if(!child.isAlive())break;
                Thread.sleep(100);
            }
            throw new IOException("Launch unconfirmed");
        }catch(Exception failure){
            // Never terminate a session or replace files under a live process.
            if(child!=null&&child.isAlive())throw failure;
            try(Board board=new Board(home)){
                checkBoard(home,board,saved);
                replace(app.target(),backup,next,()->require(original.equals(app.installedFiles())));
            }
            throw failure;
        }
    }

    /** Signal only our direct helper. Keep the previous image in its recovery
     * folder. Large transient downloads and the temporary runtime are removed
     * once Windows has released the helper's file locks. */
    static void started(){
        String token=System.getenv(TICKET);
        if(token==null || !token.matches("[.]orbit-update-[0-9a-f-]{36}"))return;
        try {
            var app=UpdateLayout.identify(UpdateLayout.runningJar());
            Path work=app.parent().resolve(token);
            validateWork(work,app);
            var helper=ProcessHandle.current().parent().orElseThrow();
            Path caller=Path.of(helper.info().command().orElseThrow());
            require(caller.equals(app.portable()?javaw():work.resolve(BOOT).resolve(JAVA)));
            Files.createFile(work.resolve("started"));
            helper.onExit().thenRunAsync(()->{
                try{validateWork(work,app);}catch(IOException changed){return;}
                for(String file:List.of("bootstrap","incoming",JSON,ZIP,WORKER,"test","final-test","ready","approval","started"))
                    UpdateLayout.delete(work.resolve(file));
            });
        }catch(Exception ignored){/* Never abort a newly opened workspace. */}
    }

    public static void main(String[] args){
        Path worker=null;
        try {
            require(args.length==3 && UpdateLayout.windows());
            worker=UpdateLayout.runningJar();
            require(worker.getFileName().toString().equals(WORKER));
            install(UpdateLayout.identify(Path.of(args[0])),UpdateGuard.home(),worker.getParent(),Long.parseLong(args[1]));
        }catch(Exception error){
            // Before approval the existing desktop reports the failure itself.
            if(worker==null || !Files.isRegularFile(worker.resolveSibling("approval"),NOFOLLOW_LINKS))return;
            boolean en=args.length==3 && "en".equals(args[2]);
            JOptionPane.showMessageDialog(null,en?
                "The update could not finish. Check Orbit before retrying. Keep the .orbit-update folder for recovery.":
                "Güncelleme tamamlanamadı. Yeniden denemeden önce Orbit’i kontrol et. Kurtarma için .orbit-update klasörünü sakla.",
                "Orbit",JOptionPane.WARNING_MESSAGE);
        }
    }
}
