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
    private final RowList rows=new RowList(35,5);
    private final JLabel month=text("",13,faint),total=result("",30,CardStyle.GOLD),status=text("",12,faint);
    final JTextField amount=input("","Tutar (₺)"),note=input("","Açıklama");
    final JButton undo=button("Geri al",this::undo),save=button("Ekle",this::add);
    private YearMonth selected;
    private String lastId;
    /** The purchase that was taken away last, its token and its place, until something else changes. */
    private String gone,goneId;
    private int place;
    private boolean confirmMonth,unsaved,readable;
    private Locale editing=Ui.format();
    Spending(Card card,Supplier<YearMonth> clock){
        this.card=card;this.clock=clock;selected=clock.get();
        // The sum leads. A purchase is one line, like the rows below it.
        var head=panel(new BorderLayout());
        head.add(month,BorderLayout.NORTH);head.add(total);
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
    private void roll(){
        if(clock.get().equals(selected))return;
        selected=clock.get();lastId=gone=null;
        confirmMonth=!amount.getText().isBlank()||!note.getText().isBlank();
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
        if(n>=500){setStatus(Ui.t("Bu ay 500 kayıt var"),coral);return;}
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
        lastId=UUID.randomUUID().toString();gone=null;
        card.data.setProperty(token(n),lastId);
        amount.setText("");note.setText("");editing=Ui.format();
        size(n+1);amount.requestFocusInWindow();
    }
    /** Takes back the last change: a removed purchase returns to its place, a new one goes. */
    private void undo(){
        roll();
        if(gone!=null){restore();return;}
        if(lastId==null)return;
        for(int i=0;i<count();i++)if(lastId.equals(card.get(token(i),""))){remove(i);return;}
    }
    private void restore(){
        int n=count(),at=Math.min(place,n);
        if(card.preview||card.closed()||n>=500)return;
        for(int j=n;j>at;j--)move(j-1,j);
        card.data.setProperty(key(at),gone);
        if(goneId==null)card.data.remove(token(at));else card.data.setProperty(token(at),goneId);
        gone=null;size(n+1);
        if(rows.row(at) instanceof JPanel line)line.getComponent(1).requestFocusInWindow();
    }
    /** A row without a token stays one, wherever it goes. */
    private void move(int from,int to){
        card.data.setProperty(key(to),card.get(key(from),""));
        if(card.data.containsKey(token(from)))card.data.setProperty(token(to),card.get(token(from),""));
        else card.data.remove(token(to));
    }
    private void remove(int i){
        if(card.preview||card.closed())return;
        int n=count();
        if(i<0||i>=n)return;
        lastId=null;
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
                gone=item;goneId=card.data.getProperty(token(i));place=i;remove(i);undo.requestFocusInWindow();
            });
            rows.append(row(row(label,price),remove),i);
        }
        if(count()==0)rows.empty("Finans","Bu ay henüz harcama yok","Tutarı yaz ve ekle.");
        undo.setVisible(lastId!=null||gone!=null);
        String all=readable?currency(sum):"—";
        int size=30;while(size>18&&total.getFontMetrics(font(size)).stringWidth(all)>280)size--;
        total.setFont(font(size));total.setText(all);month.setText(selected.format(Ui.pattern("LLLL uuuu")));
        say();rows.show(scroll);card.revalidate();card.repaint();
    }
    private void say(){
        if(!readable)setStatus(Ui.t("Bazı kayıtlar okunamadı"),coral);
        else if(unsaved)setStatus(Ui.t("Kaydedilemedi"),coral);
        else if(confirmMonth)setStatus(Ui.t("Ay değişti"),CardStyle.GOLD);
        else if(gone!=null)setStatus(Ui.t("Listeden kaldırıldı."),faint);
        else setStatus(count()==0?" ":count()+Ui.t(" kayıt"),faint);
    }
}
