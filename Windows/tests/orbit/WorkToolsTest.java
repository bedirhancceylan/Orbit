package orbit;

import java.io.ByteArrayInputStream;
import java.nio.charset.StandardCharsets;
import java.util.Properties;
import javax.swing.*;
import static orbit.ToolsTest.*;

public final class WorkToolsTest {
    private static void widgets(){
        var probe=new JLabel();
        var font=probe.getFontMetrics(probe.getFont());
        String shortName=FileShelf.fitName(font,"Öğrenci ".repeat(30)+"📖.pdf",150);
        check(shortName.endsWith("….pdf")&&font.stringWidth(shortName)<=150,"extension");
        var card=Tools.create("codec",new Properties(),()->{},false);
        JTextArea text=find(card,JTextArea.class,null);
        JButton copy=find(card,JButton.class,"Sonucu kopyala");
        text.setText("Ders notları");find(card,JButton.class,"Base64 kodla").doClick(0);
        check(copy.isEnabled(),"valid");
        text.setText("#");check(!copy.isEnabled(),"changed source");
        find(card,JButton.class,"Base64 çöz").doClick(0);check(!copy.isEnabled(),"invalid input");
        Tools.dispose(card);
        card=Tools.create("checksum",new Properties(),()->{},false);
        check(!find(card,JButton.class,"Kopyala").isEnabled(),"no stale checksum");Tools.dispose(card);
    }
    public static void main(String[] args)throws Exception{
        check(ToolWork.firstDifference("📚\n12","📚\n13").equals(new ToolWork.Difference(4,2,4)),"code points");
        check(ToolWork.firstDifference("📚","📖").equals(new ToolWork.Difference(0,1,1)),"surrogate");
        check(ToolWork.firstDifference("x","x")==null,"equal");
        check(ToolWork.wordCount("  Bir\t  iki\u00a0üç  ")==3,"words");
        check(ToolWork.epochInstant("1735732800").equals(ToolWork.epochInstant("1735732800000")),"epoch");
        try(var bytes=new ByteArrayInputStream("abc".getBytes(StandardCharsets.UTF_8))){
            check(ToolWork.digest(bytes).equals("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),"standard fixture");
        }
        SwingUtilities.invokeAndWait(WorkToolsTest::widgets);
        System.out.println("Work tools · Unicode, local files, stale outputs, epoch units and text markers passed");
    }
}
