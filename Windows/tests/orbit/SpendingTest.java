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
            if(part instanceof javax.swing.JButton b&&Ui.t("Listeden kaldır").equals(b.getAccessibleContext().getAccessibleName()))signs.add(b);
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
            // The digits of the sum roll, so each of them is painted on its own.
            String sum=look.words().stream().filter(w->w.font().getSize()==large).map(w->w.text().strip()).collect(java.util.stream.Collectors.joining());
            check(sum.matches("[0-9.,]+₺")&&large>=24,"one large number "+large+" "+sum);full.dispose();
        }
        Ui.activate(Ui.Mode.TR);
    }
    private static javax.swing.JButton button(java.awt.Container box,String name){
        for(var part:box.getComponents()){
            if(part instanceof javax.swing.JButton b&&name.equals(b.getAccessibleContext().getAccessibleName()))return b;
            if(part instanceof java.awt.Container inner){var found=button(inner,name);if(found!=null)return found;}
        }
        return null;
    }
    private static void fill(Properties data,YearMonth month,String... rows){
        for(int i=0;i<rows.length;i++)data.setProperty("m."+month+"."+i,rows[i]);data.setProperty("m."+month+".size",""+rows.length);
    }
    /** Earlier months by hand: looking changes nothing, and what is written belongs to the month that is shown. */
    private static void months(){
        var data=new Properties();var january=YearMonth.of(2027,1);var december=january.minusMonths(1);var november=january.minusMonths(2);
        fill(data,january,"120 Ulaşım","85 Kahve");fill(data,december,"0.1 a","0.2 b","129.95 c");fill(data,november,"15 x","? eski");
        YearMonth[] date={january};int[] writes={0};var card=new Tools.Card("budget",data,()->writes[0]++,false);
        var form=new Spending(card,()->date[0]);var surface=new Cards.Surface(card,0);surface.setSize(Cards.size("budget"));
        var before=button(card,"Önceki ay");var after=button(card,"Sonraki ay");var back=button(card,"Bu aya dön");var old=(Properties)data.clone();
        check(says(card,"Ocak 2027")&&says(card,"205 ₺")&&!after.isEnabled()&&!back.isVisible(),"the month of the calendar");
        after.doClick(0);check(says(card,"Ocak 2027"),"no month to come");
        before.doClick(0);check(says(card,"Aralık 2026")&&says(card,"130,25 ₺")&&after.isEnabled()&&back.isVisible(),"one month back");
        check("Aralık 2026".equals(form.save.getAccessibleContext().getAccessibleDescription())&&"Aralık 2026".equals(before.getAccessibleContext().getAccessibleDescription()),"the month in words");
        before.doClick(0);check(says(card,"Kasım 2026")&&says(card,"—")&&says(card,"Bazı kayıtlar okunamadı"),"a row that cannot be read");
        before.doClick(0);check(says(card,"Ekim 2026")&&says(card,"0 ₺")&&says(card,"Harcama kaydı yok"),"a month without a purchase");
        back.doClick(0);check(says(card,"Ocak 2027")&&!back.isVisible()&&!after.isEnabled(),"one press to this month");
        check(data.equals(old)&&writes[0]==0,"looking writes nothing "+data);
        // A purchase goes to the month that is shown and to no other one.
        before.doClick(0);form.amount.setText("40");form.note.setText("Defter");form.add();
        check("40 Defter".equals(data.getProperty("m.2026-12.3"))&&"4".equals(data.getProperty("m.2026-12.size"))&&"2".equals(data.getProperty("m.2027-01.size"))&&says(card,"170,25 ₺"),"added to December "+data);
        form.undo.doClick(0);check(data.equals(old),"and taken back "+data);
        // A wrong removal can be taken back after a look at another month, and after changes there.
        remove(card,1);check("2".equals(data.getProperty("m.2026-12.size"))&&says(card,"130,05 ₺"),"one less");
        before.doClick(0);check(!form.undo.isVisible(),"the change of December is not one of November");
        form.undo.doClick(0);form.amount.setText("3");form.add();check(form.undo.isVisible(),"November has its own");form.undo.doClick(0);
        after.doClick(0);check(form.undo.isVisible()&&says(card,"Listeden kaldırıldı."),"the way back waits");form.undo.doClick(0);
        check(data.equals(old)&&says(card,"130,25 ₺"),"every month is whole again "+data);
        // What is typed stays while the months change.
        form.amount.setText("12,40");before.doClick(0);after.doClick(0);after.doClick(0);check(form.amount.getText().equals("12,40"),"a draft");form.amount.setText("");
        // A month begins: a chosen one stays, the draft with it. Without a choice the card goes along.
        before.doClick(0);form.amount.setText("9");date[0]=january.plusMonths(1);form.add();
        check(says(card,"Aralık 2026")&&"9 ".equals(data.getProperty("m.2026-12.3"))&&!data.containsKey("m.2027-02.size"),"the chosen month stays "+data);
        after.doClick(0);check(says(card,"Ocak 2027")&&after.isEnabled()&&back.isVisible(),"January is an earlier month now");
        back.doClick(0);check(says(card,"Şubat 2027")&&!after.isEnabled(),"the new month");
        // The press is about the month in sight, not about one that has begun a moment ago.
        date[0]=date[0].plusMonths(1);before.doClick(0);check(says(card,"Ocak 2027"),"the month before February");
        // This month is the one that runs now, even if it began after the card was drawn. What is written next belongs to it.
        date[0]=date[0].plusMonths(1);back.doClick(0);check(says(card,"Nisan 2027")&&!back.isVisible()&&!after.isEnabled(),"this month began a moment ago");
        // A clock that is set back leaves no month to come.
        date[0]=december;form.undo.doClick(0);check(says(card,"Aralık 2026")&&!after.isEnabled()&&!back.isVisible(),"a clock that was set back");
        card.dispose();
        // Nothing moves, whatever month is shown, and every word has its room.
        for(var mode:java.util.List.of(Ui.Mode.TR,Ui.Mode.EN)){
            Ui.activate(mode);data=new Properties();fill(data,january,"120 a");fill(data,january.minusMonths(4),"100000000 Diferansiyel Denklemlere Giriş","100000000 b","7.5 c","1 d","2 e","3 f");
            fill(data,january.minusMonths(5),java.util.stream.IntStream.range(0,500).mapToObj(i->"100000000 z").toArray(String[]::new));
            card=new Tools.Card("budget",data,()->{},false);form=new Spending(card,()->january);surface=new Cards.Surface(card,0);java.util.List<java.awt.Rectangle> places=null;
            for(int step=0;step<8;step++){
                var look=CardWordsTest.look("budget","used",surface);check(look.faults().isEmpty(),"words "+mode+" "+step+" "+look.faults());
                var now=new java.util.ArrayList<java.awt.Rectangle>();
                for(var part:new javax.swing.JComponent[]{button(card,Ui.t("Önceki ay")),button(card,Ui.t("Sonraki ay")),form.amount,form.note,form.save,(javax.swing.JComponent)form.undo.getParent(),rows(card)})
                    now.add(javax.swing.SwingUtilities.convertRectangle(part.getParent(),part.getBounds(),surface));
                if(places==null)places=now;check(places.equals(now),"moved at "+step+" "+places+" "+now);
                if(step==6){form.amount.setText("1");form.add();check(says(card,Ui.t("Bir aya en çok 500 kayıt eklenir"))&&form.amount.getText().equals("1"),"a full month");form.amount.setText("");}
                if(step==4)remove(card,0);else if(step==7)check(!says(card,"120 ₺"),"still in an earlier month");else button(card,Ui.t("Önceki ay")).doClick(0);
            }
            card.dispose();
        }
        Ui.activate(Ui.Mode.TR);
        // The picture of the catalog does not turn.
        var sample=new Tools.Card("budget",new Properties(),()->{throw new AssertionError("written");},true);new Spending(sample,()->january);
        button(sample,"Önceki ay").doClick(0);check(says(sample,"Ocak 2027"),"an example");
    }
    private static RowList rows(java.awt.Container box){
        for(var part:box.getComponents()){if(part instanceof RowList list)return list;if(part instanceof java.awt.Container inner){var found=rows(inner);if(found!=null)return found;}}
        return null;
    }
    private static boolean says(java.awt.Container box,String words){
        for(var part:box.getComponents())if(part instanceof javax.swing.JLabel l&&words.equals(l.getText())||part instanceof java.awt.Container inner&&says(inner,words))return true;
        return false;
    }
    public static void main(String[] args)throws Exception{
        SwingUtilities.invokeAndWait(()->{verify();months();});
        System.out.println("Monthly spending · one form, duplicate Enter, independent equal amounts, undo, rollover and earlier months passed");
    }
}
