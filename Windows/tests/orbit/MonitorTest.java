package orbit;

import java.awt.Point;
import java.util.Arrays;
import javax.swing.SwingUtilities;

/** W04 and W31–W34. Counter failures are local, history retains true zeros and gaps. */
public final class MonitorTest {
    private static final long GIB=1L<<30;
    private static void check(boolean ok){if(!ok)throw new AssertionError();}
    private static final class Counters implements ToolVisual.Metrics{
        double load=.625;
        boolean supported=true,drive=true;
        ToolVisual.Capacity ram=new ToolVisual.Capacity(16*GIB,6*GIB);
        public double cpu(){if(!supported)throw new UnsupportedOperationException();return load;}
        public ToolVisual.Capacity memory(){return ram;}
        public ToolVisual.Capacity disk(){if(!drive)throw new SecurityException();return new ToolVisual.Capacity(512*GIB,128*GIB);}
    }
    private static void ink(){
        var item=new Board.Item("cpu",new Point(74,628));
        var id=item.id;var frame=item.frame();
        var card=Cards.create(item.kind,item.content,()->{},false);
        try{
            var source=new Counters();
            check(ToolVisual.sample(item.kind,source)[1]==-1);
            Ink.apply(card,true);
            check(item.frame().equals(frame)&&item.id.equals(id));
            double[] first=ToolVisual.sample(Ink.active(card)?"ink":item.kind,source);
            check(first[0]==.625&&first[1]==.625&&first[2]==-1);
            check(ToolVisual.capacityText(first[3],first[4]).equals("10,0 / 16,0 GiB"));
        }finally{Cards.dispose(item.kind,card);}
    }
    public static void main(String[] args)throws Exception{
        SwingUtilities.invokeAndWait(MonitorTest::ink);
        check(ToolVisual.driveTitle("c:\\").equals("Disk C:"));
        check(ToolVisual.driveTitle("D:/").equals("Disk D:"));
        for(String path:new String[]{"","/","C:\\private\\folder","\\\\server\\share","x:folder","C:\\folder\\file.txt"})
            check(ToolVisual.driveTitle(path).equals("Disk"));
        check(ToolVisual.driveStatus(-1,-1,false).equals("Ölçüm bekleniyor"));
        check(ToolVisual.driveStatus(-1,-1,true).equals("Disk okunamadı"));
        check(ToolVisual.driveStatus(1,0,true).equals("0,0 GiB boş"));
        check(ToolVisual.driveStatus(.72,143.2,true).equals("143,2 GiB boş"));
        check(ToolVisual.diskShare(25,100,true)==.75&&ToolVisual.diskShare(25,100,false)==.25);
        check(ToolVisual.diskShare(0,100,false)==0&&ToolVisual.diskShare(100,100,true)==0);
        for(double[] sample:new double[][]{{0,0},{1,0},{1,-1},{-1,10},{11,10},{Double.NaN,1},{1,Double.POSITIVE_INFINITY}}){
            for(boolean overview:new boolean[]{false,true})check(ToolVisual.diskShare(sample[0],sample[1],overview)==-1);
        }
        check(ToolVisual.diskHeading("Disk D:",true).equals("Disk kullanımı · D:"));
        check(ToolVisual.diskHeading("Disk C:",false).equals("Boş alan · Disk C:"));
        var source=new Counters();source.supported=false;
        var parts=ToolVisual.sample("system",source);
        check(parts[0]==-1&&parts[1]==.625&&parts[2]==.75&&parts[5]==128&&parts[6]==512);
        source.supported=true;source.drive=false;
        parts=ToolVisual.sample("system",source);check(parts[0]==.625&&parts[1]==.625&&parts[2]==-1);
        check(ToolVisual.denied(parts,2)&&!ToolVisual.denied(parts,1)&&!ToolVisual.denied(parts,0));
        check(ToolVisual.unavailable(parts,2,true).equals("Erişim izni yok"));
        check(ToolVisual.unavailable(parts,0,true).equals("Ölçüm alınamadı"));
        for(var ram:new ToolVisual.Capacity[]{new ToolVisual.Capacity(0,0),new ToolVisual.Capacity(1,2),new ToolVisual.Capacity(1,-1)}){
            source.ram=ram;parts=ToolVisual.sample("ram",source);check(parts[1]==-1&&parts[3]==-1&&parts[4]==-1);
        }
        for(double load:new double[]{Double.NaN,Double.POSITIVE_INFINITY,1.01,-.01}){
            source.load=load;check(ToolVisual.sample("cpu",source)[0]==-1);
        }
        double[] series=new double[40];Arrays.fill(series,-1);
        source.load=0;ToolVisual.append(series,ToolVisual.sample("cpu",source)[0]);check(series[38]==-1&&series[39]==0);
        for(int i=1;i<=40;i++)ToolVisual.append(series,i/40.);
        for(int i=0;i<40;i++)check(series[i]==(i+1)/40.);
        ToolVisual.append(series,-1);check(series[38]==1&&series[39]==-1);
        System.out.println("Monitor · W04, W31–W34 synthetic metrics passed");
    }
}
