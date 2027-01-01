package orbit;

import java.awt.*;
import java.math.BigDecimal;
import java.text.NumberFormat;
import java.time.YearMonth;
import java.util.*;
import java.util.function.Supplier;
import javax.swing.*;
import static orbit.Tools.*;

/** The legacy "m.yyyy-MM.n" record stays byte-for-byte intact. Only a new
 * row gets a local token, so identical purchases remain distinct on undo. */
final class Spending {
    private final Card card;
    private final Supplier<YearMonth> clock;
    private final RowList rows=new RowList(31,3);
    private final JLabel month=text("",14,white),total=new ToolWork.Rolling(30,white,false),status=text("",12,faint);
    final JTextField amount=input("","Tutar (₺)"),note=input("","Açıklama");
    final JButton undo=button("Geri al",this::undo),save=button("Ekle",this::add);
    private final JButton before=arrow("Önceki","Önceki ay",-1),after=arrow("Sonraki","Sonraki ay",1);
    private final JButton back=today("Bu ay","Bu aya dön",()->{amount.requestFocusInWindow();choose(null);});
    /** The month of the calendar and the one on the card. They differ only while an earlier one is chosen. */
    private YearMonth present,selected;
    /** The last change of a month: the token of a new purchase, or one that was taken away with its token and its place. */
    private record Change(String added,String gone,String goneId,int place){}
    /** Each month keeps its own, so looking at another one in between takes no way back. */
    private final Map<YearMonth,Change> last=new HashMap<>();
    private boolean confirmMonth,unsaved,readable;
    private Locale editing=Ui.format();
    Spending(Card card,Supplier<YearMonth> clock){
        this.card=card;this.clock=clock;selected=present=clock.get();
        // The sum leads. A purchase is one line, like the rows below it. Month, sum and line keep their
        // place, whatever month is shown, and the foot keeps the height of its button.
        var arrows=panel(new GridLayout(1,2));arrows.add(before);arrows.add(after);
        var ways=panel(new BorderLayout(4,0));ways.add(back);ways.add(arrows,BorderLayout.EAST);
        var head=panel(new BorderLayout());
        // Allow for the negative left bearing of month names such as January.
        month.setBorder(BorderFactory.createEmptyBorder(0,2,0,0));
        head.add(row(month,ways),BorderLayout.NORTH);head.add(total);
        total.setPreferredSize(new Dimension(10,total.getFontMetrics(font(30)).getHeight()));
        status.setPreferredSize(new Dimension(10,undo.getPreferredSize().height));
        var line=panel(new BorderLayout(6,0));line.setBorder(BorderFactory.createEmptyBorder(8,0,0,0));
        amount.setFont(font(15));amount.setPreferredSize(new Dimension(92,36));
        line.add(amount,BorderLayout.WEST);line.add(note);line.add(save,BorderLayout.EAST);
        Ui.accessible(note,"Açıklama (isteğe bağlı)");
        head.add(line,BorderLayout.SOUTH);card.top(head);card.add(rows);card.foot(row(status,undo));
        save.setBackground(green);save.setForeground(CardStyle.ON);
        amount.addActionListener(e->add());note.addActionListener(e->add());
        if(card.preview){
            String[] examples={"120 "+Ui.t("Ulaşım"),"85 "+Ui.t("Kahve"),"240 "+Ui.t("Kitap")};
            for(int i=0;i<examples.length;i++)card.data.setProperty(prefix()+i,examples[i]);
            card.data.setProperty(prefix()+"size","3");
        }
        listen(amount,()->{if(amount.getText().isBlank())editing=Ui.format();});
        Ui.on(card,()->{if(amount.getText().isBlank())editing=Ui.format();refresh();});
        refresh();card.tick(15000,this::roll);
    }
    private JButton arrow(String glyph,String tip,int months){
        var b=small(glyph,tip,()->choose(selected.plusMonths(months)));b.setForeground(white);b.setPreferredSize(new Dimension(28,28));return b;
    }
    private boolean earlier(){return !selected.equals(present);}
    /** Another month is only looked at. What is written there from now on belongs to it, no month to come is ever shown.
     * Null is the present one, which can have begun a moment ago. */
    private void choose(YearMonth wanted){
        if(card.preview||card.closed())return;
        roll();var shown=selected;selected=wanted==null||wanted.isAfter(present)?present:wanted;confirmMonth=false;
        // An arrow that comes to rest hands the keyboard to the other one.
        if(!earlier()&&after.isFocusOwner())before.requestFocusInWindow();
        rows.show(0);rows.turn(selected.compareTo(shown));refresh();
    }
    private String prefix(){return "m."+selected+".";}
    private int count(){return Math.max(0,Math.min(500,card.number(prefix()+"size",0)));}
    private String key(int i){return prefix()+i;}
    private String token(int i){return key(i)+".id";}
    private void setStatus(String text,Color color){status.setForeground(color);status.setText(text);}
    /** Every change says so when it could not be written, and until a later one has been. */
    private void size(int n){
        card.onWrite(ok->{unsaved=!ok;say();});
        card.put(prefix()+"size",""+n);refresh();
    }
    /** A new month comes by itself, unless an earlier one is chosen. */
    private void roll(){
        var now=clock.get();
        if(now.equals(present))return;
        boolean follow=!earlier()||selected.isAfter(now);present=now;
        if(follow){selected=now;confirmMonth=!amount.getText().isBlank()||!note.getText().isBlank();}
        refresh();
    }
    void add(){
        if(card.preview||card.closed()||amount.getText().isBlank()&&note.getText().isBlank())return;
        roll();
        if(confirmMonth){
            confirmMonth=false;
            setStatus(Ui.t("Yeni ayı kontrol et ve tekrar ekle"),CardStyle.GOLD);
            return;
        }
        int n=count();
        if(n>=500){setStatus(Ui.t("Bir aya en çok 500 kayıt eklenir"),coral);return;}
        BigDecimal value;
        try{
            value=Expressions.number(amount.getText(),editing);
            if(value.signum()<=0||value.compareTo(new BigDecimal("100000000"))>0||value.scale()>2)
                throw new IllegalArgumentException();
        }catch(IllegalArgumentException e){
            setStatus(Ui.t("Geçerli bir tutar gir"),coral);amount.requestFocusInWindow();return;
        }
        String description=note.getText().strip();
        if(description.length()>2048){setStatus(Ui.t("Açıklama çok uzun"),coral);note.requestFocusInWindow();return;}
        card.data.setProperty(key(n),value.toPlainString()+" "+description);
        String id=UUID.randomUUID().toString();last.put(selected,new Change(id,null,null,0));
        card.data.setProperty(token(n),id);
        amount.setText("");note.setText("");editing=Ui.format();
        size(n+1);amount.requestFocusInWindow();
    }
    /** Takes back the last change: a removed purchase returns to its place, a new one goes. */
    private void undo(){
        roll();
        var change=last.get(selected);if(change==null)return;
        if(change.gone!=null){restore(change);return;}
        for(int i=0;i<count();i++)if(change.added.equals(card.get(token(i),""))){amount.requestFocusInWindow();remove(i,null);return;}
    }
    private void restore(Change change){
        int n=count(),at=Math.min(change.place,n);
        if(card.preview||card.closed()||n>=500)return;
        for(int j=n;j>at;j--)move(j-1,j);
        card.data.setProperty(key(at),change.gone);
        if(change.goneId==null)card.data.remove(token(at));else card.data.setProperty(token(at),change.goneId);
        last.remove(selected);size(n+1);
        if(rows.row(at) instanceof JPanel line)line.getComponent(1).requestFocusInWindow();
    }
    /** A row without a token stays one, wherever it goes. */
    private void move(int from,int to){
        card.data.setProperty(key(to),card.get(key(from),""));
        if(card.data.containsKey(token(from)))card.data.setProperty(token(to),card.get(token(from),""));
        else card.data.remove(token(to));
    }
    private void remove(int i,Change change){
        if(card.preview||card.closed())return;
        int n=count();
        if(i<0||i>=n)return;
        if(change==null)last.remove(selected);else last.put(selected,change);
        for(int j=i;j<n-1;j++)move(j+1,j);
        card.data.remove(key(n-1));card.data.remove(token(n-1));
        size(n-1);
    }
    private static String currency(BigDecimal value){
        var format=NumberFormat.getNumberInstance(Ui.format());
        format.setMinimumFractionDigits(value.stripTrailingZeros().scale()>0?2:0);
        return format.format(value)+" ₺";
    }
    private void refresh(){
        int scroll=rows.scrolled();rows.clear();
        BigDecimal sum=BigDecimal.ZERO;readable=true;
        YearMonth displayed=selected;
        for(int index=count()-1;index>=0;index--){
            final int i=index;
            String item=card.get(key(i),"");
            String[] fields=item.split(" ",2);
            JLabel label=text("",14,white);label.setText(fields.length>1?fields[1]:"");
            JLabel price=text("",15,white);
            try{
                BigDecimal value=new BigDecimal(fields[0]);
                if(value.signum()<0||value.scale()<0||value.scale()>2||value.precision()>18)
                    throw new IllegalArgumentException();
                sum=sum.add(value);price.setText(currency(value));
            }catch(IllegalArgumentException e){label.setText(Ui.t("Kayıt okunamadı"));readable=false;}
            JButton remove=small("Kaldır","Listeden kaldır",()->{
                roll();
                if(!displayed.equals(selected)||!item.equals(card.get(key(i),""))||card.preview||card.closed())return;
                remove(i,new Change(null,item,card.data.getProperty(token(i)),i));undo.requestFocusInWindow();
            });
            rows.append(row(row(label,price),remove),i,card.get(token(i),item));
        }
        if(count()==0)rows.empty("Finans",earlier()?"Harcama kaydı yok":"Bu ay henüz harcama yok",earlier()?"Yazdığın harcama gösterilen aya eklenir.":"Tutarı yaz ve ekle.");
        undo.setVisible(last.containsKey(selected));
        String all=readable?currency(sum):"—";
        int size=30;while(size>18&&total.getFontMetrics(font(size)).stringWidth(all)>CardLook.ROOM)size--;
        total.setFont(font(size));total.setText(all);
        String heading=selected.format(Ui.pattern("LLLL uuuu"));
        int room=CardLook.ROOM-8-56-4-2-(earlier()?back.getPreferredSize().width:0);
        int headingSize=14;
        while(headingSize>12&&CardStyle.room(month.getFontMetrics(font(headingSize)),heading)>room)headingSize--;
        month.setFont(font(headingSize));month.setText(heading);
        after.setEnabled(earlier());after.setForeground(earlier()?white:CardLook.ACTIVE);back.setVisible(earlier());
        // The month is said with everything that belongs to it.
        for(var part:new JComponent[]{before,after,amount,note,save,undo})part.getAccessibleContext().setAccessibleDescription(month.getText());
        say();rows.show(scroll);card.revalidate();card.repaint();
    }
    private void say(){
        if(!readable)setStatus(Ui.t("Bazı kayıtlar okunamadı"),coral);
        else if(unsaved)setStatus(Ui.t("Kaydedilemedi"),coral);
        else if(confirmMonth)setStatus(Ui.t("Ay değişti"),CardStyle.GOLD);
        else if(last.containsKey(selected)&&last.get(selected).gone!=null)setStatus(Ui.t("Listeden kaldırıldı."),faint);
        else setStatus(count()==0?" ":count()+Ui.t(" kayıt"),faint);
    }
}
