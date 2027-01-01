package orbit;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import java.util.List;
import java.util.stream.Stream;
import javax.swing.SwingUtilities;

/** Half written rows in the study history. All intervals are invented. */
public final class HistoryRecoveryTest {
    private static final ZoneId Z=ZoneId.of("Europe/Istanbul");
    private static final long MIN=60_000,NOW=ZonedDateTime.of(2026,12,30,18,0,0,0,Z).toInstant().toEpochMilli();
    private static final String A=id(1),B=id(2),C=id(3),LAST=id(4),NEXT=id(5);
    private static int checks,folders;
    private static Path root;
    private static String id(int n){return new UUID(0x1234_5678_9abc_4d00L+n,0x8000_0000_0000_0000L+n).toString();}
    private static void check(boolean ok,String reason){
        checks++;if(!ok)throw new AssertionError(reason);
    }
    private static TimeHistory.Entry entry(String id,int hour,String topic){
        long from=NOW-hour*60*MIN;return new TimeHistory.Entry(id,from,from+25*MIN,topic);
    }
    private static String line(TimeHistory.Entry e){return e.id()+"\t"+e.from()+"\t"+e.to()+"\t"+e.topic()+"\n";}
    private static final List<TimeHistory.Entry> EARLIER=List.of(entry(A,9,"Fizik"),entry(B+"/"+A,7,"Işık ve gölge"),entry(C,5,""));
    private static final String START=String.join("",EARLIER.stream().map(HistoryRecoveryTest::line).toList());
    private static byte[] utf(String text){return text.getBytes(StandardCharsets.UTF_8);}
    private static byte[] join(byte[]... parts){
        var out=new ByteArrayOutputStream();for(byte[] p:parts)out.writeBytes(p);return out.toByteArray();
    }
    private static Path file(byte[] content)throws IOException{
        Path dir=Files.createDirectories(root.resolve("Geçmiş ığ "+folders++));
        return Files.write(dir.resolve("focus-history.tsv"),content);
    }
    /** What build 128 asks of the file. One bad row or letter hides the week there. */
    private static int earlier(Path file)throws IOException{
        var seen=new HashMap<String,String>();
        for(String line:Files.readAllLines(file)){
            String[] p=line.split("\t",4);
            check(p.length==4&&Long.parseLong(p[1])<Long.parseLong(p[2]),"row "+line);
            check(seen.put(p[0],line)==null,"written twice "+line);
        }
        return seen.size();
    }
    private static Rhythm.Week week(TimeHistory history){return RhythmTest.recent(history,List.of(),Z,NOW,false);}
    private static boolean holds(byte[] all,byte[] part){return new String(all,StandardCharsets.ISO_8859_1).contains(new String(part,StandardCharsets.ISO_8859_1));}

