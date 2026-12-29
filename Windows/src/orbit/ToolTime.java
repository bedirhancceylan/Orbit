package orbit;

import java.awt.*;
import java.time.*;
import java.time.format.*;
import java.time.temporal.*;
import javax.swing.*;
import static orbit.Tools.*;

final class ToolTime {
    static final DateTimeFormatter day=DateTimeFormatter.ofPattern("d MMMM · EEEE",tr),
        time=DateTimeFormatter.ofPattern("HH:mm:ss",tr), shortTime=DateTimeFormatter.ofPattern("HH:mm",tr),
        date=DateTimeFormatter.ofPattern("dd.MM.uuuu HH:mm",tr).withResolverStyle(ResolverStyle.STRICT);
    private static final String[] digits={"","bir","iki","üç","dört","beş","altı","yedi","sekiz","dokuz"};
    static String words(int i){return i==0?"sıfır":(new String[]{"","on","yirmi","otuz","kırk","elli"}[i/10]+" "+digits[i%10]).strip();}
    static void build(Card c){
        switch(c.kind){
            case "calendar" -> calendar(c);
            case "world" -> world(c);
            case "countdown" -> countdown(c);
            case "progress" -> progress(c);
            default -> {
                c.add(art((g,w,h)->{
                    LocalDateTime now=LocalDateTime.now();String stamp=time.format(now);
                    if(c.kind.equals("clock")){
                        int x=70,y=h/2,r=Math.min(66,h/2-6);
                        g.setColor(new Color(4,12,31,125));g.fillOval(x-r,y-r,2*r,2*r);
                        for(int i=0;i<60;i++)hand(g,x,y,r-4,i%5==0?r-14:r-7,i/60.0,i%5==0?white:faint,i%5==0?3:1);
                        hand(g,x,y,32,-4,(now.getHour()+now.getMinute()/60.0)/12,white,5);
                        hand(g,x,y,46,-4,(now.getMinute()+now.getSecond()/60.0)/60,white,3);
                        double seconds=now.getSecond()+(Ink.reduced?0:now.getNano()/1e9);
                        hand(g,x,y,54,-10,seconds/60,blue,2);
                        g.setColor(blue);g.fillOval(x-4,y-4,8,8);
                        label(g,shortTime.format(now),w-87,h/2-12,41,white);label(g,day.format(now),w-87,h/2+24,13,faint);
                    }else if(c.kind.equals("flip")){
                        for(int i=0;i<3;i++){
                            int x=i*(w/3)+3;g.setColor(new Color(13,17,30,215));g.fillRoundRect(x,6,w/3-6,100,16,16);
                            label(g,stamp.substring(i*3,i*3+2),x+w/6-3,55,51,i==2?blue:white);
                            g.setColor(new Color(0,0,0,160));g.fillRect(x,55,w/3-6,2);
                        }
                        label(g,day.format(now),w/2,h-17,15,faint);
                    }else if(c.kind.equals("word")){
                        label(g,words(now.getHour()).toUpperCase(tr),w/2,35,32,white);
                        label(g,words(now.getMinute()).toUpperCase(tr),w/2,79,28,blue);
                        label(g,day.format(now),w/2,h-17,14,faint);
                    }else{
                        label(g,day.format(now),w/2,22,16,blue);label(g,stamp,w/2,77,55,white);
                        label(g,ZoneId.systemDefault().getId().replace('_',' '),w/2,h-16,13,faint);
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
            JLabel city=text("",15,white),timeLabel=text("",16,blue);
            updates[i]=()->{
                ZoneId z;try{z=ZoneId.of(c.get(key,defaults[n]));}catch(DateTimeException e){z=ZoneId.of(defaults[n]);}
                String id=z.getId();city.setText(id.substring(id.lastIndexOf('/')+1).replace('_',' '));
                timeLabel.setText(ZonedDateTime.now(z).format(DateTimeFormatter.ofPattern("EEE  HH:mm",tr)));
            };
            JButton pick=button("Seç",()->{
                if(c.preview)return;
                String[] zones=ZoneId.getAvailableZoneIds().stream().sorted().toArray(String[]::new);
                String next=(String)JOptionPane.showInputDialog(c,"Şehir ve saat dilimi","Dünya saati",JOptionPane.PLAIN_MESSAGE,null,zones,c.get(key,defaults[n]));
                if(next!=null){c.put(key,next);updates[n].run();}
            });
            rows.add(row(city,row(timeLabel,pick)));updates[i].run();
        }
        c.tick(1000,()->{for(Runnable f:updates)f.run();});
    }
    private static void calendar(Card c){
        LocalDate[] picked={LocalDate.now()};JLabel title=text("",16,white),bottom=center("",13,blue);
        JPanel days=grid(7,7);c.add(days);c.foot(bottom);
        Runnable draw=new Runnable(){
            public void run(){
                days.removeAll();LocalDate first=picked[0].withDayOfMonth(1);
                title.setText(first.format(DateTimeFormatter.ofPattern("MMMM uuuu",tr)));
                bottom.setText(day.format(picked[0]));
                for(String s:new String[]{"Pt","Sa","Ça","Pe","Cu","Ct","Pa"}) days.add(center(s,12,faint));
                int shift=first.getDayOfWeek().getValue()-1;
                for(int i=0;i<42;i++){
                    LocalDate d=first.plusDays(i-shift);
                    JButton b=button(""+d.getDayOfMonth(),()->{picked[0]=d;run();});
                    b.setBorder(null);
                    b.setForeground(d.equals(picked[0])?blue:d.getMonth()==first.getMonth()?white:faint.darker());
                    if(d.equals(LocalDate.now()))b.setForeground(green);
                    if(d.equals(picked[0]))b.setFont(font(17));
                    days.add(b);
                }
                days.revalidate();days.repaint();
            }
        };
        c.top(row(title,grid(1,3,button("‹",()->{picked[0]=picked[0].minusMonths(1);draw.run();}),
            button("Bugün",()->{picked[0]=LocalDate.now();draw.run();}),button("›",()->{picked[0]=picked[0].plusMonths(1);draw.run();}))));
        draw.run();LocalDate[] today={LocalDate.now()};
        c.tick(30000,()->{LocalDate now=LocalDate.now();if(now.equals(today[0]))return;
            if(picked[0].equals(today[0]))picked[0]=now;today[0]=now;draw.run();});
    }
    private static void countdown(Card c){
        JLabel title=text("",16,white),left=center("",29,blue),when=center("",14,faint);
        String fallback=date.format(LocalDate.now().plusYears(1).withDayOfYear(1).atStartOfDay());
        Runnable update=()->{
            title.setText(c.get("label","Yeni yıl"));
            try{
                LocalDateTime goal=LocalDateTime.parse(c.get("target",fallback),date);when.setText(date.format(goal));
                long t=goal.atZone(ZoneId.systemDefault()).toEpochSecond()-Instant.now().getEpochSecond();
                left.setText(t<=0?"Süre doldu":String.format(tr,"%d gün  %02d:%02d:%02d",t/86400,t/3600%24,t/60%60,t%60));
            }catch(DateTimeException ex){left.setText("Tarih seç");}
        };
        c.top(row(title,button("Düzenle",()->{
            String input=c.ask("Hedef · gg.aa.yyyy ss:dd",c.get("target",fallback));if(input==null)return;
            try{LocalDateTime.parse(input,date);}catch(DateTimeException e){c.error("Geçerli bir tarih gir. Örnek 31.12.2027 18:00");return;}
            String name=c.ask("Etiket",c.get("label","Yeni yıl"));if(name==null)return;
            c.data.setProperty("label",name.strip());c.data.setProperty("target",input);c.changed.run();update.run();
        })));
        c.add(left);c.foot(when);update.run();c.tick(1000,update);
    }
    static double progress(ZonedDateTime now,int type){
        LocalDate d=now.toLocalDate();
        LocalDate first=switch(type){case 1->d.with(DayOfWeek.MONDAY);case 2->d.withDayOfMonth(1);case 3->d.withDayOfYear(1);default->d;};
        LocalDate next=switch(type){case 1->first.plusWeeks(1);case 2->first.plusMonths(1);case 3->first.plusYears(1);default->first.plusDays(1);};
        long a=first.atStartOfDay(now.getZone()).toEpochSecond(),b=next.atStartOfDay(now.getZone()).toEpochSecond();
        return (double)(now.toEpochSecond()-a)/(b-a);
    }
    private static void progress(Card c){
        String[] names={"Gün","Hafta","Ay","Yıl"};JPanel buttons=grid(1,4);
        for(int i=0;i<4;i++){int n=i;buttons.add(button(names[i],()->{c.put("period",""+n);c.repaint();}));}
        c.foot(buttons);
        c.add(art((g,w,h)->{
            int n=Math.floorMod(c.number("period",0),4);double ratio=progress(ZonedDateTime.now(),n);
            label(g,names[n]+"  ·  %"+String.format(tr,"%.1f",ratio*100),w/2,41,32,white);
            g.setColor(new Color(255,255,255,30));g.fillRoundRect(6,h-24,w-12,11,11,11);
            g.setPaint(new GradientPaint(0,0,blue,w,0,violet));g.fillRoundRect(6,h-24,(int)((w-12)*ratio),11,11,11);
        }));c.tick(5000,c::repaint);
    }
}
