package orbit;

import java.math.*;
import java.text.*;
import java.util.Locale;

/** Parse numbers strictly in the editing region. A standalone percentage
 * stays relative only until a product, division or sum consumes it. */
final class Expressions {
    private static final MathContext PRECISION=MathContext.DECIMAL128;
    private record Term(BigDecimal value,boolean percent) {
        Term(BigDecimal value){this(value,false);}
        Term negate(){return new Term(value.negate(),percent);}
        Term combine(Term right,boolean plus){
            var delta=right.percent?value.multiply(right.value,PRECISION):right.value;
            return new Term(plus?value.add(delta,PRECISION):value.subtract(delta,PRECISION));
        }
    }
    private final String source;
    private final char decimal,group;
    private int cursor;
    private Expressions(String raw,Locale region){
        if(raw.length()>160)throw new IllegalArgumentException();
        source=raw.replace('×','*').replace('÷','/').replace('−','-');
        var symbols=DecimalFormatSymbols.getInstance(region);
        decimal=symbols.getDecimalSeparator();
        group=symbols.getGroupingSeparator();
    }
    static BigDecimal evaluate(String expression,Locale region){
        var parser=new Expressions(expression,region);
        try{return parser.finish(parser.sum().value);}
        catch(ArithmeticException e){throw new IllegalArgumentException();}
    }
    static BigDecimal number(String value,Locale region){
        var parser=new Expressions(value,region);
        parser.spaces();
        boolean negative=parser.take('-');
        if(!negative)parser.take('+');
        var result=parser.literal();
        return parser.finish(negative?result.negate():result);
    }
    private BigDecimal finish(BigDecimal value){
        spaces();
        if(cursor!=source.length()||!Double.isFinite(value.doubleValue()))throw new IllegalArgumentException();
        return value;
    }
    static String display(BigDecimal value,Locale region){
        value=value.round(new MathContext(12)).stripTrailingZeros();
        var f=(DecimalFormat)NumberFormat.getNumberInstance(region);
        if(Math.abs(value.scale())>14)f.applyPattern("0.###########E0");
        else f.setMaximumFractionDigits(14);
        return f.format(value);
    }
    private void spaces(){
        while(cursor<source.length()&&Character.isWhitespace(source.charAt(cursor)))cursor++;
    }
    private boolean take(char c){
        if(cursor>=source.length()||source.charAt(cursor)!=c)return false;
        ++cursor;return true;
    }
    private Term sum(){
        Term left=product();
        while(true){
            spaces();
            if(take('+'))left=left.combine(product(),true);
            else if(take('-'))left=left.combine(product(),false);
            else return left;
        }
    }
    private Term product(){
        Term left=unary();
        while(true){
            spaces();
            if(take('*'))left=new Term(left.value.multiply(unary().value,PRECISION));
            else if(take('/'))left=new Term(left.value.divide(unary().value,PRECISION));
            else return left;
        }
    }
    private Term unary(){
        spaces();
        if(take('-'))return unary().negate();
        if(take('+'))return unary();
        Term value;
        if(take('(')){
            value=sum();spaces();
            if(!take(')'))throw new IllegalArgumentException();
        }else value=new Term(literal());
        spaces();
        if(!take('%'))return value;
        if(value.percent)throw new IllegalArgumentException();
        return new Term(value.value.movePointLeft(2),true);
    }
    private int digits(StringBuilder b){
        int start=cursor;
        while(cursor<source.length()){
            int digit=Character.digit(source.charAt(cursor),10);
            if(digit<0)break;
            b.append(digit);cursor++;
        }
        return cursor-start;
    }
    private BigDecimal literal(){
        StringBuilder b=new StringBuilder();
        int whole=digits(b);
        if(take(group)){
            if(whole==0||whole>3)throw new IllegalArgumentException();
            do{if(digits(b)!=3)throw new IllegalArgumentException();}while(take(group));
        }
        if(take(decimal)){
            b.append('.');
            if(digits(b)==0)throw new IllegalArgumentException();
        }else if(whole==0)throw new IllegalArgumentException();
        if(take('E')||take('e')){
            b.append('E');
            if(take('-'))b.append('-');else take('+');
            int size=digits(b);
            if(size<1||size>3)throw new IllegalArgumentException();
        }
        return new BigDecimal(b.toString());
    }
}
