package orbit;

import java.awt.*;
import java.awt.geom.*;
import javax.swing.Icon;

/** Line icons drawn in the current Graphics2D transform, including fractional desktop scaling. */
record Glyph(String name,int size) implements Icon {
    public int getIconWidth(){return size;}
    public int getIconHeight(){return size;}
    private static Path2D line(double... xy){
        var p=new Path2D.Double();p.moveTo(xy[0],xy[1]);
        for(int i=2;i<xy.length;i+=2)p.lineTo(xy[i],xy[i+1]);
        return p;
    }
    public void paintIcon(Component component,Graphics graphics,int x,int y){
        var g=(Graphics2D)graphics.create();
        Cards.quality(g);g.translate(x,y);g.scale(size/24.,size/24.);
        g.setColor(component.getForeground());
        g.setStroke(new BasicStroke(1.8f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
        switch(name){
            case "Arkadaşlar" -> {
                g.drawOval(5,4,7,7);g.drawArc(2,14,13,12,0,180);
                g.drawArc(13,5,6,6,-75,150);g.drawArc(12,14,10,11,0,75);
            }
            case "Seçki" -> {
                g.draw(line(10,3,12.5,9.5,19,12,12.5,14.5,10,21,7.5,14.5,1,12,7.5,9.5,10,3));
                g.drawLine(19,2,19,7);g.drawLine(16,5,22,5);
            }
            case "Tümü","Uygulamalar" -> {
                for(int a:new int[]{3,14})for(int b:new int[]{3,14})g.drawRoundRect(a,b,7,7,2,2);
            }
            case "Favoriler","Yıldız" -> {
                var star=line(12,2.4,15,8.6,22,9.5,17,14.4,18.2,21.2,12,18,5.8,21.2,7,14.4,2,9.5,9,8.6);
                star.closePath();if(name.equals("Yıldız"))g.fill(star);else g.draw(star);
            }
            case "Masaüstünde" -> {
                g.drawRoundRect(2,4,20,13,3,3);g.drawLine(12,17,12,21);g.drawLine(8,21,16,21);
            }
            case "Ders" -> {
                g.draw(line(2,8,12,3,22,8,12,13,2,8));g.draw(line(6,10,6,16,12,19,18,16,18,10));g.drawLine(22,9,22,15);
            }
            case "Günlük" -> {
                g.drawRoundRect(3,5,18,16,4,4);g.drawLine(3,10,21,10);g.drawLine(8,3,8,7);g.drawLine(16,3,16,7);g.fillOval(7,13,3,3);
            }
            case "Saat ve sayaç" -> {g.drawOval(3,3,18,18);g.draw(line(12,7,12,12,16,14));}
            case "Çalışma alanı" -> {g.drawRoundRect(2,7,20,14,4,4);g.draw(line(8,7,8,4,16,4,16,7));g.drawLine(2,13,22,13);}
            case "Sağlık" -> {
                var p=line(12,20,4,12);p.curveTo(-2,5,8,-1,12,7);p.curveTo(16,-1,26,5,20,12);p.closePath();g.draw(p);
            }
            case "Geliştirme" -> {g.draw(line(7,6,2,12,7,18));g.draw(line(17,6,22,12,17,18));g.drawLine(14,4,10,20);}
            case "Araçlar" -> {g.drawLine(3,6,21,6);g.drawLine(3,18,21,18);g.fillOval(5,3,6,6);g.fillOval(13,15,6,6);}
            case "Finans" -> {g.draw(line(3,4,3,20,21,20));g.draw(line(6,15,11,10,14,13,21,6));g.draw(line(16,6,21,6,21,11));}
            case "Sistem" -> {
                g.drawRoundRect(5,5,14,14,4,4);g.drawRoundRect(9,9,6,6,2,2);
                for(int i:new int[]{8,12,16}){g.drawLine(i,2,i,4);g.drawLine(2,i,4,i);g.drawLine(20,i,22,i);g.drawLine(i,20,i,22);}
            }
            case "Keyif" -> {g.draw(line(9,16,9,6,20,3,20,14));g.drawOval(3,14,6,5);g.drawOval(14,12,6,5);}
            case "Ara" -> {g.drawOval(3,3,13,13);g.drawLine(14,14,21,21);}
            case "Ekle" -> {g.drawLine(5,12,19,12);g.drawLine(12,5,12,19);}
            case "Değiştir" -> {
                g.drawLine(4,8,20,8);g.draw(line(16,4,20,8,16,12));g.drawLine(4,16,20,16);g.draw(line(8,12,4,16,8,20));
            }
            case "Yukarı" -> g.draw(line(6,15,12,9,18,15));
            case "Aşağı" -> g.draw(line(6,9,12,15,18,9));
            case "Önceki" -> g.draw(line(15,6,9,12,15,18));
            case "Sonraki" -> g.draw(line(9,6,15,12,9,18));
            case "Kaldır" -> {g.drawLine(6,6,18,18);g.drawLine(6,18,18,6);}
            case "Toplu seç" -> {
                g.drawRoundRect(3,3,14,14,3,3);g.draw(line(7,10,9,12,13,8));g.draw(line(21,8,21,21,8,21));
            }
            case "Geri al" -> {
                var p=line(3,9,14,9);p.curveTo(19,9,21,12,21,18);g.draw(p);g.draw(line(8,4,3,9,8,14));
            }
            case "Alarmları sustur" -> {
                g.drawArc(6,4,12,12,0,120);g.draw(line(18,10,18,12,21,17));g.draw(line(6,10,6,13,3,17,15,17));
                g.drawLine(10,20,14,20);g.drawLine(3,3,21,21);
            }
            case "Ayarlar" -> {g.drawOval(5,5,14,14);g.drawOval(9,9,6,6);for(int i=0;i<8;i++){g.drawLine(12,2,12,5);g.rotate(Math.PI/4,12,12);}}
            case "Küçült" -> g.drawLine(4,12,20,12);
            case "Büyüt" -> g.drawRoundRect(5,5,14,14,2,2);
            case "Bağlantı" -> {
                g.rotate(-Math.PI/4,12,12);
                g.drawRoundRect(1,8,13,8,8,8);g.drawRoundRect(10,8,13,8,8,8);
            }
            // A bookmark with an open or a filled ribbon.
            case "Okunmadı","Okundu" -> {
                var ribbon=line(7,3,17,3,17,21,12,16.5,7,21,7,3);ribbon.closePath();
                if(name.equals("Okundu"))g.fill(ribbon);g.draw(ribbon);
            }
            case "Dosya" -> {g.draw(line(6,2,14,2,20,8,20,22,6,22,6,2));g.draw(line(14,2,14,8,20,8));g.drawLine(10,12,16,12);g.drawLine(10,16,14,16);}
            case "Klasör" -> {g.draw(line(2,19,2,5,10,5,13,8,22,8,22,19,2,19));g.drawLine(2,11,22,11);}
            default -> {for(int i=0;i<3;i++)g.fillOval(3+7*i,10,4,4);}
        }
        g.dispose();
    }
}
