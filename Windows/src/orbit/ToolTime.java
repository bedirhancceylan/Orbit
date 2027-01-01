package orbit;

import java.awt.*;
import java.time.*;
import java.time.format.*;
import java.time.temporal.*;
import javax.swing.*;
import static orbit.Tools.*;

final class ToolTime {
    static final DateTimeFormatter date=DateTimeFormatter.ofPattern("dd.MM.uuuu HH:mm",tr).withResolverStyle(ResolverStyle.STRICT);
    private static final String[] TENS={"","on","yirmi","otuz","kırk","elli"};
    private static final String[] ENGLISH_TENS={"","","twenty","thirty","forty","fifty"};
    private static final String[] digits={"","bir","iki","üç","dört","beş","altı","yedi","sekiz","dokuz"};
    static String words(int i){return i==0?"sıfır":(TENS[i/10]+" "+digits[i%10]).strip();}
    private static final String[] ENGLISH={"zero","one","two","three","four","five","six","seven","eight","nine",
        "ten","eleven","twelve","thirteen","fourteen","fifteen","sixteen","seventeen","eighteen","nineteen"};
    static String spoken(int i){
        if(!Ui.en())return words(i);
        if(i<20)return ENGLISH[i];
        return ENGLISH_TENS[i/10]+(i%10==0?"":" "+ENGLISH[i%10]);
    }
    static String hours(LocalTime now){
        int hour=Ui.amPm()?1+(now.getHour()+11)%12:now.getHour();
        return spoken(hour).toUpperCase(Ui.words());
    }
    static String minutes(LocalTime now){
        return (spoken(now.getMinute())+(Ui.amPm()?"  "+Ui.pattern("a").format(now):"")).toUpperCase(Ui.words());
    }
    private static void line(Graphics2D g,String value,int width,int y,int size,Color tint){
        while(size>12&&g.getFontMetrics(font(size)).stringWidth(value)>width-2)size--;
        label(g,value,width/2,y,size,tint);
    }
    /** Paints from the left and returns the width. Every digit has the same room, in some fonts
     * the 1 is narrow and the whole time would move with each second. */
    static double steady(Graphics2D g,String value,double x,double y,boolean paint){
        var metrics=g.getFontMetrics();double digit=0,left=x;
        for(char c='0';c<='9';c++)digit=Math.max(digit,metrics.getStringBounds(String.valueOf(c),g).getWidth());
        if(!value.isEmpty())for(String part:value.split("(?<=\\d)|(?=\\d)")){
            double own=metrics.getStringBounds(part,g).getWidth(),room=Character.isDigit(part.charAt(0))?digit:own;
            if(paint)g.drawString(part,(float)(x+(room-own)/2),(float)y);
            x+=room;
        }
        return x-left;
    }
    static int wordSize(Graphics2D g,String value,int width,int size){
        while(size>12&&g.getFontMetrics(font(size)).stringWidth(value)>width)size--;
        return size;
    }
    static void wordFace(Graphics2D g,int width,LocalDateTime now){wordFace(g,width,now,0);}
    static void wordFace(Graphics2D g,int width,LocalDateTime now,double pulse){
        String[] lines={hours(now.toLocalTime()),minutes(now.toLocalTime()),Ui.date(now)};
        int[] sizes={36,30,14},baseline={43,81,128};
        for(int i=0;i<lines.length;i++){
            g.setFont(font(wordSize(g,lines[i],width-28,sizes[i])));
            g.setColor(i==0?white:i==1?blue:faint);g.drawString(lines[i],13,baseline[i]);
            if(i==1&&pulse>0){g.setColor(new Color(206,250,255,(int)(pulse*180)));g.drawString(lines[i],13,baseline[i]);}
        }
        String numeric=Ui.clock(now);
        g.setColor(white);g.setFont(font(15));
        int left=width-12-g.getFontMetrics().stringWidth(numeric);
        if(left>22+g.getFontMetrics(font(14)).stringWidth(lines[2]))g.drawString(numeric,left,128);
    }
    static void build(Card c){
        switch(c.kind){
            case "calendar" -> calendar(c);
            case "world" -> world(c);
            case "countdown" -> countdown(c);
            case "progress" -> progress(c);
            default -> {
                var secondTick=ResultMotion.of(c);
                long[] last={Long.MIN_VALUE};
                c.speak(()->{var now=c.preview?Example.NOW:ZonedDateTime.now(Tools.time);return Tools.name(c.kind)+", "+Ui.clock(now)+", "+Ui.date(now);});
                c.add(art((g,w,h)->{
                    double pulse=c.preview?Ink.demoTime(c)/480.:secondTick.rest();
                    LocalDateTime now=c.preview?Example.NOW.toLocalDateTime():LocalDateTime.now(Tools.time);
                    if(c.kind.equals("clock")){
                        int x=70,y=h/2,r=Math.min(66,h/2-6);
                        g.setColor(new Color(4,12,31,125));g.fillOval(x-r,y-r,2*r,2*r);
                        var tick=new java.awt.geom.Line2D.Double();
                        var major=stroke(3);
                        var minor=stroke(1);
                        for(int i=0;i<60;i++){
                            boolean hour=i%5==0;
                            hand(g,tick,x,y,r-4,hour?r-14:r-7,i/60.0,hour?white:faint,hour?major:minor);
                        }
                        hand(g,tick,x,y,32,-4,(now.getHour()+now.getMinute()/60.0)/12,white,stroke(5));
                        hand(g,tick,x,y,46,-4,(now.getMinute()+now.getSecond()/60.0)/60,white,major);
                        double seconds=now.getSecond()+(Ink.reduced?0:now.getNano()/1e9);
                        hand(g,tick,x,y,54,-10,seconds/60,blue,stroke(2));
                        g.setColor(blue);g.fillOval(x-4,y-4,8,8);
                        var side=(Graphics2D)g.create(141,0,w-141,h);
                        String date=Ui.date(now);int size=13;while(size>11&&g.getFontMetrics(font(size)).stringWidth(date)>w-141)size--;
                        line(side,Ui.clock(now),w-141,h/2-12,43,white);line(side,date,w-141,h/2+24,size,faint);side.dispose();
                    }else if(c.kind.equals("flip")){
                        var format=Ui.pattern(Ui.amPm()?"hh:mm:ss":"HH:mm:ss");
                        String stamp=format.format(now),prior=pulse>0?format.format(now.minusSeconds(1)):stamp;
                        for(int i=0;i<3;i++){
                            int x=i*(w/3)+4,width=w/3-8;
                            String digits=stamp.substring(i*3,i*3+2);
                            var face=(Graphics2D)g.create();
                            face.setPaint(new GradientPaint(0,55,ink,0,56,CardStyle.TRACK));
                            face.fillRoundRect(x,6,width,100,28,28);
                            for(int d=0;d<2;d++){
                                int center=x+width/2+(d==0?-17:17);
                                var page=(Graphics2D)face.create();
                                if(pulse>0&&digits.charAt(d)!=prior.charAt(i*3+d)){
                                    page.translate(0,55*.16*pulse);page.scale(1,1-.16*pulse);
                                }
                                label(page,digits.substring(d,d+1),center,55,52,i==2?blue:white);page.dispose();
                            }
                            face.setColor(new Color(0x0a0c10));face.fillRoundRect(x,54,7,4,4,4);face.fillRoundRect(x+width-7,54,7,4,4,4);face.dispose();
                        }
                        line(g,(Ui.amPm()?Ui.pattern("a").format(now)+"  ·  ":"")+Ui.date(now),w,h-17,15,faint);
                    }else if(c.kind.equals("word")){
                        wordFace(g,w,now,pulse);
                    }else{
                        line(g,Ui.date(now),w,22,16,CardStyle.CYAN);
                        var format=Ui.pattern(Ui.amPm()?"h:mm:ss a":"HH:mm:ss");
                        String digits=format.format(now);
                        int size=57;do g.setFont(font(--size));while(size>12&&steady(g,digits,0,0,false)>w-2);
                        var fm=g.getFontMetrics();double left=(w-steady(g,digits,0,0,false))/2;
                        if(pulse>0){
                            int stop=digits.lastIndexOf(':')+3;
                            String prior=format.format(now.minusSeconds(1));
                            int start=0;
                            while(start<stop-1&&start<prior.length()&&digits.charAt(start)==prior.charAt(start))start++;
                            double x=left+steady(g,digits.substring(0,start),0,0,false);
                            g.setColor(new Color(78,166,204,(int)(pulse*90)));
                            g.fill(new java.awt.geom.RoundRectangle2D.Double(x-3,43,steady(g,digits.substring(start,stop),0,0,false)+6,68,16,16));
                        }
                        g.setColor(white);steady(g,digits,left,77+(fm.getAscent()-fm.getDescent())/2,true);
                        line(g,Zones.here(c.preview?Example.NOW.getZone():ZoneId.systemDefault(),c.preview?Example.NOW.toInstant():Instant.now(Tools.time)),w,h-16,13,faint);
                    }
                }));
                if(c.kind.equals("clock"))c.frames(true);else c.tick(1000,()->{
                    long value=Instant.now(Tools.time).getEpochSecond()/(c.kind.equals("word")?60:1);
                    if(value==last[0])return;
                    if(last[0]!=Long.MIN_VALUE&&value==last[0]+1)secondTick.start();
                    last[0]=value;c.repaint();
                });
            }
        }
    }
    private static BasicStroke stroke(int width){
        return new BasicStroke(width,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND);
    }
    private static void hand(Graphics2D g,java.awt.geom.Line2D tick,int x,int y,int r,int s,double f,Color color,Stroke stroke){
        double a=f*2*Math.PI,X=Math.sin(a),Y=-Math.cos(a);
        tick.setLine(x+X*s,y+Y*s,x+X*r,y+Y*r);
        g.setStroke(stroke);g.setColor(color);g.draw(tick);
    }
    private static void world(Card c){
        JPanel rows=grid(3,1);c.add(rows);
        String[] defaults={"Europe/Istanbul","America/New_York","Asia/Tokyo"};
        Runnable[] updates=new Runnable[3];
        ZonedDateTime[] instant={c.preview?Example.NOW:ZonedDateTime.now(Tools.time)};
        // An identifier that this computer does not know falls back to the first choice of its row.
        java.util.function.IntFunction<ZoneId> stored=row->{try{return ZoneId.of(c.get("zone"+row,defaults[row]));}catch(DateTimeException e){return null;}};
        java.util.function.IntFunction<Zones.Place> shown=row->{var zone=stored.apply(row);return zone==null?new Zones.Place(defaults[row]):new Zones.Place(zone.getId(),c.data.getProperty("city"+row));};
        for(int i=0;i<3;i++){
            int n=i;
            JLabel city=text("",15,white),timeLabel=result("",19,white),weekday=text("",12,faint);
            updates[i]=()->{
                boolean fallback=stored.apply(n)==null;
                var here=shown.apply(n);ZoneId z=ZoneId.of(here.zone());
                String name=here.name();
                ZonedDateTime now=instant[0].withZoneSameInstant(z);
                weekday.setText(now.format(Ui.pattern("EEE")));timeLabel.setText(Ui.clock(now));
                // The day stands beside the name, the name takes what the time leaves.
                int room=284-timeLabel.getPreferredSize().width-weekday.getPreferredSize().width-(c.preview?26:56),size=15;
                String caption=(fallback?"↺ ":"")+name;
                while(size>12&&city.getFontMetrics(font(size)).stringWidth(caption)>room)size--;
                if(size!=city.getFont().getSize())city.setFont(font(size));
                city.setText(CardStyle.fit(city.getFontMetrics(city.getFont()),caption,room));
                city.setToolTipText((fallback?Ui.t("Varsayılan · "):"")+Zones.here(here,now.toInstant()));city.getAccessibleContext().setAccessibleName(caption+", "+Ui.date(now)+", "+Ui.clock(now));
            };
            JButton pick=small("Ara","Şehir seç",()->{
                if(c.preview)return;
                // The zone of this row comes first, so its own identifier is the one that is found again.
                var zones=Zones.sorted(shown.apply(n),shown.apply((n+1)%3),shown.apply((n+2)%3));var now=Instant.now(Tools.time);
                var up=small("Yukarı","Yukarı taşı",()->swap(c,defaults,n,n-1,updates));up.setEnabled(n>0);
                var down=small("Aşağı","Aşağı taşı",()->swap(c,defaults,n,n+1,updates));down.setEnabled(n<2);
                CardSheet.choose(c,"Şehir ara",zones.stream().map(place->place.choice(now)).toList(),zones.indexOf(shown.apply(n)),choice->{
                    var place=zones.get(choice);
                    if(!c.closed()&&store(c,n,place.zone(),place.town()))c.changed.run();
                    instant[0]=ZonedDateTime.now(Tools.time);for(Runnable update:updates)update.run();
                },up,down);
            });
            var place=panel(new FlowLayout(FlowLayout.LEFT,0,0));weekday.setBorder(BorderFactory.createEmptyBorder(0,8,0,0));
            place.add(city);place.add(weekday);var middle=panel(new GridBagLayout());var left=new GridBagConstraints();
            left.weightx=1;left.anchor=GridBagConstraints.WEST;middle.add(place,left);
            var line=row(middle,c.preview?timeLabel:row(timeLabel,pick));
            if(n>0)line.setBorder(BorderFactory.createMatteBorder(1,0,0,0,CardStyle.EDGE));
            rows.add(line);updates[i].run();Ui.on(c,updates[i]);
        }
        c.tick(1000,()->{instant[0]=ZonedDateTime.now(Tools.time);for(Runnable f:updates)f.run();});
    }
    /** The zone stands alone, as it always did, so an earlier version keeps the clock without knowing the town. */
    private static boolean store(Card c,int row,String zone,String town){
        Object before=c.data.setProperty("zone"+row,zone),named=town==null?c.data.remove("city"+row):c.data.setProperty("city"+row,town);
        return !zone.equals(before)||!java.util.Objects.equals(town,named);
    }
    private static void swap(Card c,String[] defaults,int from,int to,Runnable[] updates){
        String first=c.get("zone"+from,defaults[from]),second=c.get("zone"+to,defaults[to]);
        String town=c.data.getProperty("city"+from);
        boolean moved=store(c,from,second,c.data.getProperty("city"+to));
        if(store(c,to,first,town)||moved)c.changed.run();
        for(var update:updates)update.run();
    }
    private static void calendar(Card c){
        LocalDate[] picked={c.preview?Example.NOW.toLocalDate():LocalDate.now(Tools.time)};JLabel title=text("",16,white),bottom=text("",13,blue);
        bottom.setHorizontalAlignment(SwingConstants.CENTER);
        class Month extends JPanel {
            int from=-1,current=-1;
            final ResultMotion selection=ResultMotion.of(this);
            Month(){super(new GridLayout(7,7,6,5));setOpaque(false);}
            void pick(int next){
                if(current>=0&&current!=next){from=current;selection.start();}
                current=next;
            }
            @Override protected void paintChildren(Graphics original){
                super.paintChildren(original);
                if(current<0||current>=getComponentCount())return;
                var b=getComponent(current).getBounds();
                var a=from>=0&&from<getComponentCount()?getComponent(from).getBounds():b;
                double t=selection.fraction();
                double x=a.getCenterX()+(b.getCenterX()-a.getCenterX())*t;
                double y=a.getCenterY()+(b.getCenterY()-a.getCenterY())*t;
                var g=(Graphics2D)original.create();Cards.quality(g);
                g.setColor(green);g.setStroke(new BasicStroke(1.6f));
                g.draw(new java.awt.geom.RoundRectangle2D.Double(x-16,y-16,32,32,17,17));g.dispose();
            }
        }
        Month days=new Month();c.add(days);c.foot(bottom);JButton[] chosen={null},back={null};
        Runnable draw=new Runnable(){
            public void run(){
                back[0].setVisible(!picked[0].equals(c.preview?Example.NOW.toLocalDate():LocalDate.now(Tools.time)));
                days.removeAll();LocalDate first=picked[0].withDayOfMonth(1);
                title.setText(first.format(Ui.pattern("MMMM uuuu")));
                bottom.setText(Ui.date(picked[0]));
                for(String s:Ui.weekdays()) days.add(center(s,12,faint));
                int shift=Math.floorMod(first.getDayOfWeek().getValue()-Ui.first().getValue(),7);
                for(int i=0;i<42;i++){
                    LocalDate d=first.plusDays(i-shift);
                    JButton b=button(""+d.getDayOfMonth(),()->{picked[0]=d;run();chosen[0].requestFocusInWindow();});
                    b.setBorder(null);b.setPreferredSize(new Dimension(29,28));
                    b.setBackground(new Color(0,0,0,0));
                    b.setForeground(d.getMonth()==first.getMonth()?white:new Color(0x9199a7));
                    b.getAccessibleContext().setAccessibleName(Ui.date(d));
                    if(d.equals(c.preview?Example.NOW.toLocalDate():LocalDate.now(Tools.time)))CardStyle.accent(b,green);
                    if(d.equals(picked[0])){days.pick(i+7);chosen[0]=b;}
                    var slot=panel(new GridBagLayout());slot.add(b);days.add(slot);
                }
                days.revalidate();days.repaint();
            }
        };
        back[0]=today(()->{picked[0]=LocalDate.now(Tools.time);draw.run();chosen[0].requestFocusInWindow();});
        // The keys go on from the chosen day, also over the end of the month.
        for(var way:java.util.Map.of("LEFT",-1,"RIGHT",1,"UP",-7,"DOWN",7).entrySet())c.registerKeyboardAction(e->{
            if(c.preview||CardSheet.open(c))return;
            picked[0]=picked[0].plusDays(way.getValue());draw.run();chosen[0].requestFocusInWindow();
        },KeyStroke.getKeyStroke(way.getKey()),JComponent.WHEN_ANCESTOR_OF_FOCUSED_COMPONENT);
        // The arrows keep their place at the edge while the month and the way back change beside them.
        var arrows=panel(new GridLayout(1,2));
        for(int way:new int[]{-1,1}){
            var arrow=small(way<0?"Önceki":"Sonraki",way<0?"Önceki ay":"Sonraki ay",()->{picked[0]=picked[0].plusMonths(way);draw.run();});
            arrow.setForeground(white);arrow.setPreferredSize(new Dimension(28,28));arrows.add(arrow);
        }
        var navigation=panel(new BorderLayout(4,0));navigation.add(back[0]);navigation.add(arrows,BorderLayout.EAST);
        c.top(row(title,navigation));
        Ui.on(c,draw);draw.run();LocalDate[] today={LocalDate.now(Tools.time)};
        c.tick(30000,()->{LocalDate now=LocalDate.now(Tools.time);if(now.equals(today[0]))return;
            if(picked[0].equals(today[0]))picked[0]=now;today[0]=now;draw.run();});
    }
    static String countdownText(long seconds){
        if(seconds<=0)return Ui.t("Süre doldu");
        long days=seconds/86400;
        String time=String.format(Ui.format(),"%02d:%02d:%02d",seconds/3600%24,seconds/60%60,seconds%60);
        if(days==0)return time;
        return days+(Ui.en()?days==1?" day  ":" days  ":" gün  ")+time;
    }
    private static void countdown(Card c){
        JLabel title=text("",16,white),left=result("",29,blue),when=center("",14,faint);
        left.setHorizontalAlignment(SwingConstants.CENTER);
        String fallback=date.format((c.preview?Example.NOW.toLocalDate():LocalDate.now(Tools.time)).plusYears(1).withDayOfYear(1).atStartOfDay());
        var edit=button("Düzenle",()->{});
        Runnable update=()->{
            String name=c.get("label",Ui.t("Yeni yıl"));
            int labelSize=16,room=276-edit.getPreferredSize().width;while(labelSize>12&&title.getFontMetrics(font(labelSize)).stringWidth(name)>room)labelSize--;
            title.setFont(font(labelSize));title.setText(CardStyle.fit(title.getFontMetrics(title.getFont()),name,room));
            title.getAccessibleContext().setAccessibleName(name);title.setToolTipText(name.replace('<','‹'));
            try{
                LocalDateTime goal=LocalDateTime.parse(c.get("target",fallback),date);when.setText(Ui.input(false).format(goal));
                long t=goal.atZone(c.preview?Example.NOW.getZone():ZoneId.systemDefault()).toEpochSecond()-(c.preview?Example.NOW.toEpochSecond():Instant.now(Tools.time).getEpochSecond());
                String value=countdownText(t);
                int size=34;
                while(size>16&&left.getFontMetrics(font(size)).stringWidth(value)>284)size--;
                left.setForeground(CardStyle.CYAN);left.setFont(font(size));left.setText(value);
            }catch(DateTimeException ex){left.setText(Ui.t("Tarih seç"));}
        };
        c.top(row(title,edit));edit.addActionListener(press->{
            var format=Ui.input(false);
            String example=format.format(LocalDateTime.of(2027,12,31,18,0)),initial=c.get("target",fallback);
            try{initial=format.format(LocalDateTime.parse(initial,date));}catch(DateTimeException ignored){}
            var name=input(c.get("label",Ui.t("Yeni yıl")),"Etiket");var moment=input(initial,"Hedef");
            moment.setPreferredSize(new Dimension(Ui.amPm()?168:146,36));
            CardSheet.form(c,"Geri sayım",row(name,moment),Ui.t("Tarih ve saat")+": "+example,"Kaydet",name,()->{
                LocalDateTime goal;
                // Strict, so the 31st of a short month is a mistake and never the next day.
                try{goal=LocalDateTime.parse(moment.getText().strip(),format);}catch(DateTimeException e){Tools.wrong(moment,true);return Ui.t("Geçerli bir tarih gir.")+" "+example;}
                if(name.getText().length()>120)return Ui.t("Etiketi kısalt");
                c.data.setProperty("label",name.getText().strip());c.data.setProperty("target",date.format(goal));c.changed.run();update.run();return null;
            });
        });
        c.add(left);c.foot(when);Ui.on(c,update);update.run();c.tick(1000,update);
    }
    static LocalDate periodStart(ZonedDateTime now,int type){
        LocalDate d=now.toLocalDate();
        return switch(type){case 1->d.with(TemporalAdjusters.previousOrSame(Ui.first()));case 2->d.withDayOfMonth(1);case 3->d.withDayOfYear(1);default->d;};
        }
    static LocalDate nextPeriod(LocalDate first,int type){
        return switch(type){case 1->first.plusWeeks(1);case 2->first.plusMonths(1);case 3->first.plusYears(1);default->first.plusDays(1);};
        }
    static double progress(ZonedDateTime now,int type){
        LocalDate first=periodStart(now,type),next=nextPeriod(first,type);
        long a=first.atStartOfDay(now.getZone()).toEpochSecond(),b=next.atStartOfDay(now.getZone()).toEpochSecond();
        return (double)(now.toEpochSecond()-a)/(b-a);
    }
    private static void progress(Card c){
        String[] names={"Gün","Hafta","Ay","Yıl"};JPanel buttons=grid(1,4);
        var span=ResultMotion.of(c);double[] before={0};
        Runnable select=()->{
            for(int i=0;i<buttons.getComponentCount();i++){
                var b=(JButton)buttons.getComponent(i);
                CardStyle.accent(b,i==Math.floorMod(c.number("period",0),4)?green:ink);
            }
        };
        for(int i=0;i<4;i++){int n=i;buttons.add(button(names[i],()->{int old=Math.floorMod(c.number("period",0),4);if(old==n||c.preview)return;
            var now=ZonedDateTime.now(Tools.time);
            before[0]=ResultMotion.between(before[0],progress(now,old),span.fraction());
            c.put("period",""+n);select.run();span.start();c.repaint();}));}
        select.run();
        if(!c.preview)c.foot(buttons);
        c.add(art((g,w,h)->{
            var now=c.preview?Example.NOW:ZonedDateTime.now(Tools.time);
            int n=Math.floorMod(c.number("period",0),4);double ratio=progress(now,n);
            LocalDate end=nextPeriod(periodStart(now,n),n).minusDays(1);
            if(c.preview)h-=24;
            String date=Ui.pattern("d MMMM uuuu").format(end);
            g.setFont(font(13));g.setColor(faint);g.drawString(date,w-g.getFontMetrics().stringWidth(date)-6,70);
            g.setFont(font(43));g.setColor(white);g.drawString(Ui.percent(String.format(Ui.format(),"%.1f",Math.floor(ratio*1000)/10)),6,54);
            g.setFont(font(16));g.setColor(green);String name=Ui.t(names[n]);g.drawString(name,w-g.getFontMetrics().stringWidth(name)-6,49);
            g.setColor(new Color(255,255,255,30));g.fillRoundRect(6,h-24,w-12,11,11,11);
            g.setPaint(new GradientPaint(0,0,CardStyle.CYAN,w,0,green));double width=(w-12)*ResultMotion.between(before[0],ratio,span.fraction());
            g.fill(new java.awt.geom.RoundRectangle2D.Double(6,h-24,width,11,11,11));
        }));c.tick(1000,c::repaint);
    }
}
