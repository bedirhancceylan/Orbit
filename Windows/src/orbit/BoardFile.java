package orbit;

import java.awt.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.List;
import java.util.regex.*;

/** What the bytes of a workspace say. A value that cannot be used never takes
 * the others with it. Reading changes nothing on the disk. */
final class BoardFile {
    private static final Pattern ENTRY=Pattern.compile("<entry key=\"([^\"<]*)\"\\s*(?:/>|>([^<]*)</entry>)");
    private static final Pattern ESCAPE=Pattern.compile("&(?:(lt|gt|amp|quot|apos)|#([0-9]{1,8})|#x([0-9a-fA-F]{1,6}));");
    private static final int EDGE=24,STEP=WidgetSize.WIDTH+EDGE;
    final Properties root;
    final List<Board.Item> items=new ArrayList<>();
    /** Every value was there and could be used. */
    boolean sound=true;
    /** False when a part of the file is gone, and cards or texts may be gone with it. */
    boolean complete=true;

    BoardFile(byte[] bytes) throws IOException {
        Properties strict=new Properties();
        try{strict.loadFromXML(new ByteArrayInputStream(bytes));}
        catch(IOException|RuntimeException broken){strict=entries(new String(bytes,StandardCharsets.UTF_8));sound=false;}
        root=strict;
        String schema=root.getProperty("schema");
        if(schema!=null&&!schema.equals("1"))throw new IOException("Çalışma alanı bu sürümle uyumsuz.");
        if(schema==null)sound=complete=false;
        cards();
    }
    /** One character the reader refuses, or a cut, makes the whole document
     * invalid. The finished entries in it are still as they were written. */
    private Properties entries(String text){
        Properties found=new Properties();
        Matcher entry=ENTRY.matcher(text);
        int count=0;
        for(;entry.find();count++)found.setProperty(plain(entry.group(1)),entry.group(2)==null?"":plain(entry.group(2)));
        int begun=0;
        for(int at=text.indexOf("<entry");at>=0;at=text.indexOf("<entry",at+1))begun++;
        complete=begun==count&&text.contains("</properties>")&&text.indexOf('\0')<0;
        return found;
    }
    private static String plain(String text){
        return ESCAPE.matcher(text).replaceAll(m->{
            String c="\ufffd";
            if(m.group(1)!=null)c=switch(m.group(1)){case "lt" -> "<";case "gt" -> ">";case "amp" -> "&";case "quot" -> "\"";default -> "'";};
            else{
                int code=m.group(2)!=null?Integer.parseInt(m.group(2)):Integer.parseInt(m.group(3),16);
                if(Character.isValidCodePoint(code))c=Character.toString(code);
            }
            return Matcher.quoteReplacement(c);
        }).replace('\uffff','\ufffd');
    }
    private void cards(){
        NavigableSet<String> names=new TreeSet<>(root.stringPropertyNames());
        Set<String> order=new LinkedHashSet<>();
        Set<UUID> seen=new HashSet<>();
        if(root.getProperty("order")==null)sound=complete=false;
        for(String id:root.getProperty("order","").split(",")){
            if(id.isBlank())continue;
            try{
                if(seen.add(UUID.fromString(id)))order.add(id);else sound=false;
            }catch(IllegalArgumentException invalid){sound=complete=false;}
        }
        // A card that the damaged order no longer names is still in the file.
        if(!complete)for(String key:names){
            if(!key.endsWith(".kind")||key.indexOf('.')!=key.length()-5)continue;
            String id=key.substring(0,key.length()-5);
            try{if(seen.add(UUID.fromString(id)))order.add(id);}catch(IllegalArgumentException ignored){/* no card */}
        }
        List<Board.Item> adrift=new ArrayList<>();
        for(String id:order){
            String p=id+".",kind=root.getProperty(p+"kind");
            if(kind==null){
                sound=complete=false;
                // Without its kind the card cannot be shown, but what it holds goes on in the file.
                if(names.subSet(p,id+"/").isEmpty())continue;
                kind="unknown";
            }
            Integer x=whole(p+"x"),y=whole(p+"y");
            Board.Item item=new Board.Item(UUID.fromString(id),kind,new Point(x==null?0:x,y==null?0:y));
            if(x==null||y==null)adrift.add(item);
            item.compact=Boolean.parseBoolean(root.getProperty(p+"compact"));
            item.locked=Boolean.parseBoolean(root.getProperty(p+"locked"));
            if(root.getProperty(p+"grew")!=null)item.grew=Boolean.valueOf(root.getProperty(p+"grew"));
            Integer surface=root.getProperty(p+"surface")==null?Integer.valueOf(0):whole(p+"surface");
            item.surface=surface==null?0:Math.floorMod(surface,3);
            for(String name:names.subSet(p+"d.",p+"d/"))
                item.content.setProperty(name.substring(p.length()+2),root.getProperty(name));
            items.add(item);
        }
        for(var item:List.copyOf(adrift)){
            adrift.remove(item);
            for(int i=0;;i++){
                Rectangle home=new Rectangle(EDGE+i%4*STEP,EDGE+i/4*STEP,WidgetSize.WIDTH,WidgetSize.WIDTH);
                item.place(home.getLocation());
                // A card of a newer version has no size here and is not on the desktop either.
                if(items.stream().noneMatch(other->other!=item&&!adrift.contains(other)&&Cards.list.contains(other.kind)
                    &&other.preferredFrame().intersects(home)))break;
            }
        }
    }
    /** A place with a fraction is still a place. Null when there is none. */
    private Integer whole(String key){
        String text=root.getProperty(key,"").strip();
        try{return Integer.valueOf(text);}
        catch(NumberFormatException invalid){
            sound=false;
            try{
                double near=Double.parseDouble(text);
                return Math.abs(near)<=1_000_000?Integer.valueOf((int)Math.round(near)):null;
            }catch(NumberFormatException none){return null;}
        }
    }
}
