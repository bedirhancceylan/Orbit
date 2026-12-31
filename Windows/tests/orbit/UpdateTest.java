package orbit;

import java.awt.*;
import java.io.*;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.*;
import java.util.*;
import java.util.List;
import java.util.jar.*;
import java.util.zip.*;
import javax.swing.*;
import static orbit.ReleaseInfo.*;

/** Offline, unsigned OS files are inert one-byte fixtures. No real launcher,
 * credentials, GitHub access, environment settings or private key files. */
public final class UpdateTest {
    private static KeyPair pair;
    private static Stamp installed;
    private static int denied;
    interface Attempt {void run()throws Exception;}
    private static void check(boolean value){if(!value)throw new AssertionError();}
    private static void refuse(Attempt test)throws Exception{
        try{test.run();throw new AssertionError("accepted invalid update");}
        catch(IOException expected){denied++;}
    }
    private static String b64(byte[] bytes){return Base64.getEncoder().encodeToString(bytes);}
    private static byte[] bytes(String text){return text.getBytes(StandardCharsets.UTF_8);}
    private static byte[] sign(String payload)throws Exception{
        var signer=Signature.getInstance("Ed25519");
        signer.initSign(pair.getPrivate());
        signer.update(bytes(payload));
        return bytes(("{\"payload\":\""+b64(bytes(payload))+"\",\"signature\":\""+b64(signer.sign())+"\"}").replace("/","\\/"));
    }
    private static String payload(Path file)throws Exception{
        return """
            {"schema":1,"product":"local.kiyi.desktop.windows",
            "version":"5.0.0","build":22,"archive":"Orbit-Windows.zip",
            "byteCount":%d,"sha256":"%s"}
            """.formatted(Files.size(file),digest(file));
    }
    private static byte[] jar(Stamp stamp)throws Exception{
        var bytes=new ByteArrayOutputStream();
        try(var jar=new JarOutputStream(bytes)){
            jar.putNextEntry(new JarEntry(STAMP));
            jar.write(bytes("build="+stamp.build()+"\nproduct="+PRODUCT+"\npin="+stamp.pin()+"\nversion="+stamp.version()+"\n"));
            jar.closeEntry();
        }
        return bytes.toByteArray();
    }
    private static Path archive(Path dir,Stamp stamp,String extra)throws Exception{
        Path file=Files.createTempFile(dir,"fixture-",".zip");
        try(var out=new ZipOutputStream(Files.newOutputStream(file))){
            for(String key:List.of("Orbit.exe","app/Orbit.cfg","app/Orbit.jar","runtime/bin/server/jvm.dll","runtime/bin/javaw.exe")){
                out.putNextEntry(new ZipEntry("Orbit\\"+key.replace('/','\\')));
                out.write(key.endsWith(".jar")?jar(stamp):new byte[]{(byte)stamp.build()});
                out.closeEntry();
            }
            if(extra!=null){
                out.putNextEntry(new ZipEntry(extra));
                out.write(42);
                out.closeEntry();
            }
        }
        return file;
    }
    private static void channel(Path zip,Stamp newer)throws Exception{
        String info=payload(zip);
        byte[] envelope=sign(info);
        var release=verified(envelope,installed);
        check(release.newerThan(installed)&&!release.newerThan(newer));
        check(!release.newerThan(new Stamp(23,"5",installed.pin())));
        release.checkZip(zip);
        String base="https://github.com/bedirhancceylan/Orbit/releases/";
        check(ReleaseChannel.source(null).toString().equals(base+"latest/download/Orbit-Windows.json"));
        check(ReleaseChannel.source(release).toString().equals(base+"download/orbit-mac-22/Orbit-Windows.zip"));
        check(ReleaseChannel.allowed(URI.create(base+"download/orbit-mac-22/Orbit-Windows.json"),null));
        check(ReleaseChannel.allowed(URI.create("https://release-assets.githubusercontent.com/github-production-release-asset/34/abc-5?sig=example"),release));
        for(String blocked:List.of("http://github.com/x",base+"download/orbit-mac-21/Orbit-Windows.zip",
                base+"download/orbit-mac-22/Orbit-Windows.zip?x",base+"download/orbit-mac-22/Orbit-Windows.zip#x",
                "https://github.com.e.invalid/x","https://github.com:443/x","https://u@github.com/x",
                "https://release-assets.githubusercontent.com/unexpected","file:///not-an-update","/relative")){
            check(!ReleaseChannel.allowed(URI.create(blocked),release));
        }
        refuse(()->ReleaseChannel.boundedCopy(new ByteArrayInputStream(bytes("four")),new ByteArrayOutputStream(),3));
        // A click installs the newest signed release, not the one on screen.
        var shown=new ReleaseMenu.Offer(release,envelope);
        byte[] later=sign(info.replace("\"build\":22","\"build\":27"));
        check(ReleaseMenu.newest(shown,installed,()->later).release().build()==27);
        check(ReleaseMenu.newest(shown,installed,()->envelope)==shown);
        check(ReleaseMenu.newest(shown,installed,()->bytes("{}"))==shown);
        check(ReleaseMenu.newest(shown,installed,()->{throw new IOException("offline");})==shown);
        // The release page is shown as text, never followed.
        var lines=ReleaseNews.included();
        check(lines.size()==ReleaseNews.TEXT.lines().count());
        String page="### Yenilikler\r\n- Bir\r\n- "+lines.get(0).turkish()+"\r\n\r\n### What’s new\r\n- One\r\n- "+lines.get(0).english()+"\r\n\r\n**Full Changelog**: x";
        check(ReleaseNews.published(page).size()==2);
        check(ReleaseNews.published("### Yenilikler\n- Bir\n### What’s new\n").isEmpty());
        check(ReleaseNews.unknown("{\"body\":\""+page.replace("\r\n","\\r\\n")+"\"}").equals(List.of(new ReleaseNews.Entry("Bir","One"))));
        check(ReleaseNews.unknown("{\"body\":null}").isEmpty());
        Path quiet=Files.createTempDirectory("orbit-later-");
        check(!ReleaseNotice.paused(quiet,1000));
        ReleaseNotice.pause(quiet,1000);
        check(ReleaseNotice.paused(quiet,1000)&&ReleaseNotice.paused(quiet,ReleaseNotice.PAUSE+999));
        check(!ReleaseNotice.paused(quiet,ReleaseNotice.PAUSE+1000)&&!ReleaseNotice.paused(quiet,999));
        // A new version says once that it has arrived, also after one that left nothing behind.
        check(ReleaseMenu.arrived(quiet,126,false)&&!ReleaseMenu.arrived(quiet,126,false)&&ReleaseMenu.arrived(quiet,127,false));
        // Somebody went back on purpose, or installed Orbit for the first time.
        check(!ReleaseMenu.arrived(quiet,126,false));
        Files.delete(quiet.resolve("last-build"));check(!ReleaseMenu.arrived(quiet,126,true));
        check(ReleaseInfo.name("4.4.126",126).equals("4.4.126")&&ReleaseInfo.name("4.4.0",125).equals("4.4.0 (125)"));
        Files.delete(quiet.resolve("last-build"));Files.delete(quiet.resolve("update-later"));Files.delete(quiet);
        refuse(()->verified(new byte[MAX_JSON+1],installed));
        refuse(()->verified(envelope,new Stamp(21,"4",b64(new byte[32]))));
        refuse(()->Stamp.make("21","4",installed.pin().replace("=","")));
        refuse(()->Stamp.make("0","4",installed.pin()));
        refuse(()->Stamp.make("21","next",installed.pin()));
        byte[] bad=envelope.clone();
        bad[15]=bad[15]=='a'?(byte)'b':(byte)'a';
        refuse(()->verified(bad,installed));
        for(String malformed:List.of(info.replace("windows","mac"),info.replace("Windows.zip","other.zip"),
                info.replace("5.0.0","5-rc"),info.replace("\"schema\":1","\"schema\":2"),
                info.replace("\"build\":22","\"build\":22,\"build\":23"),info.replace(":22",":2.2e1"),
                info.replace(":22",":0"),info.replace(":22",":\"22\""),info.replace(":22",":2147483648"),
                info.replace("\"byteCount\":"+Files.size(zip),"\"byteCount\":2147483647"),
                info.replace("\"schema\":1","\"schema\":1,\"url\":\"outside\""),info+"{}")){
            refuse(()->verified(sign(malformed),installed));
        }
        refuse(()->new ReleaseInfo(22,"5",release.bytes()+1,release.sha256()).checkZip(zip));
        refuse(()->new ReleaseInfo(22,"5",release.bytes(),"0".repeat(64)).checkZip(zip));
    }
    private static void archives(Path dir,Stamp newer)throws Exception{
        for(String extra:List.of("../other","Orbit/../outside","Orbit/./folder","/Orbit/absolute",
                "Orbit/CON.txt","Orbit/c:bad","Orbit/trailing. ","Orbit/app/ORBIT.JAR","Orbit//double")){
            Path zip=archive(dir,newer,extra);
            var release=verified(sign(payload(zip)),installed);
            refuse(()->UpdateLayout.extract(zip,dir.resolve("outside-"+UUID.randomUUID()),release,installed));
            check(Files.notExists(dir.resolve("outside")));
        }
        String pin=installed.pin();
        byte[] different=Base64.getDecoder().decode(pin);
        different[0]^=1;
        for(Stamp mismatch:List.of(installed,new Stamp(22,"5.0.1",pin),new Stamp(22,"5.0.0",b64(different)))){
            Path wrong=archive(dir,mismatch,null);
            var release=verified(sign(payload(wrong)),installed);
            refuse(()->UpdateLayout.extract(wrong,dir.resolve("mismatch-"+UUID.randomUUID()),release,installed));
        }
    }
    private static void swap(Path root,Path zip,boolean portable)throws Exception{
        Path parent=Files.createDirectory(root.resolve(portable?"Taşınabilir Orbit":"Tam kurulum"));
        Path data=Files.createDirectory(parent.resolve("data"));
        Path file=Files.writeString(data.resolve("focus-history.tsv"),"unchanged");
        Path jar=portable?parent.resolve("Orbit.jar"):parent.resolve("Orbit/app/Orbit.jar");
        if(portable)Files.writeString(parent.resolve("Orbit.cmd"),"unchanged");
        else for(String name:List.of("Orbit.exe","app/Orbit.cfg","runtime/bin/server/jvm.dll","runtime/bin/javaw.exe")){
            Path part=parent.resolve("Orbit/"+name);
            Files.createDirectories(part.getParent());Files.writeString(part,"installed");
        }
        Files.write(jar,jar(installed));
        UpdateLayout app=UpdateLayout.identify(jar);
        check(app.portable()==portable);
        var release=verified(sign(payload(zip)),installed);
        Path work=app.workspace(data);
        byte[] oldJar=Files.readAllBytes(jar);
        Files.writeString(jar,"changed",StandardOpenOption.APPEND);
        refuse(()->app.writable(data));
        Files.write(jar,oldJar);
        refuse(()->app.writable(parent));
        if(!portable){
            Files.writeString(app.target().resolve("My note"),"keep");
            refuse(()->app.writable(data));
            Files.delete(app.target().resolve("My note"));
        }
        Path image=work.resolve("next/Orbit");
        var checked=UpdateLayout.extract(zip,work.resolve("next"),release,installed);
        Path injected=Files.createFile(image.resolve("surprise.dll"));
        refuse(()->UpdateLayout.verifyFiles(image,checked));
        Files.delete(injected);
        Path next=portable?image.resolve("app/Orbit.jar"):image;
        Path backup=work.resolve("old");
        String oldDigest=digest(jar);
        refuse(()->UpdateInstaller.replace(app.target(),next,backup,()->{
            app.verifyCurrent(release,checked);throw new IOException("self-test failed");
        }));
        check(oldDigest.equals(digest(jar))&&Files.notExists(backup));
        refuse(()->UpdateInstaller.replace(app.target(),work.resolve("absent"),backup,()->{}));
        check(oldDigest.equals(digest(jar)));
        UpdateInstaller.replace(app.target(),next,backup,()->app.verifyCurrent(release,checked));
        check(Stamp.read(jar).build()==22&&oldDigest.equals(digest(app.jar(backup))));
        // Failed desktop launch after a passing self-test.
        UpdateInstaller.replace(app.target(),backup,next,()->check(oldDigest.equals(digest(jar))));
        check(Stamp.read(jar).equals(installed));
        if(portable)check(Files.readString(parent.resolve("Orbit.cmd")).equals("unchanged"));
        check(Files.readString(file).equals("unchanged"));
    }
    private static void guard(Path root)throws Exception{
        Path home=Files.createDirectory(root.resolve("home"));
        String saved;
        try(var board=new Board(home)){
            var item=new Board.Item("timer",new Point(44,19));
            board.items.add(item);
            var state=item.content;
            check(!UpdateGuard.busy(board));
            for(String pair:List.of("time.session=focus","task.focus.id=task","task.focus.retry=PAUSED")){
                String[] p=pair.split("=");
                state.clear();state.setProperty(p[0],p[1]);check(UpdateGuard.busy(board));
            }
            // A running or paused counter continues in the new version.
            for(String pair:List.of("time.state=running","time.carried=156","time.phase=1","time.segment=x")){
                String[] p=pair.split("=");
                state.clear();state.setProperty(p[0],p[1]);check(!UpdateGuard.busy(board));
            }
            state.clear();state.setProperty("time.state","done");state.setProperty("time.carried","1000");
            check(!UpdateGuard.busy(board));
            board.save(board.snapshot());
            saved=UpdateGuard.saved(home,board.snapshot());
            state.setProperty("note","unsaved");
            refuse(()->UpdateGuard.saved(home,board.snapshot()));
            refuse(()->{try(var other=new Board(home)){throw new AssertionError();}});
        }
        try(var restored=new Board(home)){check(saved.equals(UpdateGuard.saved(home,restored.snapshot())));}
        Files.writeString(home.resolve("workspace.properties"),"bad");
        refuse(()->{try(var unreadable=new Board(home)){throw new AssertionError();}});
        SwingUtilities.invokeAndWait(()->{
            for(Ui.Mode mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
                Ui.activate(mode);
                check(ReleaseMenu.title(false,false,true).equals(mode==Ui.Mode.TR?"Yeni sürüm mevcut":"Update available"));
                var menu=new JPopupMenu();
                new ReleaseMenu(null,null).settings(menu);
                check(menu.getComponentCount()==0);
            }
        });
    }
    public static void main(String[] args)throws Exception{
        Path root=Files.createTempDirectory("orbit-release-").toRealPath();
        try {
            pair=KeyPairGenerator.getInstance("Ed25519").generateKeyPair();
            byte[] encoded=pair.getPublic().getEncoded();
            String pin=b64(Arrays.copyOfRange(encoded,encoded.length-32,encoded.length));
            installed=Stamp.make("21","4.0.0",pin);
            Stamp newer=Stamp.make("22","5.0.0",pin);
            Path zip=archive(root,newer,null);
            channel(zip,newer);
            archives(root,newer);
            swap(root,zip,true);
            swap(root,zip,false);
            guard(root);
            System.out.println("Update · signed ZIP, 2 layouts, 2 rollback stages, session guard, TR/EN, "+denied+" refusals passed");
        }finally{UpdateLayout.delete(root);}
    }
}
