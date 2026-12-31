package orbit;

import java.awt.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.List;
import java.util.stream.Stream;
import javax.swing.SwingUtilities;

/** Damaged, cut, missing and replaced workspace files. All cards are invented. */
public final class BoardRecoveryTest {
    private static final String NAME="workspace.properties";
    private static int checks,folders;
    private static Path root;
    private static void check(boolean ok,String reason){
        checks++;if(!ok)throw new AssertionError(reason);
    }
    private static Path folder(){return root.resolve("Çalışma ğüşöı "+folders++);}
    private static byte[] bytes(Path home,String name)throws IOException{return Files.readAllBytes(home.resolve(name));}
    private static List<String> names(Path home)throws IOException{
        try(var all=Files.list(home)){return all.map(p->p.getFileName().toString()).filter(n->!n.equals("orbit.lock")).sorted().toList();}
    }
    private static byte[] xml(Properties data)throws IOException{
        var out=new ByteArrayOutputStream();data.storeToXML(out,"Orbit");return out.toByteArray();
    }
    /** What build 128 asks of a file. Every value has to pass or nothing opens. */
    private static int earlier(byte[] file)throws IOException{
        var data=new Properties();data.loadFromXML(new ByteArrayInputStream(file));
        check("1".equals(data.getProperty("schema")),"schema");
        var seen=new HashSet<UUID>();
        for(String id:data.getProperty("order","").split(",")){
            if(id.isBlank())continue;
            check(seen.add(UUID.fromString(id)),"one card per number");Objects.requireNonNull(data.getProperty(id+".kind"));
            Integer.parseInt(data.getProperty(id+".x"));Integer.parseInt(data.getProperty(id+".y"));Integer.parseInt(data.getProperty(id+".surface","0"));
        }
        return seen.size();
    }
    private static String text(int i){return "Ders "+i+" · İş, ığdır, şöyle & <böyle> \"tırnak\"\nikinci satır 😀";}
    /** Six cards beside each other, as two saves leave them. */
    private static Properties desk(Path home)throws IOException{
        try(var board=new Board(home)){
            for(int i=0;i<6;i++){
                // Fixed numbers give the entries the same order in every run.
                var item=new Board.Item(new UUID(0x4000L,i+1),i==5?"future":i%2==0?"note":"timer",new Point(24+344*i,24));
                item.content.setProperty("text",text(i));item.locked=i==1;board.items.add(item);
            }
            board.stars.add("timer");board.language=Ui.Mode.EN;
            board.save(board.snapshot());board.save(board.snapshot());
            check(names(home).equals(List.of(NAME)),"nothing changed, so there is nothing to keep");
            return board.snapshot();
        }
    }
    private static void characters()throws Exception{
        Path home=folder();
        for(int plane=0;plane<16;plane++){
            var line=new StringBuilder();
            for(int c=plane<<12;c<(plane+1)<<12;c++)if(c!='\r')line.append((char)c).append(' ');
            try(var board=new Board(home)){
                board.items.clear();
                var item=new Board.Item("note",new Point(1,2));item.content.setProperty("text",line.toString());board.items.add(item);
                board.save(board.snapshot());
            }
            try(var board=new Board(home)){
                check(!board.recovered(),"every text can be read back, block "+plane);
                check(board.items.get(0).content.getProperty("text").equals(line.toString().replace('\uffff','\ufffd')),"text of block "+plane);
                check(earlier(xml(board.snapshot()))==1,"for the earlier version as well");
            }
        }
        // The writer itself refuses what nobody could open again.
        byte[] before=bytes(home,NAME);
        try(var board=new Board(home)){
            for(String broken:List.of("schema","order","x")){
                var data=board.snapshot();
                if(broken.equals("schema"))data.remove("schema");
                else if(broken.equals("order"))data.setProperty("order","no card");
                else data.setProperty(board.items.get(0).id+".x","1.5");
                try{board.save(data);throw new AssertionError("saved without "+broken);}catch(IOException expected){}
            }
        }
        check(Arrays.equals(before,bytes(home,NAME)),"a refused save leaves the file");
    }
    /** The file of a person who already cannot open Orbit. */
    private static void character()throws Exception{
        Path home=folder();var data=desk(home);
        String id=data.getProperty("order").split(",")[2];
        data.setProperty(id+".d.text","Fizik \uffff notu");
        byte[] broken=xml(data);
        try{earlier(broken);throw new AssertionError("the character is harmless");}catch(InvalidPropertiesFormatException expected){}
        Files.write(home.resolve(NAME),broken);
        try(var look=new Board(home)){check(look.recovered(),"damage is known");}
        check(names(home).equals(List.of(NAME))&&Arrays.equals(broken,bytes(home,NAME)),"opening alone changes nothing");
        var expected=(Properties)data.clone();expected.setProperty(id+".d.text","Fizik \ufffd notu");
        try(var board=new Board(home)){
            check(board.snapshot().equals(expected),"every card, place, text and setting");
            check(board.kept().isEmpty(),"nothing is said before it is true");
            board.save(board.snapshot());
            var kept=board.kept();
            check(kept.size()==1&&kept.get(0).reason()==Board.Reason.REPAIRED&&kept.get(0).name().equals(NAME+".kept-1"),"named "+kept);
            check(!board.recovered()&&board.kept().isEmpty(),"told once");
            board.stars.add("note");board.save(board.snapshot());
        }
        check(names(home).equals(List.of(NAME,NAME+".kept-1",NAME+".last-good")),"files "+names(home));
        check(Arrays.equals(broken,bytes(home,NAME+".kept-1")),"original bytes");
        check(earlier(bytes(home,NAME))==6&&earlier(bytes(home,NAME+".last-good"))==6,"the earlier version opens both");
    }
    private static void places()throws Exception{
        for(String value:Arrays.asList(null,"","abc","1.5","-7.2","99999999999","NaN"))for(String side:List.of("x","y")){
            Path home=folder();var data=desk(home);
            String[] ids=data.getProperty("order").split(",");String key=ids[1]+"."+side;
            if(value==null)data.remove(key);else data.setProperty(key,value);
            if("abc".equals(value)){data.setProperty(ids[1]+".surface","?");data.setProperty("order",data.getProperty("order")+","+ids[0]);}
            byte[] broken=xml(data);Files.write(home.resolve(NAME),broken);
            try(var board=new Board(home)){
                check(board.items.size()==6&&board.recovered(),"all cards "+value);
                var card=board.items.get(1);
                check(card.content.getProperty("text").equals(text(1))&&card.locked,"content "+value);
                if("1.5".equals(value)||"-7.2".equals(value)){
                    int near=value.equals("1.5")?2:-7;
                    check(card.preferredFrame().getLocation().equals(side.equals("x")?new Point(near,24):new Point(368,near)),"nearest whole place");
                }else for(var other:board.items)check(other==card||!Cards.list.contains(other.kind)||!other.preferredFrame().intersects(card.preferredFrame()),"a free place "+value);
                var saved=board.snapshot();
                for(int i=0;i<6;i++)if(i!=1)check(saved.getProperty(ids[i]+".x").equals(""+(24+344*i))&&saved.getProperty(ids[i]+".y").equals("24"),"other cards stay");
                board.save(board.snapshot());
            }
            check(Arrays.equals(broken,bytes(home,NAME+".kept-1"))&&earlier(bytes(home,NAME))==6,"kept and repaired");
        }
        // Without a kind the card cannot be drawn, but its text is not thrown away.
        Path home=folder();var data=desk(home);String id=data.getProperty("order").split(",")[0];
        data.remove(id+".kind");Files.write(home.resolve(NAME),xml(data));
        try(var board=new Board(home)){
            check(board.items.size()==6&&!Cards.list.contains(board.items.get(0).kind)&&board.items.get(0).content.getProperty("text").equals(text(0)),"text without a kind");
        }
        // A number in the order that is no number, or no order at all.
        for(String order:Arrays.asList("no card,"+data.getProperty("order"),null)){
            if(order==null)data.remove("order");else data.setProperty("order",order);
            data.setProperty(id+".kind","note");data.setProperty(id+".d.a.kind","x");Files.write(home.resolve(NAME),xml(data));
            try(var board=new Board(home)){check(board.items.size()==6,"cards without a clean order");}
        }
    }
    /** A cut at any byte, also inside a letter, a number or an entity. */
    private static void cuts()throws Exception{
        Path home=folder();desk(home);byte[] whole=bytes(home,NAME);Path file=home.resolve(NAME);
        int opened=0;
        for(int size=0;size<whole.length-20;size+=size<400?1:7){
            byte[] cut=size%3==0?Arrays.copyOf(Arrays.copyOf(whole,size),whole.length):Arrays.copyOf(whole,size);
            Files.write(file,cut);
            try(var board=new Board(home)){
                opened++;
                for(var item:board.items)if(item.content.containsKey("text"))check(item.content.getProperty("text").endsWith("ikinci satır 😀"),"only finished texts");
                check(earlier(xml(board.snapshot()))==board.items.size(),"what was read can be saved");
            }catch(Board.Unreadable nothing){check(size<whole.length/2,"something can be read at "+size);}
            check(Arrays.equals(cut,bytes(home,NAME))&&names(home).size()==1,"bytes at "+size);
        }
        check(opened>20,"cut files that open");
        // With a good copy no card is missing.
        Files.write(home.resolve(NAME+".last-good"),whole);
        for(int size:new int[]{0,1,whole.length/3,whole.length/2,whole.length-40}){
            Files.write(file,Arrays.copyOf(whole,size));
            try(var board=new Board(home)){check(board.items.size()==6&&Arrays.equals(xml(board.snapshot()),whole),"good copy at "+size);}
        }
        byte[] cut=Arrays.copyOf(whole,whole.length/2);Files.write(file,cut);
        try(var board=new Board(home)){
            board.stars.add("note");board.save(board.snapshot());
            var kept=board.kept().get(0);check(kept.reason()==Board.Reason.BACKUP&&kept.since()!=null,"told that it is the copy");
            check(Arrays.equals(whole,bytes(home,NAME+".last-good")),"a damaged file never becomes the good copy");
        }
        check(Arrays.equals(cut,bytes(home,NAME+".kept-1")),"cut file kept");
        // A damaged copy is no copy. An older one with fewer cards does not win either.
        Files.write(home.resolve(NAME+".last-good"),cut);Files.write(file,new byte[0]);
        refused(home,Board.Unreadable.class);
        try(var small=new Board(folder())){Files.write(home.resolve(NAME+".last-good"),xml(small.snapshot()));}
        Files.write(file,Arrays.copyOf(whole,whole.length-40));
        try(var board=new Board(home)){check(board.items.size()>=5,"more cards in the cut file");}
    }
    private static void refused(Path home,Class<?> kind)throws IOException{
        var before=names(home);byte[] file=bytes(home,NAME);
        try(var unused=new Board(home)){throw new AssertionError("opened");}
        catch(IOException expected){check(kind.isInstance(expected),"refusal "+expected);}
        check(names(home).equals(before)&&Arrays.equals(file,bytes(home,NAME)),"a refusal changes nothing");
    }
    private static void nothing()throws Exception{
        for(byte[] file:List.of(new byte[0],new byte[300],"bad".getBytes(StandardCharsets.UTF_8))){
            Path home=folder();Files.createDirectories(home);Files.write(home.resolve(NAME),file);
            refused(home,Board.Unreadable.class);
            try(var board=new Board(home,true)){
                check(board.items.isEmpty()&&Arrays.equals(file,bytes(home,NAME)),"empty desk by choice");
                board.items.add(new Board.Item("note",new Point(1,1)));board.save(board.snapshot());
                check(board.kept().get(0).reason()==Board.Reason.EMPTY,"reason");
            }
            check(Arrays.equals(file,bytes(home,NAME+".kept-1"))&&earlier(bytes(home,NAME))==1,"kept beside the new desk");
        }
        // A file of a newer Orbit is not damaged. Nobody may start over it, not even with a flaw in it.
        Path home=folder();var data=desk(home);data.setProperty("schema","2");
        for(String text:List.of("fine","\uffff")){
            data.setProperty("future",text);byte[] file=xml(data);Files.write(home.resolve(NAME),file);
            for(boolean anew:new boolean[]{true,false})try(var unused=new Board(home,anew)){throw new AssertionError("newer file opened");}
            catch(Board.Unreadable wrong){throw new AssertionError("newer file called damaged");}
            catch(IOException expected){check(Arrays.equals(file,bytes(home,NAME)),"newer file kept");}
        }
        // The file is gone, the good copy is not pushed out by the new desk.
        home=folder();desk(home);byte[] whole=bytes(home,NAME);
        Files.move(home.resolve(NAME),home.resolve(NAME+".last-good"));
        try(var board=new Board(home)){
            check(board.items.isEmpty()&&board.recovered(),"empty as before");
            for(int i=0;i<3;i++){board.items.add(new Board.Item("note",new Point(400*i,1)));board.save(board.snapshot());}
            check(board.kept().get(0).reason()==Board.Reason.MISSING&&Arrays.equals(whole,bytes(home,NAME+".kept-1")),"earlier desk kept");
        }
        home=folder();desk(home);try(var board=new Board(home)){check(!board.recovered(),"a new user is told nothing");}
    }
    private static void copies()throws Exception{
        Path home=folder();desk(home);byte[] first=bytes(home,NAME);
        try(var board=new Board(home)){
            check(names(home).size()==1,"opening writes nothing");
            board.stars.add("a");board.save(board.snapshot());byte[] second=bytes(home,NAME);
            check(Arrays.equals(first,bytes(home,NAME+".last-good")),"the state before");
            board.save(board.snapshot());check(Arrays.equals(first,bytes(home,NAME+".last-good")),"an equal save keeps the older state");
            board.stars.add("b");board.save(board.snapshot());check(Arrays.equals(second,bytes(home,NAME+".last-good")),"moves on");
            // Something that holds the copy must not hold back the desk.
            Path copy=home.resolve(NAME+".last-good");Files.delete(copy);Files.createDirectory(copy);Files.writeString(copy.resolve("in use"),"x");
            board.stars.add("c");board.save(board.snapshot());
            check(new BoardFile(bytes(home,NAME)).root.getProperty("stars").endsWith("a,b,c")&&board.kept().isEmpty(),"saved without the copy");
            check(names(home).stream().noneMatch(n->n.endsWith(".tmp")),"no leftovers");
        }
        // The way for the file is blocked after the original was kept. The next try goes on and keeps it once.
        home=folder();var data=desk(home);data.setProperty("note","\uffff");byte[] broken=xml(data);Path file=home.resolve(NAME);
        Files.write(home.resolve(NAME+".kept-1"),first);Files.write(file,broken);
        try(var board=new Board(home)){
            Files.delete(file);Files.createDirectory(file);Files.writeString(file.resolve("in use"),"x");
            for(int i=0;i<2;i++){
                try{board.save(board.snapshot());throw new AssertionError("saved over a folder");}catch(IOException expected){}
                check(board.kept().isEmpty()&&board.recovered(),"nothing claimed after a failed save");
            }
            Files.delete(file.resolve("in use"));Files.delete(file);
            board.save(board.snapshot());check(board.kept().size()==1,"told after the save");
        }
        check(Arrays.equals(first,bytes(home,NAME+".kept-1"))&&Arrays.equals(broken,bytes(home,NAME+".kept-2"))&&names(home).size()==3,"each once "+names(home));
        // Deep folders with Turkish names.
        Path deep=folder();for(int i=0;i<6;i++)deep=deep.resolve("Çok uzun klasör adı ğüşiöç İI "+"ı".repeat(30));
        desk(deep);check(deep.toString().length()>300,"long path");
        try(var board=new Board(deep)){board.stars.add("x");board.save(board.snapshot());check(names(deep).size()==2,"copy in a long path");}
    }
    /** A file put back by hand or by a sync program while Orbit is open. */
    private static void replaced()throws Exception{
        Path home=folder();desk(home);Path file=home.resolve(NAME);byte[] first=bytes(home,NAME);
        var time=Files.getLastModifiedTime(file);
        try(var board=new Board(home)){
            // The same size and the same time, only another place.
            byte[] other=new String(first,StandardCharsets.UTF_8).replace(">368<",">369<").getBytes(StandardCharsets.UTF_8);
            check(other.length==first.length&&!Arrays.equals(other,first),"another desk");
            Files.write(file,other);Files.setLastModifiedTime(file,time);
            board.stars.add("a");board.save(board.snapshot());byte[] mine=bytes(home,NAME);
            var kept=board.kept();
            check(kept.size()==1&&kept.get(0).reason()==Board.Reason.REPLACED&&Arrays.equals(other,bytes(home,kept.get(0).name())),"other file kept");
            check(Arrays.equals(first,bytes(home,NAME+".last-good")),"a foreign file is not the last good state");
            check(new BoardFile(mine).root.equals(board.snapshot()),"the desk on the screen is saved");
            // Also without a change here, and for something that is no desk at all.
            Files.write(file,new byte[]{1,2,3});board.save(board.snapshot());
            check(board.kept().get(0).name().equals(NAME+".kept-2")&&Arrays.equals(mine,bytes(home,NAME)),"any foreign bytes");
            // The same file again and again is kept once.
            for(int i=0;i<3;i++){Files.write(file,other);board.stars.add("b"+i);board.save(board.snapshot());check(board.kept().size()==1,"told each time");}
            check(names(home).size()==4,"one copy "+names(home));
            // Taking the file away, or writing what Orbit is about to write, loses nothing.
            Files.delete(file);board.save(board.snapshot());check(Files.exists(file)&&board.kept().isEmpty(),"written again");
            board.stars.add("c");Files.write(file,xml(board.snapshot()));board.save(board.snapshot());check(board.kept().isEmpty(),"the same content");
            // What cannot be read cannot be kept, so it has to stay where it is.
            Files.delete(file);Files.createDirectory(file);board.stars.add("d");
            try{board.save(board.snapshot());throw new AssertionError("unread file replaced");}catch(IOException expected){}
            check(Files.isDirectory(file),"what cannot be read is not replaced");Files.delete(file);board.save(board.snapshot());
        }
        // Damaged and then replaced before the first save. Both are kept.
        home=folder();var data=desk(home);data.setProperty("note","\uffff");byte[] broken=xml(data);file=home.resolve(NAME);Files.write(file,broken);
        try(var board=new Board(home)){
            byte[] other=new String(first,StandardCharsets.UTF_8).replace(">368<",">369<").getBytes(StandardCharsets.UTF_8);
            Files.write(file,other);board.save(board.snapshot());
            check(board.kept().stream().map(Board.Kept::reason).toList().equals(List.of(Board.Reason.REPAIRED,Board.Reason.REPLACED)),"both reasons");
            check(Arrays.equals(broken,bytes(home,NAME+".kept-1"))&&Arrays.equals(other,bytes(home,NAME+".kept-2")),"both files");
        }
        try(var board=new Board(home)){check(!board.recovered()&&board.items.size()==6,"opens cleanly");}
    }
    private static void words(){
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);var texts=new HashSet<String>();
            for(var reason:Board.Reason.values()){
                String text=Orbit.told(new Board.Kept(reason,NAME+".kept-1",java.nio.file.attribute.FileTime.fromMillis(1_798_700_000_000L)));
                check(text.endsWith(" "+NAME+".kept-1")&&texts.add(text),"names the file");
                check(mode==Ui.Mode.TR||!text.matches("(?s).*[çğışöüİ].*"),"English "+text);
                check(reason!=Board.Reason.BACKUP||text.contains("2026"),"date of the copy "+text);
            }
        }
        for(String key:List.of("Boş masaüstüyle başla","Kart düzeni dosyası okunamadı, sağlam bir kopyası da yok.","Boş masaüstüyle başlarsan okunamayan dosya aynı klasörde saklanır."))
            check(Strings.EN.containsKey(key),"English for "+key);
        Ui.activate(Ui.Mode.TR);
    }
    public static void main(String[] args)throws Exception{
        root=Files.createTempDirectory("orbit-recovery-");
        try{
            characters();character();places();cuts();nothing();copies();replaced();
            SwingUtilities.invokeAndWait(BoardRecoveryTest::words);
            System.out.println("Board recovery · "+checks+" checks passed, every character, places, cuts, copies, replaced files, long paths and TR/EN");
        }finally{
            try(Stream<Path> all=Files.walk(root)){for(Path p:all.sorted(Comparator.reverseOrder()).toList())Files.delete(p);}
        }
    }
}
