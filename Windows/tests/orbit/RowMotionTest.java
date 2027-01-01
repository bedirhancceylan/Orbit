package orbit;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.io.File;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.ToolsTest.check;

/** Rows come as a wave, close the gap of one that goes, make room for one that comes back, and stand still for whoever wants that. */
public final class RowMotionTest {
    /** A desk without a screen. Everything on it believes that it can be seen. */
    private static final class Desk extends JPanel{
        Desk(JComponent card){super(null);setBackground(CardLook.GROUND);add(card);card.setSize(card.getPreferredSize());setSize(card.getSize());addNotify();validate();}
        @Override public boolean isShowing(){return true;}
    }
    private static BufferedImage picture(Desk desk){
        var image=new BufferedImage(desk.getWidth(),desk.getHeight(),BufferedImage.TYPE_INT_RGB);var g=image.createGraphics();desk.print(g);g.dispose();return image;
    }
    /** The first line of a plate from a height on, seen near the left edge of the rows. */
    private static List<Integer> plates(BufferedImage image,int top,int bottom){
        var found=new ArrayList<Integer>();boolean on=false;
        for(int y=top;y<bottom;y++){boolean plate=(image.getRGB(30,y)&0xff)>=(CardLook.RAISED.getBlue()+8)/2;if(plate&&!on)found.add(y);on=plate;}
        return found;
    }
    private static Desk desk;
    private static Tools.Card card;
    private static RowList rows;
    private static int top;
    private static void open(String kind,Properties data,boolean preview){
        card=(Tools.Card)Tools.create(kind,data,()->{},preview);desk=new Desk(card);rows=ToolsTest.find(card,RowList.class,null);
        top=SwingUtilities.convertPoint(rows,0,0,desk).y-3;
    }
    private static List<Integer> plates(){return plates(picture(desk),top,top+170);}
    private static JButton button(Component part,String name,int[] skip){
        if(part instanceof JButton b&&name.equals(b.getAccessibleContext().getAccessibleName())&&skip[0]--==0)return b;
        if(part instanceof Container box)for(var child:box.getComponents()){var found=button(child,name,skip);if(found!=null)return found;}
        return null;
    }
    private static void press(String name,int which){button(card,name,new int[]{which}).doClick(0);}
    private static Properties files(){
        var data=new Properties();data.setProperty("item.size","3");for(int i=0;i<3;i++)data.setProperty("item."+i,new File("/orbit-"+i+".pdf").getAbsolutePath());return data;
    }
    private static void on(Runnable step)throws Exception{SwingUtilities.invokeAndWait(step);}
    private static List<Integer> full;
    private static long clock=System.nanoTime();
    /** However busy the machine is, a motion ends by itself. */
    private static void rest(java.util.function.BooleanSupplier moving)throws Exception{
        boolean[] on={true};
        for(int i=0;i<400&&on[0];i++){Thread.sleep(25);on(()->{picture(desk);on[0]=moving.getAsBoolean();});}
        check(!on[0],"a motion without an end");
    }
    /** A key that somebody pressed, with what it does. */
    private static final class Typed extends java.awt.event.KeyEvent implements ActiveEvent{
        private final transient Runnable work;
        Typed(Component source,Runnable work){super(source,KEY_TYPED,0,0,VK_UNDEFINED,'7');this.work=work;}
        @Override public void dispatch(){work.run();}
    }
    /** The result of the calculator rolls when a button is pressed and stands at once for whoever types. */
    private static void result()throws Exception{
        var number=new ToolWork.Rolling(28,CardLook.TEXT,true);
        on(()->{number.setPreferredSize(new Dimension(200,40));number.setText("= 12");desk=new Desk(number);picture(desk);number.setText("= 15");picture(desk);check(number.moving(),"rolls");});
        rest(number::moving);
        Toolkit.getDefaultToolkit().getSystemEventQueue().postEvent(new Typed(number,()->number.setText("= 7")));
        on(()->{
            check(number.getText().equals("= 7")&&!number.moving(),"what is typed stands at once");
            card=(Tools.Card)Tools.create("calculator",new Properties(),()->{},false);var shown=ToolsTest.find(card,ToolWork.Rolling.class,null);
            press("1",0);press("2",0);check(shown.getText().equals("= 12"),"counts along "+shown.getText());
            // Half an expression is no mistake: the last result only steps back.
            press("+",0);check(shown.getText().equals("= 12")&&shown.getForeground().equals(CardLook.QUIET),"waits for the next number "+shown.getText());
            press("3",0);check(shown.getText().equals("= 15")&&shown.getForeground().equals(CardLook.TEXT),"goes on "+shown.getText());
            press("+",0);press("=",0);check(shown.getText().equals(Ui.t("İşlemi kontrol et"))&&shown.getForeground().equals(CardLook.CRITICAL),"a mistake when it is asked for");Tools.dispose(card);
        });
    }
    private static int mint(int x,int y,int width,int height){
        var image=picture(desk);int count=0;
        for(int i=x;i<x+width;i++)for(int j=y;j<y+height;j++){var c=new Color(image.getRGB(i,j));if(c.getGreen()>170&&c.getRed()<170)count++;}
        return count;
    }
    /** A finished task draws its check, its words step back, and the last one of all gets a check beside the count. */
    private static void finish()throws Exception{
        int[] first=new int[2];boolean[] late={false};
        on(()->{
            var data=new Properties();data.setProperty("item.size","2");data.setProperty("item.0","1Bir");data.setProperty("item.1","0İki");
            open("tasks",data,false);
        });
        rest(()->CardMotion.of((JComponent)rows.row(0).getParent()).running());
        on(()->{
            check(mint(160,0,160,top)==0,"the count is quiet while something is open");
            ((JButton)rows.row(1).getComponent(0)).doClick(0);check(card.get("item.1","").equals("1İki"),"finished at once");
            first[0]=mint(25,top+58,30,50);first[1]=mint(160,0,160,top);
            // On a machine that was busy for so long the check is there already.
            late[0]=ResultMotion.of((JComponent)((Container)rows.row(1)).getComponent(0)).fraction()>.5;
        });
        rest(()->ResultMotion.of((JComponent)((Container)rows.row(1)).getComponent(0)).running());
        on(()->{
            int drawn=mint(25,top+58,30,50),all=mint(160,0,160,top);
            check((first[0]<drawn*.8||late[0])&&drawn>20,"the check draws itself "+first[0]+" "+drawn);check((all>first[1]||late[0])&&first[1]>20,"and one for all of them "+first[1]+" "+all);
            check(((JButton)rows.row(1).getComponent(0)).getForeground().equals(CardLook.QUIET),"the words step back");
            ((JButton)rows.row(0).getComponent(0)).doClick(0);Tools.dispose(card);
        });
    }
    public static void main(String[] args)throws Exception{
        on(()->{
            Ui.activate(Ui.Mode.TR);open("files",files(),false);
            check(plates().isEmpty(),"the rows arrive "+plates());
        });
        rest(()->CardMotion.of((JComponent)rows.row(0).getParent()).running());RowList.time=()->clock;
        on(()->{
            full=plates();check(full.size()==3&&full.get(1)-full.get(0)==44,"three rows at rest "+full);
            press("Raftan kaldır",0);var begin=plates();
            check(rows.moving()&&begin.size()>1&&begin.stream().allMatch(y->full.stream().anyMatch(f->Math.abs(f-y)<12)),"everything begins where it stood "+full+" "+begin);
        });
        clock+=90_000_000L;
        on(()->{
            var half=plates();check(half.get(half.size()-1)<full.get(2)&&half.get(half.size()-1)>full.get(1),"the last one on its way "+full+" "+half);
            // Back half way: nothing jumps, the same rows turn around.
            press("Geri al",0);int now=plates().get(plates().size()-1);check(Math.abs(now-half.get(half.size()-1))<30,"turns around where it is "+half+" "+now);
        });
        clock+=700_000_000L;rest(rows::moving);
        on(()->{
            check(plates().equals(full)&&!rows.moving(),"as before, and the clock stops "+plates());
            // What is typed into the search is only shown.
            ToolsTest.find(card,JTextField.class,null).setText("orbit-2");check(!rows.moving()&&rows.count()==1,"a search is no motion");
            ToolsTest.find(card,JTextField.class,null).setText("");check(!rows.moving()&&plates().equals(full),"and back "+plates());
            Ink.reduced=true;try{press("Raftan kaldır",0);check(!rows.moving()&&plates().equals(full.subList(0,2)),"less motion "+plates());}finally{Ink.reduced=false;}
            press("Raftan kaldır",0);check(rows.moving(),"and with motion again");Tools.dispose(card);
        });
        rest(rows::moving);RowList.time=System::nanoTime;
        on(()->{
            open("files",new Properties(),true);check(plates().size()==4&&!rows.moving(),"an example stands still "+plates());Tools.dispose(card);
        });
        finish();result();
        System.out.println("Rows · one arrival, a gap that closes, a way back half way, search, less motion, examples, a finished task and a rolling result passed");
    }
}
