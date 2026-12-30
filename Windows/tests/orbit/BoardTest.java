package orbit;

import java.awt.Point;
import java.io.*;
import java.nio.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.atomic.AtomicBoolean;
import javax.imageio.ImageIO;

public final class BoardTest {
    private static void check(boolean condition,String reason){
        if(!condition)throw new AssertionError(reason);
    }
    private static void blocked(Path home){
        try(Board unused=new Board(home)){throw new AssertionError("Invalid or busy board opened");}
        catch(IOException expected){/* lock or malformed workspace */}
    }
    private static void store(Path home)throws Exception{
        Properties expected;
        AtomicBoolean error=new AtomicBoolean();
        try(Board board=new Board(home);Orbit.Writer writer=new Orbit.Writer(board,()->error.set(true))){
            blocked(home);
            var t=new Board.Item("timer",new Point(-280,60));
            t.compact=true;t.locked=true;t.surface=2;t.content.setProperty("time.label","Çalışma & <Odak>\n90 dakika");
            check(t.frame().getSize().equals(WidgetSize.WIDE.size()),"A retired small timer opens at the shared size");
            var note=new Board.Item("note",new Point(201,90));
            var future=new Board.Item("unrecognized",new Point(555,90));future.content.setProperty("future.value","kept");
            board.items.addAll(List.of(t,note,future));board.protectIcons=false;board.stars.add("timer");
            Properties original=board.snapshot();
            for(int i=0;i<40;i++){
                note.content.setProperty("text","Gün "+i);writer.schedule(board.snapshot());
            }
            check(!original.containsKey(note.id+".d.text"),"Mutable snapshot");
            writer.finishPending();expected=board.snapshot();
            check(!error.get(),"Writer failure");
        }
        // A fresh Windows user must not see another account's widgets, paths,
        // favorites or timer labels, even when a saved profile exists nearby.
        Path second=Files.createTempDirectory(home,"profile-");
        try(Board clean=new Board(second)){
            check(clean.items.isEmpty() && clean.stars.isEmpty(),"New user inherited an old workspace");
            check(!Files.exists(second.resolve("workspace.properties")),"Fresh profile seeded before first edit");
            check(!clean.snapshot().toString().contains("Çalışma"),"Private subject crossed profiles");
        }finally{
            Files.deleteIfExists(second.resolve("orbit.lock"));
            Files.deleteIfExists(second);
        }
        try(Board restored=new Board(home)){
            check(restored.items.size()==3,"Item count");
            check(restored.snapshot().equals(expected),"Round-trip data");
            check("Gün 39".equals(restored.items.get(1).content.getProperty("text")),"Last edit lost");
            check(!restored.protectIcons&&restored.stars.contains("timer"),"Preferences");
        }
        Path path=home.resolve("workspace.properties");
        for(String schema:new String[]{"2","1","malformed"}){
            Properties corrupt=new Properties();corrupt.setProperty("schema",schema);corrupt.setProperty("order","bad-id");
            if(schema.equals("malformed"))Files.writeString(path,"<missing>");
            else try(OutputStream out=Files.newOutputStream(path)){corrupt.storeToXML(out,"test");}
            byte[] before=Files.readAllBytes(path);
            blocked(home);check(Arrays.equals(before,Files.readAllBytes(path)),"Invalid workspace was overwritten");
        }
    }
    private static void cli(Path home)throws Exception{
        Path marker=home.resolve("test launch.ok"),icon=home.resolve("Orbit.ico"),preview=home.resolve("catalog.png");
        Orbit.command("--self-test",marker);
        check(Files.readString(marker).equals("OK"),"Missing marker");
        for(String action:List.of("--icon","--preview","--self-test")){
            try{Orbit.command(action,marker);throw new AssertionError("Existing file modified");}
            catch(FileAlreadyExistsException correct){}
            check(Files.readString(marker).equals("OK"),"Marker changed");
        }
        Orbit.command("--icon",icon);
        byte[] bytes=Files.readAllBytes(icon);ByteBuffer ico=ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN);
        check(ico.getShort()==0&&ico.getShort()==1,"Bad ICO header");
        int count=ico.getShort();check(count>=3,"ICO size count");
        for(int i=0;i<count;i++){
            int index=6+16*i,width=Byte.toUnsignedInt(ico.get(index));if(width==0)width=256;
            var image=ImageIO.read(new ByteArrayInputStream(bytes,ico.getInt(index+12),ico.getInt(index+8)));
            check(image!=null&&image.getWidth()==width&&image.getHeight()==width,"Invalid ICO entry");
        }
        Orbit.command("--preview",preview);
        var image=ImageIO.read(preview.toFile());
        check(image.getWidth()==1160&&image.getHeight()==794,"Catalog dimensions");
        check(image.getRGB(40,180)!=image.getRGB(280,180),"Flat catalog");
    }
    public static void main(String[] args)throws Exception{
        Path home=Files.createTempDirectory("orbit-board-test-");
        try{
            store(home);cli(home);
            System.out.println("Board · exclusive lock, 40 edits, snapshots, recovery, ICO, catalog and "+Cards.list.size()+" previews passed");
        }finally{
            for(String file:List.of("workspace.properties","orbit.lock","test launch.ok","Orbit.ico","catalog.png"))
                Files.deleteIfExists(home.resolve(file));
            Files.deleteIfExists(home);
        }
    }
}
