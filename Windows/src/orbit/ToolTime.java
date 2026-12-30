package orbit;

import java.awt.*;
import java.time.*;
import java.time.format.*;
import java.time.temporal.*;
import javax.swing.*;
import static orbit.Tools.*;

final class ToolTime {
    static final DateTimeFormatter day=DateTimeFormatter.ofPattern("d MMMM EEEE",tr),
        time=DateTimeFormatter.ofPattern("HH:mm:ss",tr), shortTime=DateTimeFormatter.ofPattern("HH:mm",tr),
        date=DateTimeFormatter.ofPattern("dd.MM.uuuu HH:mm",tr).withResolverStyle(ResolverStyle.STRICT);
    private static final String[] digits={"","bir","iki","üç","dört","beş","altı","yedi","sekiz","dokuz"};
    static String words(int i){return i==0?"sıfır":(new String[]{"","on","yirmi","otuz","kırk","elli"}[i/10]+" "+digits[i%10]).strip();}
    private static final String[] ENGLISH={"zero","one","two","three","four","five","six","seven","eight","nine",
        "ten","eleven","twelve","thirteen","fourteen","fifteen","sixteen","seventeen","eighteen","nineteen"};
    static String spoken(int i){
        if(!Ui.en())return words(i);
        if(i<20)return ENGLISH[i];
        return new String[]{"","","twenty","thirty","forty","fifty"}[i/10]+(i%10==0?"":" "+ENGLISH[i%10]);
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
    }
    static void build(Card c){
        switch(c.kind){
            case "calendar" -> calendar(c);
            case "world" -> world(c);
            case "countdown" -> countdown(c);
            case "progress" -> progress(c);
            default -> {
                c.add(art((g,w,h)->{
                    LocalDateTime now=c.preview?Poster.NOW.toLocalDateTime():LocalDateTime.now();String stamp=Ui.pattern(Ui.amPm()?"hh:mm:ss":"HH:mm:ss").format(now);
                    if(c.kind.equals("clock")){
                        int x=70,y=h/2,r=Math.min(66,h/2-6);
                        g.setColor(new Color(4,12,31,125));g.fillOval(x-r,y-r,2*r,2*r);
                        for(int i=0;i<60;i++)hand(g,x,y,r-4,i%5==0?r-14:r-7,i/60.0,i%5==0?white:faint,i%5==0?3:1);
                        hand(g,x,y,32,-4,(now.getHour()+now.getMinute()/60.0)/12,white,5);
                        hand(g,x,y,46,-4,(now.getMinute()+now.getSecond()/60.0)/60,white,3);
                        double seconds=now.getSecond()+(Ink.reduced?0:now.getNano()/1e9);
                        hand(g,x,y,54,-10,seconds/60,blue,2);
                        g.setColor(blue);g.fillOval(x-4,y-4,8,8);
                        var side=(Graphics2D)g.create(141,0,w-141,h);
                        line(side,Ui.clock(now),w-141,h/2-12,43,white);line(side,Ui.date(now),w-141,h/2+24,13,faint);side.dispose();
                    }else if(c.kind.equals("flip")){
                        for(int i=0;i<3;i++){
                            int x=i*(w/3)+4,width=w/3-8;
                            g.setPaint(new GradientPaint(0,55,ink,0,56,CardStyle.TRACK));
                            g.fillRoundRect(x,6,width,100,28,28);
                            label(g,stamp.substring(i*3,i*3+2),x+width/2,55,52,i==2?blue:white);
                            g.setColor(new Color(0x131821));g.fillRoundRect(x,54,7,4,4,4);g.fillRoundRect(x+width-7,54,7,4,4,4);
                        }
                        line(g,(Ui.amPm()?Ui.pattern("a").format(now)+"  ·  ":"")+Ui.date(now),w,h-17,15,faint);
                    }else if(c.kind.equals("word")){
                        wordFace(g,w,now,Math.min(480,Ink.demoTime(c))/480.);
                    }else{
                        line(g,Ui.date(now),w,22,16,CardStyle.CYAN);
                        String digits=Ui.pattern(Ui.amPm()?"h:mm:ss a":"HH:mm:ss").format(now);
                        if(Ink.demoTime(c)>0){
                            var fm=g.getFontMetrics(font(wordSize(g,digits,w-2,56)));
                            int start=digits.lastIndexOf(':')+1;
                            int x=(w-fm.stringWidth(digits))/2+fm.stringWidth(digits.substring(0,start));
                            g.setColor(new Color(78,166,204,(int)(Math.min(480,Ink.demoTime(c))/5)));
                            g.fillRoundRect(x-3,43,fm.stringWidth(digits.substring(start,start+2))+6,68,16,16);
                        }
                        line(g,digits,w,77,56,white);
                        line(g,(c.preview?Poster.NOW.getZone():ZoneId.systemDefault()).getId().replace('_',' '),w,h-16,13,faint);
                    }
                }));
                if(c.kind.equals("clock"))c.frames(true);else c.tick(1000,c::repaint);
            }
        }
    }
    private static void hand(Graphics2D g,int x,int y,int r,int s,double f,Color color,int stroke){
        double a=f*2*Math.PI,X=Math.sin(a),Y=-Math.cos(a);
        g.setStroke(new BasicStroke(stroke,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));g.setColor(color);
        g.draw(new java.awt.geom.Line2D.Double(x+X*s,y+Y*s,x+X*r,y+Y*r));
    }
    private static void world(Card c){
        JPanel rows=grid(3,1);c.add(rows);
        String[] defaults={"Europe/Istanbul","America/New_York","Asia/Tokyo"};
        Runnable[] updates=new Runnable[3];
        for(int i=0;i<3;i++){
            int n=i;String key="zone"+i;
            JLabel city=text("",15,white),timeLabel=text("",19,white),weekday=text("",12,faint);
            updates[i]=()->{
                boolean fallback=false;
                ZoneId z;try{z=ZoneId.of(c.get(key,defaults[n]));}catch(DateTimeException e){z=ZoneId.of(defaults[n]);fallback=true;}
                String id=z.getId(),name=id.substring(id.lastIndexOf('/')+1).replace('_',' ');
                if(!Ui.en()&&name.equals("Istanbul"))name="İstanbul";
                String caption=(fallback?"↺ ":"")+name;
                int size=15;
                while(size>12&&city.getFontMetrics(font(size)).stringWidth(caption)>104)size--;
                if(size!=city.getFont().getSize())city.setFont(font(size));
                city.setText(caption);city.setToolTipText(fallback?Ui.t("Varsayılan · ")+id:id);
                ZonedDateTime now=c.preview?Poster.NOW.withZoneSameInstant(z):ZonedDateTime.now(z);
                weekday.setText(now.format(Ui.pattern("EEE")));
                timeLabel.setText(Ui.clock(now));
            };
            JButton pick=button("Seç",()->{
                if(c.preview)return;
                String[] zones=ZoneId.getAvailableZoneIds().stream().sorted().toArray(String[]::new);
                String next=(String)JOptionPane.showInputDialog(c,Ui.t("Şehir ve saat dilimi"),Ui.t("Dünya saati"),JOptionPane.PLAIN_MESSAGE,null,zones,c.get(key,defaults[n]));
                if(next!=null){c.put(key,next);updates[n].run();}
            });
            pick.setBorder(BorderFactory.createEmptyBorder(5,4,5,4));
            timeLabel.setPreferredSize(new Dimension(104,26));timeLabel.setHorizontalAlignment(SwingConstants.RIGHT);
            weekday.setPreferredSize(new Dimension(30,26));weekday.setHorizontalAlignment(SwingConstants.RIGHT);
            var action=panel(new GridBagLayout());action.add(pick);
            var line=row(city,row(weekday,row(timeLabel,action)));
            if(n>0)line.setBorder(BorderFactory.createMatteBorder(1,0,0,0,CardStyle.EDGE));
            rows.add(line);updates[i].run();Ui.on(c,updates[i]);
        }
        c.tick(1000,()->{for(Runnable f:updates)f.run();});
    }
    private static void calendar(Card c){
        LocalDate[] picked={c.preview?Poster.NOW.toLocalDate():LocalDate.now()};JLabel title=text("",16,white),bottom=center("",13,blue);
        JPanel days=grid(7,7);c.add(days);c.foot(bottom);
        Runnable draw=new Runnable(){
            public void run(){
                days.removeAll();LocalDate first=picked[0].withDayOfMonth(1);
                title.setText(first.format(Ui.pattern("MMMM uuuu")));
                bottom.setText(Ui.date(picked[0]));
                for(String s:Ui.weekdays()) days.add(center(s,12,faint));
                int shift=Math.floorMod(first.getDayOfWeek().getValue()-Ui.first().getValue(),7);
                for(int i=0;i<42;i++){
                    LocalDate d=first.plusDays(i-shift);
                    JButton b=button(""+d.getDayOfMonth(),()->{picked[0]=d;run();});
                    b.setBorder(null);b.setPreferredSize(new Dimension(31,31));
                    b.setBackground(new Color(0,0,0,0));
                    b.setForeground(d.getMonth()==first.getMonth()?white:faint.darker());
                    b.getAccessibleContext().setAccessibleName(Ui.date(d));
                    if(d.equals(c.preview?Poster.NOW.toLocalDate():LocalDate.now()))CardStyle.accent(b,green);
                    else if(d.equals(picked[0]))b.setBorder(BorderFactory.createLineBorder(green,1,true));
                    b.setBorderPainted(d.equals(picked[0])&&!d.equals(c.preview?Poster.NOW.toLocalDate():LocalDate.now()));
                    var slot=panel(new GridBagLayout());slot.add(b);days.add(slot);
                }
                days.revalidate();days.repaint();
            }
        };
        var previous=button("‹",()->{picked[0]=picked[0].minusMonths(1);draw.run();});
        var next=button("›",()->{picked[0]=picked[0].plusMonths(1);draw.run();});
        Ui.tip(previous,"Önceki ay");Ui.tip(next,"Sonraki ay");
        previous.setPreferredSize(new Dimension(34,27));next.setPreferredSize(new Dimension(34,27));
        var navigation=panel(new BorderLayout(5,0));
        navigation.add(previous,BorderLayout.WEST);navigation.add(next,BorderLayout.EAST);
        navigation.add(button("Bugün",()->{picked[0]=LocalDate.now();draw.run();}));
        c.top(row(title,navigation));
        Ui.on(c,draw);draw.run();LocalDate[] today={LocalDate.now()};
        c.tick(30000,()->{LocalDate now=LocalDate.now();if(now.equals(today[0]))return;
            if(picked[0].equals(today[0]))picked[0]=now;today[0]=now;draw.run();});
    }
    private static void countdown(Card c){
        JLabel title=text("",16,white),left=center("",29,blue),when=center("",14,faint);
        String fallback=date.format((c.preview?Poster.NOW.toLocalDate():LocalDate.now()).plusYears(1).withDayOfYear(1).atStartOfDay());
        Runnable update=()->{
            String name=c.get("label",Ui.t("Yeni yıl"));
            int labelSize=16;while(labelSize>12&&title.getFontMetrics(font(labelSize)).stringWidth(name)>235)labelSize--;
            title.setFont(font(labelSize));title.setText(CardStyle.fit(title.getFontMetrics(title.getFont()),name,235));
            title.getAccessibleContext().setAccessibleName(name);title.setToolTipText(name.replace('<','‹'));
            try{
                LocalDateTime goal=LocalDateTime.parse(c.get("target",fallback),date);when.setText(Ui.input(false).format(goal));
                long t=goal.atZone(c.preview?Poster.NOW.getZone():ZoneId.systemDefault()).toEpochSecond()-(c.preview?Poster.NOW.toEpochSecond():Instant.now().getEpochSecond());
                String value=t<=0?Ui.t("Süre doldu"):String.format(tr,Ui.t("%d gün  %02d:%02d:%02d"),t/86400,t/3600%24,t/60%60,t%60);
                int size=34;
                while(size>16&&left.getFontMetrics(font(size)).stringWidth(value)>315)size--;
                left.setForeground(CardStyle.CYAN);left.setFont(font(size));left.setText(value);
            }catch(DateTimeException ex){left.setText(Ui.t("Tarih seç"));}
        };
        c.top(row(title,button("Düzenle",()->{
            var format=Ui.input(false);
            String example=format.format(LocalDateTime.of(2027,12,31,18,0));
            String initial=c.get("target",fallback);
            try{initial=format.format(LocalDateTime.parse(initial,date));}catch(DateTimeException ignored){}
            String input=c.ask(Ui.t("Hedef")+" · "+example,initial);if(input==null)return;
            try{input=date.format(LocalDateTime.parse(input,format));}catch(DateTimeException e){c.error(Ui.t("Geçerli bir tarih gir.")+" "+example);return;}
            String name=c.ask(Ui.t("Etiket"),c.get("label",Ui.t("Yeni yıl")));if(name==null)return;
            c.data.setProperty("label",name.strip());c.data.setProperty("target",input);c.changed.run();update.run();
        })));
        c.add(left);c.foot(when);Ui.on(c,update);update.run();c.tick(1000,update);
    }
    static double progress(ZonedDateTime now,int type){
        LocalDate d=now.toLocalDate();
        LocalDate first=switch(type){case 1->d.with(TemporalAdjusters.previousOrSame(Ui.first()));case 2->d.withDayOfMonth(1);case 3->d.withDayOfYear(1);default->d;};
        LocalDate next=switch(type){case 1->first.plusWeeks(1);case 2->first.plusMonths(1);case 3->first.plusYears(1);default->first.plusDays(1);};
        long a=first.atStartOfDay(now.getZone()).toEpochSecond(),b=next.atStartOfDay(now.getZone()).toEpochSecond();
        return (double)(now.toEpochSecond()-a)/(b-a);
    }
    private static void progress(Card c){
        String[] names={"Gün","Hafta","Ay","Yıl"};JPanel buttons=grid(1,4);
        Runnable select=()->{
            for(int i=0;i<buttons.getComponentCount();i++){
                var b=(JButton)buttons.getComponent(i);
                CardStyle.accent(b,i==Math.floorMod(c.number("period",0),4)?green:ink);
            }
        };
        for(int i=0;i<4;i++){int n=i;buttons.add(button(names[i],()->{c.put("period",""+n);select.run();c.repaint();}));}
        select.run();
        c.foot(buttons);
        c.add(art((g,w,h)->{
            int n=Math.floorMod(c.number("period",0),4);double ratio=progress(c.preview?Poster.NOW:ZonedDateTime.now(),n);
            g.setFont(font(43));g.setColor(white);g.drawString(Ui.percent(String.format(Ui.format(),"%.1f",Math.floor(ratio*1000)/10)),6,54);
            g.setFont(font(16));g.setColor(green);String name=Ui.t(names[n]);g.drawString(name,w-g.getFontMetrics().stringWidth(name)-6,49);
            g.setColor(new Color(255,255,255,30));g.fillRoundRect(6,h-24,w-12,11,11,11);
            g.setPaint(new GradientPaint(0,0,CardStyle.CYAN,w,0,green));g.fillRoundRect(6,h-24,(int)((w-12)*ratio),11,11,11);
        }));c.tick(1000,c::repaint);
    }
}
