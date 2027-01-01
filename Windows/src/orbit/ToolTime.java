package orbit;

import java.awt.*;
import java.awt.geom.*;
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
    static void wordFace(Graphics2D g,int width,LocalDateTime now){wordFace(g,width,now,null,0);}
    /** The hour and the minute in words. A new one comes up from below while the one before leaves upwards. */
    private static void wordFace(Graphics2D g,int width,LocalDateTime now,CardMotion motion,double light){
        String[] lines={hours(now.toLocalTime()),minutes(now.toLocalTime())},before={hours(now.toLocalTime().minusMinutes(1)),minutes(now.toLocalTime().minusMinutes(1))};
        // Turkish capitals have dots above them.
        int top=Ui.en()?27:34;int[] sizes={36,30},baseline={top,top+39};long minute=now.toLocalTime().toSecondOfDay()/60+1440*now.toLocalDate().toEpochDay();
        double come=motion==null?1:1-Math.max(0,Math.min(1,minute-motion.fade("minute",minute)));
        for(int i=0;i<2;i++){
            double here=motion==null?1:motion.arrive(i,4);boolean turns=come<1&&!lines[i].equals(before[i]);
            for(int old=turns?1:0;old>=0;old--){
                double share=old==1?1-come:turns?come:1;if(share*here<=.01)continue;
                var line=(Graphics2D)g.create();String words=old==1?before[i]:lines[i];
                line.setFont(font(wordSize(g,words,width,sizes[i])));line.setColor(i==0?white:CardLook.mix(green,white,light*.7));
                if(share*here<1)line.setComposite(AlphaComposite.SrcOver.derive((float)(share*here)));
                line.drawString(words,0,(float)(baseline[i]+(old==1?-1:1)*12*(1-share)+8*(1-here)));line.dispose();
            }
        }
        var foot=(Graphics2D)g.create();if(motion!=null)motion.appear(foot,motion.arrive(3,4),0,120);
        foot.setFont(CardLook.Role.LABEL.font);foot.setColor(faint);String date=Ui.date(now),numeric=Ui.clock(now);foot.drawString(date,0,124);
        int left=width-foot.getFontMetrics().stringWidth(numeric);
        if(left>12+foot.getFontMetrics().stringWidth(date)){foot.setColor(white);foot.drawString(numeric,left,124);}
        foot.dispose();
    }
    static void build(Card c){
        switch(c.kind){
            case "calendar" -> calendar(c);
            case "world" -> world(c);
            case "countdown" -> countdown(c);
            case "progress" -> progress(c);
            default -> {
                var motion=CardMotion.of(c);
                long[] last={Long.MIN_VALUE};
                c.speak(()->{var now=c.preview?Example.NOW:ZonedDateTime.now(Tools.time);return Tools.name(c.kind)+", "+Ui.clock(now)+", "+Ui.date(now);});
                c.add(art((g,w,h)->{
                    motion.frame(!c.preview);
                    LocalDateTime now=c.preview?Example.NOW.toLocalDateTime():LocalDateTime.now(Tools.time);
                    switch(c.kind){
                        case "clock" -> hands(g,w,h,now,motion);
                        case "flip" -> flaps(g,w,h,now,motion);
                        case "word" -> wordFace(g,w,now,motion,Ink.demoTime(c)/480.);
                        default -> digits(g,w,h,now,motion,c.preview?Ink.demoTime(c)/480.:0,Zones.here(c.preview?Example.NOW.getZone():ZoneId.systemDefault(),c.preview?Example.NOW.toInstant():Instant.now(Tools.time)));
                    }
                }));
                if(c.kind.equals("clock"))c.frames(true);else c.tick(1000,()->{
                    long value=Instant.now(Tools.time).getEpochSecond()/(c.kind.equals("word")?60:1);
                    if(value==last[0])return;
                    last[0]=value;c.repaint();
                });
            }
        }
    }
    /** The hands come from twelve and take their places once. The second hand carries the accent, it is the one that is now. */
    private static void hands(Graphics2D g,int w,int h,LocalDateTime now,CardMotion motion){
        double r=h/2.;var face=(Graphics2D)g.create();motion.appear(face,motion.arrive(0,6),r,r);
        face.setColor(CardLook.RAISED);face.fill(new Ellipse2D.Double(0,0,2*r,2*r));
        var tick=new Line2D.Double();var major=stroke(3);var minor=stroke(1);
        double drawn=motion.arrive(1,6);
        for(int i=0;i<60;i++){
            boolean hour=i%5==0;if(i/60.>drawn)break;
            hand(face,tick,r,r,r-5,hour?r-14:r-8,i/60.0,hour?white:faint,hour?major:minor);
        }
        double come=motion.arrive(2,6),minute=(now.getMinute()+now.getSecond()/60.0)/60,hour=(now.getHour()%12+minute)/12;
        hand(face,tick,r,r,32,-5,hour*come,white,stroke(5));hand(face,tick,r,r,46,-5,minute*come,white,major);
        double seconds=(now.getSecond()+(Ink.reduced?0:now.getNano()/1e9))/60;
        hand(face,tick,r,r,54,-11,seconds*come,green,stroke(2));
        face.setColor(green);face.fill(new Ellipse2D.Double(r-4,r-4,8,8));face.dispose();
        double left=h+16,room=w-left;String time=Ui.clock(now),half="";
        int gap=time.indexOf(' ');if(gap>0){half=time.substring(gap+1);time=time.substring(0,gap);}
        var words=(Graphics2D)g.create();motion.appear(words,motion.arrive(0,6),left,r);
        roll(words,motion,"time",CardLook.Role.HERO,time,half,left,r+6,room);words.dispose();
        words=(Graphics2D)g.create();motion.appear(words,motion.arrive(3,6),left,r+30);words.setColor(faint);
        // The longest days of a year are written short beside the dial.
        String date=Ui.date(now);int size=13;while(size>12&&words.getFontMetrics(font(size)).stringWidth(date)>room)size--;
        if(words.getFontMetrics(font(size)).stringWidth(date)>room)date=Ui.shortDate(now);
        words.setFont(font(size));words.drawString(date,(float)left,(float)r+32);words.dispose();
    }
    /** A number with its quiet end on the same line, as large as the room allows. Returns its width. */
    private static double roll(Graphics2D g,CardMotion motion,String name,CardLook.Role role,String text,String unit,double x,double baseline,double room){
        var small=CardStyle.font(Font.BOLD,role==CardLook.Role.HERO?17:14);var metrics=g.getFontMetrics(small);
        double wide=RollingDigits.width(g,role.font,text),tail=unit.isEmpty()?0:metrics.getStringBounds(unit,g).getWidth()+5,size=Math.min(1,room/(wide+tail));
        var line=(Graphics2D)g.create();line.translate(x,baseline);line.scale(size,size);motion.number(line,name,role,white,text,0,0);
        if(!unit.isEmpty()){line.setFont(small);line.setColor(faint);line.drawString(unit,(float)wide+5,0);}
        line.dispose();return (wide+tail)*size;
    }
    /** The whole time in one line. Hours and minutes lead, the seconds follow them quietly. */
    private static void digits(Graphics2D g,int w,int h,LocalDateTime now,CardMotion motion,double preview,String place){
        String time=Ui.pattern(Ui.amPm()?"h:mm":"HH:mm").format(now),seconds=Ui.pattern(":ss").format(now),half=Ui.amPm()?Ui.pattern("a").format(now):"";
        var top=(Graphics2D)g.create();motion.appear(top,motion.arrive(1,4),0,8);top.setFont(CardLook.Role.LABEL.font);top.setColor(faint);top.drawString(Ui.date(now),0,10);top.dispose();
        var line=(Graphics2D)g.create();
        double scale=1.5,first=RollingDigits.width(g,CardLook.Role.HERO.font,time)*scale,next=RollingDigits.width(g,CardLook.Role.HERO.font,seconds)*scale,
            tail=half.isEmpty()?0:g.getFontMetrics(CardLook.Role.TITLE.font).getStringBounds(half,g).getWidth()+6,size=Math.min(1,w/(first+next+tail));
        line.translate(0,h/2.+24*size);line.scale(size,size);motion.appear(line,motion.arrive(0,4),first/2,-24);
        var large=(Graphics2D)line.create();large.scale(scale,scale);
        motion.number(large,"time",CardLook.Role.HERO,white,time,0,0);
        large.translate(first/scale,0);
        if(preview>0){
            // Scrub a single second with the gallery pulse, without starting a real clock.
            var wheel=new RollingDigits();
            var font=CardLook.Role.HERO.font;
            wheel.set(large,font,seconds,0,false);
            wheel.set(large,font,Ui.pattern(":ss").format(now.plusSeconds(1)),0,true);
            wheel.paint(large,CardLook.FAINT,0,0,Math.round(CardLook.CHANGE*Math.min(1,preview)));
        }else motion.number(large,"seconds",CardLook.Role.HERO,CardLook.FAINT,seconds,0,0);
        large.dispose();
        if(!half.isEmpty()){line.setFont(CardLook.Role.TITLE.font);line.setColor(faint);line.drawString(half,(float)(first+next+6),0);}
        line.dispose();
        var foot=(Graphics2D)g.create();motion.appear(foot,motion.arrive(2,4),0,h-4);foot.setFont(CardLook.Role.NOTE.font);foot.setColor(CardLook.FAINT);foot.drawString(place,0,h-4);foot.dispose();
    }
    /** Three boards of two flaps. Only the flap of a digit that changes falls, and the new one stands behind it. */
    private static void flaps(Graphics2D g,int w,int h,LocalDateTime now,CardMotion motion){
        String stamp=Ui.pattern(Ui.amPm()?"hh:mm:ss":"HH:mm:ss").format(now),before=Ui.pattern(Ui.amPm()?"hh:mm:ss":"HH:mm:ss").format(now.minusSeconds(1));
        // The seconds count the falls, so each of them goes its whole way once.
        long second=now.toEpochSecond(ZoneOffset.UTC);double fall=1-Math.max(0,Math.min(1,second-motion.fade("fall",second)));
        double wide=(w-16)/3.;
        for(int i=0;i<3;i++){
            double x=i*(wide+8);var board=(Graphics2D)g.create();motion.appear(board,motion.arrive(i,5),x+wide/2,52);
            for(int d=0;d<2;d++){
                double left=x+d*(wide/2+1),own=wide/2-1;char next=stamp.charAt(i*3+d),old=before.charAt(i*3+d);
                if(fall>=1||next==old){
                    plate(board,left,own,true,1);plate(board,left,own,false,1);digit(board,left,own,next,i==2);
                    board.setColor(CardLook.GROUND);board.fill(new Rectangle2D.Double(left,FLAP-1,own,2));continue;
                }
                flap(board,left,own,true,next,1,i==2);flap(board,left,own,false,old,1,i==2);
                // The old upper half falls to the middle, then the new lower half comes down from there.
                if(fall<.5)flap(board,left,own,true,old,1-2*fall,i==2);else flap(board,left,own,false,next,2*fall-1,i==2);
            }
            board.dispose();
        }
        var foot=(Graphics2D)g.create();motion.appear(foot,motion.arrive(4,5),0,h-4);foot.setFont(CardLook.Role.NOTE.font);
        foot.setColor(CardLook.FAINT);foot.drawString(Ui.date(now),0,h-4);
        if(Ui.amPm()){String half=Ui.pattern("a").format(now);foot.drawString(half,w-foot.getFontMetrics().stringWidth(half),h-4);}
        foot.dispose();
    }
    private static final double FLAP=52;
    /** One half of a board with its half of the digit. Less than its whole height means that it is on its way down. */
    private static void flap(Graphics2D original,double x,double wide,boolean upper,char digit,double open,boolean quiet){
        if(open<=0)return;
        var g=(Graphics2D)original.create();g.translate(0,FLAP*(1-open));g.scale(1,open);
        g.clip(plate(g,x,wide,upper,open));digit(g,x,wide,digit,quiet);g.dispose();
    }
    private static Shape plate(Graphics2D g,double x,double wide,boolean upper,double open){
        var half=new Area(new RoundRectangle2D.Double(x,0,wide,2*FLAP,20,20));half.intersect(new Area(new Rectangle2D.Double(x,upper?0:FLAP+1,wide,FLAP-1)));
        g.setColor(CardLook.mix(upper?CardLook.RAISED:CardLook.ACTIVE,CardLook.GROUND,.45*(1-open)));g.fill(half);return half;
    }
    private static void digit(Graphics2D g,double x,double wide,char digit,boolean quiet){
        g.setFont(CardStyle.font(Font.BOLD,62));g.setColor(quiet?faint:white);
        double high=g.getFont().createGlyphVector(g.getFontRenderContext(),"0").getVisualBounds().getHeight(),own=g.getFontMetrics().getStringBounds(String.valueOf(digit),g).getWidth();
        g.drawString(String.valueOf(digit),(float)(x+(wide-own)/2),(float)(FLAP+high/2));
    }
    private static BasicStroke stroke(int width){
        return new BasicStroke(width,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND);
    }
    private static void hand(Graphics2D g,Line2D tick,double x,double y,double r,double s,double f,Color color,Stroke stroke){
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
                int room=CardLook.ROOM-timeLabel.getPreferredSize().width-weekday.getPreferredSize().width-(c.preview?26:56),size=15;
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
        LocalDate[] picked={c.preview?Example.NOW.toLocalDate():LocalDate.now(Tools.time)};JLabel title=text("",16,white),bottom=text("",13,faint);
        bottom.setHorizontalAlignment(SwingConstants.CENTER);
        class Month extends JPanel {
            int from=-1,current=-1;
            final ResultMotion selection=ResultMotion.of(this);
            Month(){super(new GridLayout(7,7,6,2));setOpaque(false);}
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
                    b.setForeground(d.getMonth()==first.getMonth()?white:CardLook.FAINT);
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
        JLabel title=text("",16,white),left=result("",29,white),when=center("",14,faint);
        left.setHorizontalAlignment(SwingConstants.CENTER);
        String fallback=date.format((c.preview?Example.NOW.toLocalDate():LocalDate.now(Tools.time)).plusYears(1).withDayOfYear(1).atStartOfDay());
        var edit=button("Düzenle",()->{});
        Runnable update=()->{
            String name=c.get("label",Ui.t("Yeni yıl"));
            int labelSize=16,room=CardLook.ROOM-8-edit.getPreferredSize().width;while(labelSize>12&&title.getFontMetrics(font(labelSize)).stringWidth(name)>room)labelSize--;
            title.setFont(font(labelSize));title.setText(CardStyle.fit(title.getFontMetrics(title.getFont()),name,room));
            title.getAccessibleContext().setAccessibleName(name);title.setToolTipText(name.replace('<','‹'));
            try{
                LocalDateTime goal=LocalDateTime.parse(c.get("target",fallback),date);when.setText(Ui.input(false).format(goal));
                long t=goal.atZone(c.preview?Example.NOW.getZone():ZoneId.systemDefault()).toEpochSecond()-(c.preview?Example.NOW.toEpochSecond():Instant.now(Tools.time).getEpochSecond());
                String value=countdownText(t);
                int size=34;
                while(size>16&&left.getFontMetrics(font(size)).stringWidth(value)>CardLook.ROOM)size--;
                left.setForeground(white);left.setFont(font(size));left.setText(value);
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
            g.setFont(font(13));g.setColor(faint);g.drawString(date,w-g.getFontMetrics().stringWidth(date),70);
            g.setFont(font(44));g.setColor(white);g.drawString(Ui.percent(String.format(Ui.format(),"%.1f",Math.floor(ratio*1000)/10)),0,54);
            g.setFont(font(16));g.setColor(green);String name=Ui.t(names[n]);g.drawString(name,w-g.getFontMetrics().stringWidth(name),49);
            g.setColor(CardLook.TRACK);g.fillRoundRect(0,h-12,w,8,8,8);
            g.setColor(green);double width=w*ResultMotion.between(before[0],ratio,span.fraction());
            g.fill(new java.awt.geom.RoundRectangle2D.Double(0,h-12,width,8,8,8));
        }));c.tick(1000,c::repaint);
    }
}