    /** Opens a file that ends in damage, studies once more and starts again. */
    private static void goesOn(byte[] before,byte[] damage,boolean counted,String what)throws Exception{
        byte[] all=join(before,damage);Path file=file(all),apart=file.resolveSibling("focus-history.tsv.fragment");
        var history=new TimeHistory(file.getParent());
        check(!history.unreadable()&&!history.warning(),"goes on, "+what);
        check(history.lost()==(!counted&&damage.length>0),"says that something is missing, "+what);
        check(week(history).status()==Rhythm.Status.READY&&week(history).today().net()==(counted?100:75)*MIN,"week, "+what);
        for(var row:EARLIER)check(row.equals(history.stored(row.id())),"earlier row, "+what);
        check(Arrays.equals(all,Files.readAllBytes(file))&&!Files.exists(apart),"reading changes nothing, "+what);
        history.save(entry(NEXT,1,"Şiir"));
        check(!history.pending(),"new row, "+what);
        var again=new TimeHistory(file.getParent());
        check(!again.warning()&&!again.lost()&&week(again).today().net()==(counted?125:100)*MIN,"next start, "+what);
        check(earlier(file)==(counted?5:4),"the earlier version reads it too, "+what);
        byte[] left=Files.readAllBytes(file);
        check(holds(left,utf(START)),"earlier bytes stay, "+what);
        if(!holds(left,damage))check(Files.exists(apart)&&holds(Files.readAllBytes(apart),damage),"damaged bytes are kept, "+what);
        try(var names=Files.list(file.getParent())){check(names.count()==(Files.exists(apart)?2:1),"no leftovers, "+what);}
    }
    private static void cuts()throws Exception{
        for(var last:List.of(entry(LAST,3,"Ağaç ve çiçek ş"),entry(LAST+"/"+A,3,"Ders 😀"))){
            byte[] row=utf(line(last));int topic=line(last).lastIndexOf('\t')+1;
            for(int size=0;size<row.length;size++){
                byte[] cut=Arrays.copyOf(row,size);boolean counted=size>=topic;
                goesOn(utf(START),cut,counted,"cut at "+size);
                // The rest of the row never reached the disk, only its length did.
                if(size%5==0||size>row.length-6)for(int zeros:new int[]{1,60,5000})
                    goesOn(utf(START),join(cut,new byte[zeros]),counted,"cut at "+size+" and "+zeros+" zero bytes");
                // An earlier version wrote a line break and more rows behind it.
                if(size>0)closed(join(utf(START),cut,utf("\n")),counted,size);
            }
        }
        goesOn(utf(START),new byte[]{(byte)0xc5,3,9,(byte)0xff,'x'},false,"foreign bytes at the end");
        goesOn(utf(START),utf(line(entry(LAST,3,"Tam"))),true,"nothing damaged");
    }
    /** The same with the damage already closed in between the rows. */
    private static void closed(byte[] all,boolean counted,int size)throws Exception{
        Path file=file(join(all,utf(line(entry(NEXT,1,"Şiir")))));
        var history=new TimeHistory(file.getParent());
        check(!history.warning()&&week(history).today().net()==(counted?125:100)*MIN,"closed half row "+size);
        history.save(entry(id(6),2,"Son"));var again=new TimeHistory(file.getParent());
        check(!again.warning()&&!again.lost()&&earlier(file)==(counted?6:5),"healed half row "+size);
        byte[] damage=Arrays.copyOfRange(all,utf(START).length,all.length-1);
        Path apart=file.resolveSibling("focus-history.tsv.fragment");
        check(holds(Files.readAllBytes(file),damage)||holds(Files.readAllBytes(apart),damage),"kept half row "+size);
    }
    private static void letters()throws Exception{
        // A broken letter between other rows costs that letter and nothing else.
        byte[] all=utf(START+line(entry(LAST,3,"Müzik"))+line(entry(NEXT,1,"Şiir")));
        int at=new String(all,StandardCharsets.ISO_8859_1).indexOf("MÃ")+1;
        byte[] broken=all.clone();broken[at]=(byte)0xff;
        Path file=file(broken);var history=new TimeHistory(file.getParent());
        check(!history.warning()&&!history.lost()&&week(history).today().net()==125*MIN,"all rows with a broken letter");
        check(history.stored(LAST).topic().startsWith("M")&&history.stored(LAST).topic().endsWith("zik"),"topic "+history.stored(LAST));
        check(history.stored(NEXT).topic().equals("Şiir"),"next topic");
        history.save(entry(id(6),2,"Son"));check(earlier(file)==6,"readable for the earlier version");
        check(holds(Files.readAllBytes(file.resolveSibling("focus-history.tsv.fragment")),new byte[]{'M',(byte)0xff}),"original letter kept");
        // The earlier version saw no row at all and wrote the last one again.
        for(String order:List.of("cut first","cut last")){
            byte[] row=utf(line(entry(LAST,3,"Çalış"))),cut=join(Arrays.copyOf(row,row.length-2),utf("\n"));
            file=file(order.equals("cut first")?join(utf(START),cut,row):join(utf(START),row,cut));history=new TimeHistory(file.getParent());
            check(!history.warning()&&week(history).today().net()==100*MIN&&history.stored(LAST).topic().equals("Çalış"),"written twice, "+order);
            check(history.endingAfter(0).size()==4,"one interval, "+order);
            history.save(entry(NEXT,1,"Şiir"));check(earlier(file)==5,"once in the file, "+order);
        }
        // Different intervals under one number stay a contradiction.
        file=file(utf(START+line(entry(LAST,3,"Çalış"))+line(entry(LAST,4,"Çalış"))));
        check(new TimeHistory(file.getParent()).unreadable(),"contradiction");
        // A line that no version of Orbit writes is neither moved nor passed over in silence.
        byte[] foreign=utf(START+"bad row\n"+LAST+"\t17");file=file(foreign);history=new TimeHistory(file.getParent());
        check(history.unreadable()&&history.lost(),"foreign line");
        history.save(entry(NEXT,1,"Şiir"));
        check(Files.readString(file).equals(START+"bad row\n"+line(entry(NEXT,1,"Şiir")))&&new TimeHistory(file.getParent()).unreadable(),"foreign line stays");
        // Windows line ends from an editor.
        file=file(utf(START.replace("\n","\r\n")));check(!new TimeHistory(file.getParent()).warning(),"line ends of an editor");
    }
    private static void obstacles()throws Exception{
        // The place for half rows is taken. Study time is written all the same.
        Path file=file(utf(START+LAST+"\t17"));Path apart=Files.createDirectory(file.resolveSibling("focus-history.tsv.fragment"));
        var history=new TimeHistory(file.getParent());history.save(entry(NEXT,1,"Şiir"));
        var again=new TimeHistory(file.getParent());
        check(!history.pending()&&!again.warning()&&week(again).today().net()==100*MIN,"without a second file");
        check(Files.readString(file).contains(LAST+"\t17\n"),"half row stays where it is");
        // As soon as the place is free it moves.
        Files.delete(apart);again.save(entry(id(6),2,"Son"));
        check(earlier(file)==5&&Files.readString(apart).equals(LAST+"\t17\n"),"moved later");
        // A second half row joins the first.
        Files.write(file,utf(B),StandardOpenOption.APPEND);
        again=new TimeHistory(file.getParent());again.save(entry(LAST,3,"Yeniden"));
        check(Files.readString(apart).equals(LAST+"\t17\n"+B+"\n")&&earlier(file)==6,"both are kept");
        // The history could not be written for a while. The row comes once.
        file=file(utf(START+LAST+"\t17"));history=new TimeHistory(file.getParent());byte[] bytes=Files.readAllBytes(file);
        Files.delete(file);Files.createDirectory(file);history.save(entry(NEXT,1,"Şiir"));
        check(history.pending()&&history.warning(),"waits");Files.delete(file);Files.write(file,bytes);
        check(history.flush()&&history.flush()&&earlier(file)==4&&!history.warning(),"written once");
        // A line that nobody can read must not hold back what was studied since.
        file=file(utf(START+"bad row\n"));history=new TimeHistory(file.getParent());bytes=Files.readAllBytes(file);
        Files.delete(file);Files.createDirectory(file);history.save(entry(NEXT,1,"Şiir"));
        check(history.pending(),"waits beside a foreign line");Files.delete(file);Files.write(file,bytes);
        history.save(entry(LAST,3,"Çalış"));
        check(!history.pending()&&Files.readString(file).equals(START+"bad row\n"+line(entry(NEXT,1,"Şiir"))+line(entry(LAST,3,"Çalış"))),"written beside a foreign line");
    }
    private static void words(){
        for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);
            try{
                Path file=file(utf(START+LAST+"\t17"));
                var history=new TimeHistory(file.getParent());
                check(says(new StudyDay(history,List.of(),Z,()->NOW,()->{}),Ui.t("Bazı kayıtlar okunamadı.")),"the day list tells it "+mode);
                history.save(entry(NEXT,1,"Şiir"));
                check(!says(new StudyDay(new TimeHistory(file.getParent()),List.of(),Z,()->NOW,()->{}),Ui.t("Bazı kayıtlar okunamadı.")),"not for ever "+mode);
            }catch(IOException ex){throw new UncheckedIOException(ex);}
        }
        Ui.activate(Ui.Mode.TR);
    }
    private static boolean says(java.awt.Container view,String text){
        for(var c:view.getComponents())
            if(c instanceof javax.swing.JLabel l&&text.equals(l.getText())||c instanceof java.awt.Container sub&&says(sub,text))return true;
        return false;
    }
    public static void main(String[] args)throws Exception{
        root=Files.createTempDirectory("orbit-history-");
        try{
            cuts();letters();obstacles();SwingUtilities.invokeAndWait(HistoryRecoveryTest::words);
            System.out.println("History recovery · "+checks+" checks passed, cuts at every byte, zero bytes, letters, repeats, obstacles and TR/EN");
        }finally{
            try(Stream<Path> all=Files.walk(root)){for(Path p:all.sorted(Comparator.reverseOrder()).toList())Files.delete(p);}
        }
    }
}
