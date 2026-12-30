package orbit;

import java.time.YearMonth;
import java.util.Properties;
import javax.swing.SwingUtilities;

public final class SpendingTest {
    private static void check(boolean result,String issue){if(!result)throw new AssertionError(issue);}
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
        card.dispose();
    }
    public static void main(String[] args)throws Exception{
        SwingUtilities.invokeAndWait(SpendingTest::verify);
        System.out.println("Monthly spending · one form, duplicate Enter, independent equal amounts, undo and rollover passed");
    }
}
