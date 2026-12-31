package orbit;
import java.awt.*;
import java.util.*;
import javax.swing.*;
import static orbit.ToolsTest.check;

/** Local examples and cached provider readings use separate presentation. */
public final class SourceLabelTest {
    private static String visible(Container root){
        if(!root.isVisible())return "";
        String result=root instanceof JLabel l?l.getText():root instanceof AbstractButton b?b.getText():"";
        for(Component c:root.getComponents())if(c instanceof Container nested)result+=" "+visible(nested);
        return result;
    }
    private static void inspect(){
        for(Ui.Mode lang:new Ui.Mode[]{Ui.Mode.TR,Ui.Mode.EN}){
            Ui.activate(lang);
            for(String key:new String[]{"weather","rates","compare","ink.limits","limits"}){
                for(var surface:new Cards.Surface[]{Example.surface(key),Cards.sample(key)}){
                    String text=visible(surface);
                    for(String term:new String[]{"ECB","Open-Meteo","CC BY","Codex","Claude","Copilot","Cursor"})
                        check(!text.contains(term),key+" synthetic provider");
                    Cards.dispose(key,(JComponent)surface.getComponent(0));
                }
            }
            var metrics=new JLabel().getFontMetrics(Tools.font(14));
            String shown=ToolWork.linkText(metrics,"example.org/topics/introductory-material/exercise-2",205);
            check(shown.startsWith("example.org")&&shown.endsWith("exercise-2")&&metrics.stringWidth(shown)<=205,"distinct URL");
            String site=ToolWork.linkText(metrics,"login.bank.example.com.secure-session.account-check.example.net/pay",160);
            check(site.endsWith("example.net")&&site.startsWith("…")&&metrics.stringWidth(site)<=160,"whose address it is "+site);
            String receipt=ToolOnline.legacyReceipt("Alındı  31.12.2026 09:30");
            check(receipt.contains(Ui.monthFirst()?"12/31":"31.12")&&receipt.startsWith(Ui.t("Alındı ")),"old receipt");
            for(String key:new String[]{"weather","rates"}){
                var cache=new Properties();cache.setProperty("date","2026-12-29");
                cache.setProperty("city","Example");cache.setProperty("temp","14,0°");
                var live=Tools.create(key,cache,()->{throw new AssertionError("unexpected write");},false);
                String text=visible(live);
                check(text.contains(key.equals("weather")?"Open-Meteo ↗":"ECB"),key+" cached source");
                if(key.equals("weather")){
                    var button=ToolsTest.find(live,JButton.class,"Open-Meteo ↗");
                    check(button.getToolTipText().contains("CC BY 4.0"),"license");
                }
                check(!((Tools.Card)live).busy(),"no requests");Tools.dispose(live);
            }
        }
    }
    public static void main(String[] args)throws Exception{
        SwingUtilities.invokeAndWait(SourceLabelTest::inspect);
        System.out.println("Sources · synthetic previews omit provider labels, cached values retain them. No requests.");
    }
}
