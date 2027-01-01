package orbit;

import java.time.YearMonth;
import java.util.Properties;
import javax.swing.SwingUtilities;

public final class SpendingTest {
    private static void check(boolean result,String issue){if(!result)throw new AssertionError(issue);}
    /** The newest purchase is the first row. */
    private static void remove(Tools.Card card,int row){
        var signs=new java.util.ArrayList<javax.swing.JButton>();collect(card,signs);signs.get(row).doClick(0);
    }
    private static void collect(java.awt.Container box,java.util.List<javax.swing.JButton> signs){
        for(var part:box.getComponents()){
            if(part instanceof javax.swing.JButton b&&"Listeden kaldır".equals(b.getAccessibleContext().getAccessibleName()))signs.add(b);
            if(part instanceof java.awt.Container inner)collect(inner,signs);
        }
    }
    private static void verify(){
        Properties data=new Properties();
        String p="m.2026-12.",q="m.2027-01.";
        int[] changes={0};
        YearMonth[] date={YearMonth.of(2026,12)};
        var card=new Tools.Card("budget",data,()->changes[0]++,false);
        Spending spending=new Spending(card,()->date[0]);
        spending.amount.setText("100,50");spending.amount.postActionEvent();spending.amount.postActionEvent();
        check(changes[0]==1&&"1".equals(data.getProperty(p+"size")),"double enter");
        String id=data.getProperty(p+"0.id");
        spending.amount.setText("100,50");spending.note.postActionEvent();
        check(changes[0]==2&&!id.equals(data.getProperty(p+"1.id")),"distinct rows");
        check("100.50 ".equals(data.getProperty(p+"0"))&&"100.50 ".equals(data.getProperty(p+"1")),"amounts");
        spending.undo.doClick(0);spending.undo.doClick(0);
        check(changes[0]==3&&id.equals(data.getProperty(p+"0.id"))&&!data.containsKey(p+"1.id"),"only last");
        spending.amount.setText("-1");spending.add();
        spending.amount.setText("12.34");spending.add();
        check(changes[0]==3,"bad amount");
        spending.amount.setText("12,40");spending.note.setText("Not");
        date[0]=date[0].plusMonths(1);spending.add();
        check(changes[0]==3&&spending.amount.getText().equals("12,40"),"month rollover");
        spending.add();
        check(changes[0]==4&&"12.40 Not".equals(data.getProperty(q+"0")),"confirm new month");
        check(id.equals(data.getProperty(p+"0.id")),"previous month preserved");
        // A removed purchase comes back to its place and no other one is touched. The oldest rows have no token.
        data.setProperty(q+"1","12000 Kira");data.setProperty(q+"size","2");
        spending.amount.setText("85");spending.note.setText("Kahve");spending.add();
        var whole=(Properties)data.clone();
        for(int row=0;row<3;row++){
            remove(card,row);
            check("2".equals(data.getProperty(q+"size"))&&!data.containsKey(q+"2")&&spending.undo.isVisible(),"one purchase less");
            spending.undo.doClick(0);check(whole.equals(data)&&!spending.undo.isVisible(),"row "+row+" came back "+data);
        }
        remove(card,0);spending.amount.setText("5");spending.add();spending.undo.doClick(0);
        check("2".equals(data.getProperty(q+"size"))&&"12000 Kira".equals(data.getProperty(q+"1")),"a new purchase is the last change");
        remove(card,0);date[0]=date[0].plusMonths(1);spending.undo.doClick(0);
        check("1".equals(data.getProperty(q+"size"))&&!data.containsKey("m.2027-02.size"),"nothing moves to another month");
        // A purchase that could not be written says so until a later write goes through.
        for(boolean ok:new boolean[]{false,true}){
            spending.amount.setText("7");spending.add();var item=java.util.UUID.randomUUID();var snapshot=new Properties();
            for(String key:data.stringPropertyNames())snapshot.setProperty(item+".d."+key,data.getProperty(key));
            card.written(snapshot,item,ok);check(says(card,"Kaydedilemedi")!=ok,"written "+ok);
        }
        card.dispose();
        // The sum is the one large number, and a purchase is written on one line.
        for(var mode:java.util.List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);var full=new Tools.Card("budget",CardWordsTest.used("budget"),()->{},false);var form=new Spending(full,()->YearMonth.now(Tools.time));
            var look=CardWordsTest.look("budget","used",new Cards.Surface(full,0));check(look.faults().isEmpty(),"words "+look.faults());
            check(form.amount.getY()==form.note.getY()&&form.note.getY()==form.save.getY()&&form.note.getX()>form.amount.getX(),"one line");
            int large=look.words().stream().mapToInt(w->w.font().getSize()).max().orElse(0);
            check(look.words().stream().filter(w->w.font().getSize()==large).allMatch(w->w.text().contains("₺"))&&large>=24,"one large number "+large);full.dispose();
        }
        Ui.activate(Ui.Mode.TR);
    }
    private static boolean says(java.awt.Container box,String words){
        for(var part:box.getComponents())if(part instanceof javax.swing.JLabel l&&words.equals(l.getText())||part instanceof java.awt.Container inner&&says(inner,words))return true;
        return false;
    }
    public static void main(String[] args)throws Exception{
        SwingUtilities.invokeAndWait(SpendingTest::verify);
        System.out.println("Monthly spending · one form, duplicate Enter, independent equal amounts, undo and rollover passed");
    }
}
