package orbit;

import java.awt.*;
import java.awt.geom.*;
import java.time.*;
import java.time.format.*;
import java.util.*;
import javax.swing.*;
import static orbit.CardStyle.*;

/** Wide catalogue renderings of the square desktop layouts. The examples are
 * fixed, contain no account or device data, and have no live controls. */
final class Poster extends JComponent {
    static final int W=352,H=185;
    static final ZonedDateTime NOW=ZonedDateTime.of(LocalDateTime.of(2026,12,29,14,5,20),ZoneId.of("Europe/Istanbul"));
    private final String key;
    private final JComponent[] glasses=new JComponent[2];
    private final boolean ink;
    private static final Set<String> WIDE=Set.of("ink.timer","ink.pomodoro","timer","pomodoro","stopwatch","note","units","epoch","checksum","stars","cube","breathe","countdown");
    static Cards.Surface surface(String key){
        var view=Cards.size(key).height>H||WIDE.contains(key)?new Poster(key):Cards.create(key,new Properties(),()->{},true);
        var surface=new Cards.Surface(view,2);
        surface.poster=true;surface.setSize(W,H);Cards.layout(surface);return surface;
    }
    private Poster(String key){this.key=Ink.base(key);ink=Ink.pick(key);Ink.apply(this,ink);}
    private static void text(Graphics2D g,String value,int x,int y,int width,int size,Color color){
        g.setColor(color);g.setFont(font(size>=15?Font.BOLD:Font.PLAIN,size));
        g.drawString(fit(g.getFontMetrics(),value,width),x,y);
    }
    private static void mono(Graphics2D g,String value,int x,int y,Color color){
        g.setColor(color);g.setFont(new Font(Font.MONOSPACED,Font.PLAIN,14));g.drawString(value,x,y);
    }
    private static void line(Graphics2D g,int y){
        g.setColor(EDGE);g.drawLine(21,y,331,y);
    }
    private static void tag(Graphics2D g,String caption,int right,int y,Color color){
        g.setFont(font(Font.BOLD,12));int width=g.getFontMetrics().stringWidth(caption)+24;
        g.setColor(color);g.fillRoundRect(right-width,y-17,width,25,15,15);
        g.setColor(ON);g.drawString(caption,right-width+12,y);
    }
    private void timer(Graphics2D g){
        boolean watch=key.equals("stopwatch"),focus=key.equals("pomodoro");
        long ms=watch?186510:focus?715000:202000;
        double share=watch?(ms%60000)/60000.:ms/(focus?1500000.:300000.);
        Color hue=watch?BLUE:focus?MINT:GOLD;
        if(ink){
            Color shade=focus?Ink.lime:Ink.orange;
            text(g,Ui.t(focus?"Odak":"Zamanlayıcı"),23,47,164,18,shade);
            text(g,TimeModel.clock(ms,false),20,112,178,52,FG);
            text(g,focus?"1 / 4":"5"+Ui.t(" dk"),22,148,153,16,SUB);
            var art=(Graphics2D)g.create();art.translate(258,91);
            if(focus){
                double open=1-share;
                art.rotate(.055*Ink.demoTime(this)/480.);
                art.scale(1.18,1.18);Ink.flower(art,0,0,open);
            }else{
                art.scale(1.2,1.2);Ink.dial(art,0,0,share);
            }
            art.dispose();return;
        }
        g.setStroke(new BasicStroke(7,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
        g.setColor(FIELD);g.drawOval(25,36,112,112);
        g.setPaint(new GradientPaint(60,36,hue,100,147,hue.darker()));
        g.draw(new Arc2D.Double(25,36,112,112,90,-360*share,Arc2D.OPEN));
        double angle=2*Math.PI*share;
        g.setColor(hue);g.fill(new Ellipse2D.Double(76+56*Math.sin(angle),87-56*Math.cos(angle),10,10));
        for(int mark=0;mark<60;mark++){
            double a=mark*Math.PI/30,r=mark%5==0?35:40;
            g.setColor(mark%5==0?hue:TRACK);
            g.setStroke(new BasicStroke(mark%5==0?2.5f:1.5f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
            g.draw(new Line2D.Double(81+r*Math.sin(a),92-r*Math.cos(a),81+44*Math.sin(a),92-44*Math.cos(a)));
        }
        String value=TimeModel.clock(ms,watch);
        int dot=value.indexOf('.');
        text(g,Ui.t(watch?"Kronometre":focus?"Odak":"Zamanlayıcı"),161,55,178,16,hue);
        if(watch){
            text(g,value.substring(0,dot),158,111,119,43,FG);
            int width=g.getFontMetrics().stringWidth(value.substring(0,dot));
            text(g,value.substring(dot),159+width,111,62,27,BLUE);
            text(g,Ui.t("Turlar · ")+"0",161,143,160,15,SUB);
        }else{
            text(g,value,158,111,181,49,FG);
            if(!focus)text(g,"5"+Ui.t(" dk"),161,143,152,16,SUB);
            else{
                text(g,"1 / 4",161,143,60,15,SUB);
                for(int i=0;i<4;i++){g.setColor(i==0?hue:TRACK);g.fillRoundRect(214+i*29,134,24,6,5,5);}
            }
        }
    }
    private static void countdown(Graphics2D g){
        var target=NOW.plusYears(1).withDayOfYear(1).toLocalDate().atStartOfDay(NOW.getZone());
        long remaining=Duration.between(NOW,target).toSeconds();
        text(g,Ui.t("Yeni yıl"),22,38,302,18,SUB);
        text(g,remaining/86400+(Ui.en()?" days":" gün"),21,104,111,27,MINT);
        text(g,String.format(Locale.ROOT,"%02d:%02d:%02d",remaining/3600%24,remaining/60%60,remaining%60),136,104,201,38,FG);
        text(g,Ui.input(false).format(target),23,148,302,15,SUB);
    }
    private static void conversion(Graphics2D g){
        text(g,Tools.name("units"),22,36,308,17,SUB);
        text(g,"100",20,114,98,41,FG);text(g,"°C",110,114,34,21,SUB);
        g.setColor(SUB);g.setStroke(new BasicStroke(2.1f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
        g.drawLine(156,100,187,100);g.drawPolyline(new int[]{179,187,179},new int[]{92,100,108},3);
        text(g,"212",207,114,98,41,MINT);text(g,"°F",297,114,32,21,MINT);
    }
    private static void unix(Graphics2D g){
        text(g,Tools.name("epoch"),22,34,295,17,SUB);
        text(g,Long.toString(NOW.toEpochSecond()),20,89,226,31,FG);
        text(g,Ui.en()?"seconds":"saniye",251,89,82,15,SUB);
        text(g,Ui.input(true).format(NOW),22,130,305,20,CYAN);
        text(g,"UTC"+NOW.getOffset(),22,158,285,13,SUB);
    }
    private static void checksum(Graphics2D g){
        text(g,"SHA-256",22,39,295,18,FG);
        String hash=ToolWork.SAMPLE_HASH;
        for(int i=0;i<2;i++)mono(g,hash.substring(32*i,32*(i+1)),22,89+i*29,i==0?CYAN:FG);
    }
    private static void shelf(Graphics2D g,double pulse){
        text(g,Tools.name("files"),22,33,230,17,FG);
        String[] names={Ui.t("Ders notları.pdf"),Ui.t("Proje"),Ui.t("Ödev taslağı.docx")};
        int[] anchors={67,176,285};
        var shelf=new Path2D.Double();shelf.moveTo(24,117);shelf.lineTo(328,117);
        shelf.lineTo(339,133);shelf.lineTo(13,133);shelf.closePath();
        g.setPaint(new GradientPaint(0,117,new Color(0x191e28),0,133,new Color(0x424d61)));g.fill(shelf);
        g.setColor(new Color(0x66758e));g.fillRoundRect(13,133,326,3,3,3);
        for(int i=0;i<3;i++){
            int x=anchors[i];var paper=(Graphics2D)g.create();paper.translate(x,123);
            if(i==0){paper.translate(0,-3*pulse);paper.rotate(-.034*pulse);}
            if(i==1){
                var back=new Path2D.Double();back.moveTo(-34,0);back.lineTo(-34,-54);
                back.lineTo(-9,-54);back.lineTo(-2,-47);back.lineTo(32,-47);back.lineTo(32,0);back.closePath();
                paper.setColor(new Color(0x4885c2));paper.fill(back);
                paper.setColor(new Color(0xc7deef));paper.fillRoundRect(-27,-42,54,37,5,5);
                paper.setPaint(new GradientPaint(0,-34,new Color(0x92d6fb),0,0,new Color(0x3279c5)));
                paper.fillRoundRect(-35,-35,70,35,8,8);
            }else{
                var doc=new Path2D.Double();
                doc.moveTo(-24,0);doc.lineTo(-24,-67);doc.lineTo(10,-67);doc.lineTo(24,-53);doc.lineTo(24,0);doc.closePath();
                paper.setPaint(new GradientPaint(0,-67,new Color(0xf6f6ff),0,0,new Color(0xb3bfd3)));paper.fill(doc);
                paper.setColor(new Color(0x667991));paper.fillPolygon(new int[]{10,24,10},new int[]{-67,-53,-53},3);
                paper.setColor(new Color(0x627389));paper.fillRect(-17,-45,28,2);paper.fillRect(-17,-38,34,2);
                if(i==0){paper.setColor(ROSE);paper.fillRoundRect(-30,-26,47,20,5,5);Tools.label(paper,"PDF",-6,-16,13,ON);}
                else{
                    paper.setColor(new Color(0x386ec5));paper.fillRect(-24,-28,48,28);
                    Tools.label(paper,"DOCX",0,-14,13,Color.WHITE);
                }
            }
            paper.dispose();
            var metrics=g.getFontMetrics(Tools.font(12));
            int space=names[i].indexOf(' ');
            if(space>0){
                Tools.label(g,names[i].substring(0,space),x,148,12,FG);
                Tools.label(g,FileShelf.fitName(metrics,names[i].substring(space+1),106),x,164,12,FG);
            }else Tools.label(g,names[i],x,156,12,FG);
        }
    }
    private static void appIcon(Graphics2D g,int index,int y){
        var icon=(Graphics2D)g.create();icon.translate(31,y-3);
        icon.setStroke(new BasicStroke(1.6f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
        if(index==0){
            icon.setColor(BLUE);icon.fillRoundRect(-11,-12,22,25,6,6);icon.setColor(ON);
            for(int line=-5;line<=5;line+=5)icon.drawLine(-6,line,line==5?0:6,line);
            icon.setColor(FG);for(int x=-6;x<=6;x+=6)icon.drawLine(x,-13,x,-9);
        }else if(index==1){
            icon.setColor(MINT);icon.fillRoundRect(-10,-13,20,26,6,6);icon.setColor(ON);
            icon.fillRect(-7,-10,14,5);
            for(int i=-1;i<=1;i++)for(int j=0;j<3;j++)icon.fillOval(i*5-1,-2+j*5,3,3);
        }else{
            icon.setColor(GOLD);icon.fillOval(-14,-12,28,24);icon.setColor(Ink.black);icon.fillOval(3,0,13,13);
            icon.setColor(new Color(0xbc4648));icon.fillOval(-9,-3,5,5);icon.setColor(new Color(0x3356a5));icon.fillOval(-3,-9,5,5);
            icon.setColor(FG);icon.drawLine(-6,11,11,-12);
        }
        icon.dispose();
    }
    private void rows(Graphics2D g){
        boolean task=key.equals("tasks"),reading=key.equals("reading"),spending=key.equals("budget");
        String[] rows=switch(key){
            case "tasks"->TaskList.sampleRows();
            case "reading"->new String[]{"example.org/tasarim","example.com/makale","example.org/mimari"};
            case "budget"->new String[]{Ui.t("Ulaşım"),Ui.t("Kahve"),Ui.t("Kitap")};
            default->new String[]{"notepad.exe","calc.exe","mspaint.exe"};
        };
        text(g,Tools.name(key),22,33,205,17,FG);
        String top=task?"1 / "+rows.length:spending?"445 ₺":rows.length+Ui.t(" kayıt");
        if(spending){
            g.setColor(GOLD);g.fillRoundRect(229,10,99,31,17,17);
            Tools.label(g,top,278,26,18,ON);
        }else{
            var metrics=g.getFontMetrics(font(Font.PLAIN,14));
            text(g,top,327-metrics.stringWidth(top),32,118,14,ink?Ink.lime:MINT);
        }
        for(int i=0;i<3;i++){
            int y=63+i*42;
            if(i>0)line(g,y-23);
            Color tint=i==0&&task?MINT:i==1?CYAN:BLUE;
            if(ink&&task){
                Ink.notebook(i).paintIcon(this,g,21,y-12);
                if(i==0){
                    g.setColor(MINT);g.fillOval(35,y-3,17,17);g.setColor(ON);
                    g.setStroke(new BasicStroke(2,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                    g.drawPolyline(new int[]{40,43,48},new int[]{y+5,y+8,y+2},3);
                }
            }else if(task){
                g.setColor(tint);g.setStroke(new BasicStroke(1.8f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                g.drawOval(23,y-11,18,18);
                if(i==0)g.drawPolyline(new int[]{27,31,37},new int[]{y-2,y+2,y-6},3);
            }else if(reading){
                var chain=(Graphics2D)g.create();chain.translate(33,y-2);chain.rotate(-.75);
                chain.setStroke(new BasicStroke(2));chain.setColor(tint);
                chain.drawRoundRect(-12,-5,14,10,9,9);chain.drawRoundRect(-2,-5,14,10,9,9);chain.dispose();
            }else if(!spending)appIcon(g,i,y);
            text(g,rows[i],spending?22:58,y+4,task?238:225,15,task&&i==0?MINT:FG);
            if(spending){
                String amount=new String[]{"120 ₺","85 ₺","240 ₺"}[i];
                text(g,amount,329-g.getFontMetrics(font(Font.BOLD,15)).stringWidth(amount),y+4,70,15,GOLD);
            }
        }
    }
    private static void calendar(Graphics2D g){
        LocalDate date=NOW.toLocalDate();
        text(g,Ui.pattern("MMMM").format(date),21,37,113,19,FG);text(g,""+date.getYear(),22,58,100,14,SUB);
        text(g,""+date.getDayOfMonth(),19,127,112,53,MINT);text(g,Ui.pattern("EEEE").format(date),22,152,105,14,SUB);
        int start=Math.floorMod(date.withDayOfMonth(1).getDayOfWeek().getValue()-Ui.first().getValue(),7);
        int weeks=(date.lengthOfMonth()+start+6)/7;
        String[] names=Ui.weekdays();
        for(int column=0;column<7;column++){
            int x=143+column*29;
            Tools.label(g,names[column],x,31,12,SUB);
            for(int row=0;row<weeks;row++){
                int day=1+row*7+column-start,y=56+row*(weeks==6?21:24);
                if(day<1||day>date.lengthOfMonth())continue;
                if(day==date.getDayOfMonth()){g.setColor(MINT);g.fillRoundRect(x-12,y-11,24,22,12,12);}
                Tools.label(g,""+day,x,y,12,day==date.getDayOfMonth()?ON:FG);
            }
        }
    }
    private void note(Graphics2D g){
        boolean count=key.equals("words");
        text(g,Tools.name(key),22,32,210,17,FG);
        text(g,Ui.t("Bugün için kısa notlar"),22,74,305,19,FG);
        text(g,Ui.t("Proje taslağını ve kısa sunumu tamamla."),22,103,310,14,SUB);
        if(count){
            line(g,129);
            String sample=Ui.t("Bugün için kısa notlar")+"\n\n"+Ui.t("Proje taslağını ve kısa sunumu tamamla.");
            text(g,ToolWork.counts(sample,3),22,156,309,14,MINT);
        }else{line(g,129);line(g,157);}
    }
    private static void calculator(Graphics2D g){
        text(g,"200 + 10%",23,60,267,24,SUB);
        g.setColor(MINT);g.fillRoundRect(24,83,31,4,4,4);g.fillRoundRect(24,94,31,4,4,4);
        text(g,"220",20,157,266,62,FG);
    }
    private static void compare(Graphics2D g){
        text(g,Ui.t("Metin karşılaştır"),22,32,308,17,FG);
        for(int i=0;i<2;i++){
            int y=74+i*39;
            g.setColor(FIELD);g.fillRoundRect(20,y-22,311,32,13,13);
            mono(g,"func next() { return "+(i==0?"24":"54")+" }",32,y,FG);
            int x=32+g.getFontMetrics().stringWidth("func next() { return ");
            g.setColor(i==0?ROSE:MINT);g.fillRoundRect(x-1,y+3,10,3,3,3);
        }
        text(g,Ui.t("İlk fark  ·  Satır 1  ·  Karakter 22"),22,157,312,13,ROSE);
    }
    private static void codec(Graphics2D g){
        text(g,Ui.t("Base64 kodla"),22,34,300,17,FG);
        mono(g,"Orbit",22,71,FG);
        line(g,92);
        g.setFont(new Font(Font.MONOSPACED,Font.BOLD,25));g.setColor(CYAN);g.drawString("T3JiaXQ=",22,142);
    }
    private static void limits(Graphics2D g){
        text(g,Ui.t("Kalan kullanım"),22,35,260,18,FG);
        for(int i=0;i<2;i++){
            int y=69+i*58;double pct=i==0?.68:.42;Color tint=i==0?MINT:BLUE;
            text(g,i==0?Ui.t("5 saat"):Ui.t("7 gün"),23,y,190,14,SUB);
            text(g,UsageCard.percent(100*pct),283,y,51,16,tint);
            for(int n=0;n<40;n++){
                g.setColor(n<Math.round(pct*40)?tint:FIELD);
                g.fillRoundRect(23+n*77/10,y+11,5,13,4,4);
            }
        }
    }
    // Only these scenes move their own geometry. For every other preview the
    // sample is static and a single emphasis is painted on its measured part.
    static void motion(JComponent sample,String key,double amount){
        boolean moves=switch(key){
            case "ink.pomodoro","ink.music","files","word","weather","digital","cube","stars","water"->true;
            default->false;
        };
        sample.putClientProperty("ink.demo",moves&&!Ink.reduced?(long)(amount*480):0L);
    }
    private static void halo(Graphics2D g,double x,double y,double radius){
        g.draw(new Ellipse2D.Double(x-radius,y-radius,radius*2,radius*2));
    }
    private static void band(Graphics2D g,int x,int y,int w,int h){
        var color=g.getColor();
        g.setColor(new Color(color.getRed(),color.getGreen(),color.getBlue(),color.getAlpha()/5));
        g.fillRoundRect(x,y,w,h,12,12);
    }
    static void accent(Graphics2D original,String key,double amount){
        if(amount<=0||Ink.reduced)return;
        Graphics2D g=(Graphics2D)original.create();Cards.quality(g);
        Color hue=switch(key){
            case "ink.timer","timer","budget","moon","countdown","music"->GOLD;
            case "ram","cube","ink.cpu","disks","flip"->VIOLET;
            case "water","world","reading","stars","stopwatch","clock","cpu"->BLUE;
            default->MINT;
        };
        g.setColor(new Color(hue.getRed(),hue.getGreen(),hue.getBlue(),(int)(amount*174)));
        g.setStroke(new BasicStroke(1.85f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
        switch(key){
            case "ink.pomodoro","ink.music","files","word","weather","digital","cube","stars"->{}
            case "ink.timer"->{
                double a=Ink.dialAngle(202./300);
                g.draw(new Line2D.Double(258+47*Math.sin(a),91-49*Math.cos(a),
                    258+67*Math.sin(a),91-70*Math.cos(a)));
            }
            case "ink.cpu"->g.drawLine(319,81,332,81);
            case "ink.tasks"->halo(g,43,68,10);
            case "ink.limits"->halo(g,94,77,54);
            case "timer","pomodoro","stopwatch"->{
                double share=key.equals("timer")?202./300:key.equals("pomodoro")?715./1500:6.51/60;
                double angle=share*2*Math.PI;
                halo(g,81+56*Math.sin(angle),92-56*Math.cos(angle),6+3*amount);
            }
            case "limits"->g.drawRoundRect(222,78,10,17,5,5);
            case "music"->halo(g,151+177*61./180,85,5);
            case "nearby"->halo(g,35,74,13);
            case "clock"->halo(g,88+54*Math.sin(2*Math.PI/3),119,5);
            case "flip"->{
                for(int x:new int[]{18,126,234}){
                    g.drawLine(x,70,x+6,70);g.drawLine(x+94,70,x+100,70);
                }
            }
            case "world"->band(g,232,23,103,30);
            case "countdown"->band(g,17,127,202,29);
            case "progress"->halo(g,20+312*ToolTime.progress(NOW,0),117,7);
            case "calendar"->{
                LocalDate date=NOW.toLocalDate();
                int start=Math.floorMod(date.withDayOfMonth(1).getDayOfWeek().getValue()-Ui.first().getValue(),7);
                int cell=start+date.getDayOfMonth()-1;
                g.drawRoundRect(129+29*(cell%7),43+(cell/7)*(date.lengthOfMonth()+start>35?21:24),28,26,14,14);
            }
            case "tasks"->halo(g,32,60,12);
            case "note"->band(g,17,51,264,33);
            case "reading"->halo(g,33,61,15);
            case "apps"->g.drawRoundRect(17,44,28,32,9,9);
            case "words"->band(g,16,136,92,29);
            case "calculator"->band(g,14,103,148,65);
            case "units"->band(g,199,70,128,59);
            case "color"->g.drawRoundRect(12,12,108,126,28,28);
            case "system"->halo(g,257,152,7);
            case "cpu"->g.drawLine(328,125,338,125);
            case "ram"->halo(g,14+324*9.8/16,154,7);
            case "disks"->halo(g,95,154,7);
            case "water"->{}
            case "breathe"->halo(g,88,92,60);
            case "budget"->g.drawRoundRect(226,7,105,37,19,19);
            case "rates"->band(g,30,48,78,29);
            case "compare"->{
                int x=32+g.getFontMetrics(new Font(Font.MONOSPACED,Font.PLAIN,14)).stringWidth("func next() { return ");
                for(int y:new int[]{78,117})g.drawLine(x-2,y,x+10,y);
            }
            case "codec"->band(g,15,115,148,40);
            case "epoch"->band(g,16,106,302,34);
            case "checksum"->g.drawRoundRect(14,62,322,76,18,18);
            case "moon"->halo(g,76,92,49);
            case "photo"->halo(g,249,62,27+amount*4);
            case "rhythm"->g.drawLine(304,81,324,81);
            default->throw new IllegalArgumentException(key);
        }
        g.dispose();
    }
    @Override protected void paintComponent(Graphics graphics){
        var g=(Graphics2D)graphics.create();Cards.quality(g);
        switch(key){
            case "calendar"->calendar(g);
            case "tasks","reading","apps","budget"->rows(g);
            case "files"->shelf(g,Ink.demoTime(this)/480.);
            case "timer","pomodoro","stopwatch"->timer(g);
            case "units"->conversion(g);
            case "stars"->ToolVisual.stars(g,W,H,1.4,Ink.demoTime(this)/480.);
            case "cube"->ToolVisual.cube(g,W,H,1.4+Ink.demoTime(this)/2100.);
            case "breathe"->ToolVisual.breathing(g,W,H,0,false);
            case "countdown"->countdown(g);
            case "checksum"->checksum(g);
            case "epoch"->unix(g);
            case "words","note"->note(g);
            case "calculator"->calculator(g);
            case "compare"->compare(g);
            case "codec"->codec(g);
            case "photo"->ToolWork.landscape(g,W,H);
            case "limits"->{
                if(!ink)limits(g);
                else for(int i=0;i<2;i++){
                    if(glasses[i]==null){
                        glasses[i]=Ink.quota(this,i==0?Ui.t("5 saat"):Ui.t("7 gün"),i==0?68:42,"",false,i==0?MINT:BLUE);
                        glasses[i].setSize(152,142);
                    }
                    var quota=glasses[i];
                    var glass=(Graphics2D)g.create(18+164*i,22,152,142);quota.printAll(glass);glass.dispose();
                }
            }
            default->throw new IllegalStateException(key);
        }
        g.dispose();
    }
}
