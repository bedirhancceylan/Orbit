package orbit;

import java.awt.*;
import java.io.*;
import java.nio.channels.*;
import java.nio.file.*;
import java.nio.file.attribute.FileTime;
import java.util.*;
import java.util.List;

/** One local data directory per Windows profile. Unknown card fields round-trip. */
final class Board implements AutoCloseable {
    static final class Item {
        final String kind;
        final UUID id;
        // Only explicit placement, locking the visible seat and undo change
        // preferred. A monitor fallback never belongs in workspace.properties.
        private Point preferred;
        private Point screenFix,iconFix;
        /** Set when cards grew while the screen of this one was away. True for a card that grew itself.
         * Its place is looked at once more when that screen is back, unless the person chose another one. */
        Boolean grew;
        boolean locked, compact;
        int surface;
        final Properties content=new Properties();
        Item(String kind,Point at){this(UUID.randomUUID(),kind,at);}
        Item(UUID id,String kind,Point point){this.id=id;this.kind=kind;place(point);}
        Dimension size(){return Cards.size(kind);}
        Rectangle preferredFrame(){return new Rectangle(preferred,size());}
        Rectangle screenFrame(){return new Rectangle(screenFix==null?preferred:screenFix,size());}
        Rectangle frame(){return iconFix==null?screenFrame():new Rectangle(iconFix,size());}
        void place(Point at){preferred=new Point(at);screenFix=iconFix=null;grew=null;}
        void fitScreen(Point at){screenFix=at.equals(preferred)?null:new Point(at);iconFix=null;}
        void avoidIcon(Point at){iconFix=at.equals(screenFrame().getLocation())?null:new Point(at);}
    }
    /** Nothing in the file could be used and there is no good copy. The bytes stay as they are. */
    static final class Unreadable extends IOException {
        Unreadable(){super("Çalışma alanı okunamadı. Mevcut dosya korunuyor.");}
    }
    /** Why a file was kept under another name. */
    enum Reason { REPAIRED, BACKUP, EMPTY, MISSING, REPLACED }
    record Kept(Reason reason,String name,FileTime since){}
    final List<Item> items=new ArrayList<>();
    final Set<String> stars=new LinkedHashSet<>();
    private final Path path,backup;
    /** The bytes this desk came from, and why they still have to be kept aside. */
    private byte[] known;
    private Reason due;
    private FileTime since;
    private final List<Kept> kept=new ArrayList<>();
    private final FileChannel channel;
    private final FileLock lock;
    boolean protectIcons=true;
    boolean autoShift;
    boolean reduceMotion;
    /** The sizes that every place on this desk was chosen for. A card that grows gives this a new value. */
    private static final String SIZES="320.2",BEFORE="320";
    private String sizes=SIZES;
    /** The kinds that have grown since this desk was saved. Each of them needs its room once. */
    Set<String> grown(){return SIZES.equals(sizes)?Set.of():BEFORE.equals(sizes)?Set.of("rhythm"):Set.copyOf(Cards.list);}
    void sized(){sizes=SIZES;}
    Ui.Mode language=Ui.Mode.SYSTEM;
    Board(Path home) throws IOException {this(home,false);}
    /** With anew, a file without anything usable leaves an empty desk. It is kept at the first save. */
    Board(Path home,boolean anew) throws IOException {
        Files.createDirectories(home);
        path=home.resolve("workspace.properties");
        backup=home.resolve("workspace.properties.last-good");
        channel=FileChannel.open(home.resolve("orbit.lock"),StandardOpenOption.WRITE,StandardOpenOption.CREATE);
        try {
            lock=channel.tryLock();
            if(lock==null) throw new IOException("Orbit zaten çalışıyor. Bildirim alanındaki simgeye tıkla.");
            // A file that is there but cannot be reached must never look like a new user.
            if(!Files.notExists(path)) read(anew);
            else {
                // A new desk must not push out the good copy of one that disappeared.
                BoardFile good=backup();
                if(good!=null&&!good.items.isEmpty()){due=Reason.MISSING;known=Files.readAllBytes(backup);}
            }
        } catch(Exception e) {
            channel.close();
            if(e instanceof IOException io) throw io;
            throw new IOException("Çalışma alanı okunamadı. Mevcut dosya korunuyor.",e);
        }
    }
    private void read(boolean anew) throws IOException {
        known=Files.readAllBytes(path);
        BoardFile file=new BoardFile(known);
        if(!file.sound){
            due=Reason.REPAIRED;
            BoardFile good=file.complete?null:backup();
            if(good!=null&&good.items.size()>=file.items.size()){
                file=good;due=Reason.BACKUP;since=Files.getLastModifiedTime(backup);
            }else if(file.items.isEmpty()){
                if(!anew)throw new Unreadable();
                due=Reason.EMPTY;return;
            }
        }
        Properties root=file.root;
        try{language=Ui.Mode.valueOf(root.getProperty("language","TR"));}
        catch(IllegalArgumentException ignored){language=Ui.Mode.TR;}
        reduceMotion=Boolean.parseBoolean(root.getProperty("reduceMotion","false"));
        protectIcons=Boolean.parseBoolean(root.getProperty("protect","true"));
        autoShift=Boolean.parseBoolean(root.getProperty("autoShift","false"));
        sizes=root.getProperty("cards");
        for(String s:root.getProperty("stars","").split(",")) if(!s.isEmpty())stars.add(s);
        items.addAll(file.items);
    }
    private BoardFile backup(){
        try{
            BoardFile good=new BoardFile(Files.readAllBytes(backup));
            return good.sound?good:null;
        }catch(IOException none){return null;}
    }
    /** The desk did not come from an intact file. Until the next save the disk still holds the old one. */
    boolean recovered(){return due!=null;}
    /** Files that were kept since the last call, for the person to know. */
    List<Kept> kept(){
        // A lock of its own, the event thread must not wait for a running save.
        synchronized(kept){var list=List.copyOf(kept);kept.clear();return list;}
    }
    private void told(Kept file){synchronized(kept){kept.add(file);}}
    boolean telling(){synchronized(kept){return !kept.isEmpty();}}
    Properties snapshot(){
        Properties root=new Properties();
        root.setProperty("schema","1");
        root.setProperty("language",language.name());
        root.setProperty("stars",String.join(",",stars));
        root.setProperty("reduceMotion",Boolean.toString(reduceMotion));
        root.setProperty("protect",Boolean.toString(protectIcons));
        root.setProperty("autoShift",Boolean.toString(autoShift));
        if(sizes!=null)root.setProperty("cards",sizes);
        StringJoiner order=new StringJoiner(",");
        for(Item item:items) {
            order.add(item.id.toString());
            String p=item.id+".";
            root.setProperty(p+"kind",item.kind);
            root.setProperty(p+"x",Integer.toString(item.preferred.x));
            root.setProperty(p+"y",Integer.toString(item.preferred.y));
            root.setProperty(p+"locked",Boolean.toString(item.locked));
            root.setProperty(p+"compact",Boolean.toString(item.compact));
            root.setProperty(p+"surface",Integer.toString(item.surface));
            if(item.grew!=null)root.setProperty(p+"grew",item.grew.toString());
            for(String k:item.content.stringPropertyNames())root.setProperty(p+"d."+k,storable(item.content.getProperty(k)));
        }
        root.setProperty("order",order.toString());
        return root;
    }
    /** The only character that Properties writes and then refuses to read. */
    private static String storable(String text){return text.replace('\uffff','\ufffd');}
    synchronized void save(Properties data) throws IOException {
        if(!lock.isValid())throw new IOException("Çalışma alanı kilidi geçersiz.");
        var out=new ByteArrayOutputStream();
        data.storeToXML(out,"Orbit");
        byte[] next=out.toByteArray();
        if(!new BoardFile(next).sound)throw new IOException("Kart düzeni geri okunamıyor.");
        // The lock keeps out a second Orbit, not a person or a program that puts another file here.
        // Content decides, since a restored file may carry the size and the time of the old one.
        byte[] disk=Files.notExists(path)?null:Files.readAllBytes(path);
        boolean foreign=disk!=null&&!Arrays.equals(disk,known)&&!Arrays.equals(disk,next);
        if(due==null&&Arrays.equals(next,known)&&Arrays.equals(disk,known))return;
        // A full disk ends here, with every earlier file still in its place.
        Path tmp=staged(next);
        try {
            String aside=due==null?null:aside(known),other=foreign?aside(disk):null;
            if(due==null&&known!=null)try{
                Path copy=staged(known);
                try{replace(copy,backup);}finally{Files.deleteIfExists(copy);}
            }catch(IOException busy){/* The older good copy stays. The desk itself matters more. */}
            replace(tmp,path);
            if(aside!=null)told(new Kept(due,aside,since));
            if(other!=null)told(new Kept(Reason.REPLACED,other,null));
            known=next;due=null;
        } finally {Files.deleteIfExists(tmp);}
    }
    private static void replace(Path from,Path to) throws IOException {
        try {Files.move(from,to,StandardCopyOption.REPLACE_EXISTING,StandardCopyOption.ATOMIC_MOVE);}
        catch(AtomicMoveNotSupportedException ex){Files.move(from,to,StandardCopyOption.REPLACE_EXISTING);}
    }
    /** Complete on the disk and read once more before it takes the place of anything. */
    private Path staged(byte[] bytes) throws IOException {
        Path tmp=Files.createTempFile(path.getParent(),"write-", ".tmp");
        try {
            Files.write(tmp,bytes);
            try(FileChannel file=FileChannel.open(tmp,StandardOpenOption.WRITE)){file.force(true);}
            if(!Arrays.equals(bytes,Files.readAllBytes(tmp)))throw new IOException("Yazılan dosya doğrulanamadı.");
            return tmp;
        } catch(IOException|RuntimeException failure) {
            try{Files.deleteIfExists(tmp);}catch(IOException ignored){/* The first failure counts. */}
            throw failure;
        }
    }
    /** Keeps bytes under a name of their own and never replaces an earlier one. A repeated try finds its own file. */
    private String aside(byte[] bytes) throws IOException {
        for(int i=1;i<10_000;i++){
            Path place=path.resolveSibling("workspace.properties.kept-"+i);
            if(Files.isRegularFile(place)&&Files.size(place)==bytes.length&&Arrays.equals(bytes,Files.readAllBytes(place)))
                return place.getFileName().toString();
            if(!Files.notExists(place,LinkOption.NOFOLLOW_LINKS))continue;
            Path tmp=staged(bytes);
            try{Files.move(tmp,place);}finally{Files.deleteIfExists(tmp);}
            return place.getFileName().toString();
        }
        throw new IOException("Dosya için boş ad yok.");
    }
    public void close() throws IOException {channel.close();}
}
