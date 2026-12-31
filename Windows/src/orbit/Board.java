package orbit;

import java.awt.*;
import java.io.*;
import java.nio.channels.*;
import java.nio.file.*;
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
        boolean locked, compact;
        int surface;
        final Properties content=new Properties();
        Item(String kind,Point at){this(UUID.randomUUID(),kind,at);}
        Item(UUID id,String kind,Point point){this.id=id;this.kind=kind;place(point);}
        Dimension size(){return Cards.size(kind);}
        Rectangle preferredFrame(){return new Rectangle(preferred,size());}
        Rectangle screenFrame(){return new Rectangle(screenFix==null?preferred:screenFix,size());}
        Rectangle frame(){return iconFix==null?screenFrame():new Rectangle(iconFix,size());}
        void place(Point at){preferred=new Point(at);screenFix=iconFix=null;}
        void fitScreen(Point at){screenFix=at.equals(preferred)?null:new Point(at);iconFix=null;}
        void avoidIcon(Point at){iconFix=at.equals(screenFrame().getLocation())?null:new Point(at);}
    }
    final List<Item> items=new ArrayList<>();
    final Set<String> stars=new LinkedHashSet<>();
    private final Path path;
    private final FileChannel channel;
    private final FileLock lock;
    boolean protectIcons=true;
    boolean autoShift;
    boolean reduceMotion;
    /** False once a person has left the count of active installations. Read by its thread. */
    volatile boolean activeCount=true;
    /** False once for a workspace from the time of smaller cards. */
    boolean sized=true;
    Ui.Mode language=Ui.Mode.SYSTEM;
    Board(Path home) throws IOException {
        Files.createDirectories(home);
        path=home.resolve("workspace.properties");
        channel=FileChannel.open(home.resolve("orbit.lock"),StandardOpenOption.WRITE,StandardOpenOption.CREATE);
        try {
            lock=channel.tryLock();
            if(lock==null) throw new IOException("Orbit zaten çalışıyor. Bildirim alanındaki simgeye tıkla.");
            if(Files.exists(path)) read();
        } catch(Exception e) {
            channel.close();
            if(e instanceof IOException io) throw io;
            throw new IOException("Çalışma alanı okunamadı. Mevcut dosya korunuyor.",e);
        }
    }
    private void read() throws IOException {
        Properties root=new Properties();
        try(var stream=Files.newInputStream(path)){root.loadFromXML(stream);}
        if(!"1".equals(root.getProperty("schema"))) throw new IOException("Çalışma alanı bu sürümle uyumsuz.");
        try{language=Ui.Mode.valueOf(root.getProperty("language","TR"));}
        catch(IllegalArgumentException ignored){language=Ui.Mode.TR;}
        reduceMotion=Boolean.parseBoolean(root.getProperty("reduceMotion","false"));
        protectIcons=Boolean.parseBoolean(root.getProperty("protect","true"));
        autoShift=Boolean.parseBoolean(root.getProperty("autoShift","false"));
        activeCount=Boolean.parseBoolean(root.getProperty("activeCount","true"));
        sized=Integer.toString(WidgetSize.WIDTH).equals(root.getProperty("cards"));
        for(String s:root.getProperty("stars","").split(",")) if(!s.isEmpty())stars.add(s);
        Set<UUID> seen=new HashSet<>();
        for(String id:root.getProperty("order","").split(",")){
            if(id.isBlank())continue;
            String p=id+".";
            Item item=new Item(UUID.fromString(id),Objects.requireNonNull(root.getProperty(p+"kind")),
                new Point(Integer.parseInt(root.getProperty(p+"x")),Integer.parseInt(root.getProperty(p+"y"))));
            if(!seen.add(item.id))throw new IOException("Yinelenen kart kimliği. Mevcut dosya korunuyor.");
            item.compact=Boolean.parseBoolean(root.getProperty(p+"compact"));
            item.locked=Boolean.parseBoolean(root.getProperty(p+"locked"));
            item.surface=Math.floorMod(Integer.parseInt(root.getProperty(p+"surface","0")),3);
            for(String name:root.stringPropertyNames())if(name.startsWith(p+"d."))item.content.setProperty(name.substring(p.length()+2),root.getProperty(name));
            items.add(item);
        }
    }
    Properties snapshot(){
        Properties root=new Properties();
        root.setProperty("schema","1");
        root.setProperty("language",language.name());
        root.setProperty("stars",String.join(",",stars));
        root.setProperty("reduceMotion",Boolean.toString(reduceMotion));
        root.setProperty("protect",Boolean.toString(protectIcons));
        root.setProperty("autoShift",Boolean.toString(autoShift));
        root.setProperty("activeCount",Boolean.toString(activeCount));
        if(sized)root.setProperty("cards",Integer.toString(WidgetSize.WIDTH));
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
            for(String k:item.content.stringPropertyNames())root.setProperty(p+"d."+k,item.content.getProperty(k));
        }
        root.setProperty("order",order.toString());
        return root;
    }
    synchronized void save(Properties data) throws IOException {
        if(!lock.isValid())throw new IOException("Çalışma alanı kilidi geçersiz.");
        Path tmp=Files.createTempFile(path.getParent(),"write-", ".tmp");
        try {
            try(OutputStream stream=Files.newOutputStream(tmp)) {data.storeToXML(stream,"Orbit");}
            try(FileChannel file=FileChannel.open(tmp,StandardOpenOption.WRITE)){file.force(true);}
            try {Files.move(tmp,path,StandardCopyOption.REPLACE_EXISTING,StandardCopyOption.ATOMIC_MOVE);}
            catch(AtomicMoveNotSupportedException ex){Files.move(tmp,path,StandardCopyOption.REPLACE_EXISTING);}
        } finally {Files.deleteIfExists(tmp);}
    }
    public void close() throws IOException {channel.close();}
}
