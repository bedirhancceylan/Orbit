package orbit;

import java.awt.*;
import java.math.BigDecimal;
import java.util.*;
import javax.swing.*;

public final class ExpressionTest {
    private static final Locale TR=Locale.forLanguageTag("tr-TR"),EN=Locale.US;
    private static void expect(String input,Locale locale,String value){
        var number=Expressions.evaluate(input,locale);
        if(number.compareTo(new BigDecimal(value))!=0)throw new AssertionError(input+" → "+number);
        String shown=Expressions.display(number,locale);
        if(Expressions.number(shown,locale).compareTo(number)!=0)throw new AssertionError("round trip "+shown);
    }
    private static void invalid(String input,Locale locale){
        try{Expressions.evaluate(input,locale);throw new AssertionError(input);}
        catch(IllegalArgumentException expected){}
    }
    private static <T extends JComponent>T find(Container root,Class<T> type){
        for(Component item:root.getComponents()){
            if(type.isInstance(item))return type.cast(item);
            if(item instanceof Container child){
                T value=find(child,type);if(value!=null)return value;
            }
        }
        return null;
    }
    private static void edit(){
        var card=Tools.create("calculator",new Properties(),()->{},false);
        var input=find(card,JTextField.class);
        var status=find(card,JLabel.class);
        input.setText("200 + 10%");input.postActionEvent();
        if(!input.getText().equals("220"))throw new AssertionError("Enter");
        input.setText("3 ÷ 0");input.postActionEvent();
        if(!input.getText().equals("3 ÷ 0")||!status.getText().equals("İşlemi kontrol et"))throw new AssertionError("preserve");
        input.setText("3 ÷ 2");input.postActionEvent();
        if(!input.getText().equals("1,5"))throw new AssertionError("repair");
        Tools.dispose(card);
    }
    public static void main(String[] args)throws Exception{
        String[][] cases={{"200 + 10%","220"},{"200 − 10%","180"},{"200 × 10%","20"},{"200 ÷ 10%","2000"},
            {"100 + 2 × 50%","101"},{"200 + 10% + 10%","242"},{"10%","0.1"},{"200 + (5 + 5)%","220"},
            {"200 + 10% × 2","200.2"},{"200 +(10%)","220"},{"-10 + 20%","-12"},{"10 % / 2","0.05"}};
        for(Locale region:new Locale[]{TR,EN}){
            for(var row:cases)expect(row[0],region,row[1]);
            for(var input:new String[]{"10%%","3 ÷ 0","1 2","1 000","10 TL","₺4","3 / (2 − 2)","1e999999","12.3.4","10\n20"})
                invalid(input,region);
        }
        expect("1.234,50 − 34,50",TR,"1200");expect("1,234.50 − 34.50",EN,"1200");
        expect("1.234",TR,"1234");expect("1.234",EN,"1.234");
        expect("1\u202f234,50",Locale.FRANCE,"1234.5");
        invalid("12.34",TR);invalid("12,34",EN);invalid("1,234.50",TR);invalid("1.234,50",EN);
        invalid("1234.567",TR);invalid("1234,567",EN);
        SwingUtilities.invokeAndWait(ExpressionTest::edit);
        System.out.println("Calculator · shared percentages, strict grouping, region digits, invalid expressions and repair passed");
    }
}
