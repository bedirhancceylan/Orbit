package orbit;

import java.awt.*;
import java.util.*;
import java.util.List;

/** Lines and distances that a moving card can share with the cards around it.
 * The same rule as CardAlignment.swift. Works on finished positions only. */
final class CardAlignment {
    private CardAlignment(){}
    static final int REACH=9,GAP=12;
    record Guide(boolean distance,int x1,int y1,int x2,int y2){
        private Guide turned(){return new Guide(distance,y1,x1,y2,x2);}
    }
    record Result(Point origin,List<Guide> guides){}
    private record Match(int position,int weight,Rectangle card,int line,int from,int to){}

    static Result align(Rectangle frame,Collection<Rectangle> cards,Rectangle area){
        if(frame.isEmpty()||area.isEmpty())return new Result(frame.getLocation(),List.of());
        // One axis after the other. The second one sees where the first ended.
        Match across=best(matches(frame,cards,area),frame.x);
        var next=new Rectangle(frame);
        if(across!=null)next.x=across.position;
        Rectangle flipped=turn(next);
        Match along=best(matches(flipped,cards.stream().map(CardAlignment::turn).toList(),turn(area)),flipped.x);
        if(along!=null)next.y=along.position;
        var guides=new ArrayList<Guide>();
        if(across!=null&&across.card!=null)guides.add(guide(across,next));
        if(along!=null&&along.card!=null)guides.add(guide(along,turn(next)).turned());
        return new Result(next.getLocation(),guides);
    }
    private static Rectangle turn(Rectangle r){return new Rectangle(r.y,r.x,r.height,r.width);}
    private static Guide guide(Match match,Rectangle own){
        Rectangle card=match.card;
        if(match.from==match.to)return new Guide(false,match.line,Math.min(own.y,card.y),match.line,Math.max(own.y+own.height,card.y+card.height));
        int y=(Math.max(own.y,card.y)+Math.min(own.y+own.height,card.y+card.height))/2;
        return new Guide(true,match.from,y,match.to,y);
    }
    private static Match best(List<Match> matches,int value){
        return matches.stream().filter(m->Math.abs(m.position-value)<=REACH)
            .min(Comparator.<Match>comparingInt(m->Math.abs(m.position-value)).thenComparingInt(Match::weight)).orElse(null);
    }
    private static List<Match> matches(Rectangle frame,Collection<Rectangle> cards,Rectangle area){
        int size=frame.width,right=frame.x+size,bottom=frame.y+frame.height;
        var result=new ArrayList<Match>();
        result.add(new Match(area.x+GAP,9000,null,0,0,0));
        result.add(new Match(area.x+area.width-GAP-size,9000,null,0,0,0));
        for(Rectangle card:cards){
            if(card.isEmpty())continue;
            int end=card.x+card.width,low=card.y+card.height;
            // Cards on the far side of the screen do not pull.
            int away=Math.max(0,Math.max(card.y-bottom,frame.y-low))+Math.max(0,Math.max(card.x-right,frame.x-end));
            if(away>=700)continue;
            result.add(new Match(card.x,away,card,card.x,0,0));
            result.add(new Match(end-size,away,card,end,0,0));
            if(low<=frame.y||card.y>=bottom)continue;
            // In the same row the distance counts too: the usual one, or the
            // one that two neighbours already keep.
            var gaps=new TreeSet<Integer>(List.of(GAP));
            for(Rectangle other:cards)if(!other.equals(card)&&other.y+other.height>card.y&&other.y<low)
                for(int distance:new int[]{other.x-end,card.x-other.x-other.width})if(distance>=6&&distance<=60)gaps.add(distance);
            for(int distance:gaps){
                int weight=away+(distance==GAP?2:3);
                result.add(new Match(end+distance,weight,card,0,end,end+distance));
                result.add(new Match(card.x-distance-size,weight,card,0,card.x-distance,card.x));
            }
        }
        return result;
    }

    /** The aligned place when nothing is in its way, otherwise the loose one. */
    static Result place(FreePlacement map,Point loose,Dimension size,Collection<Rectangle> cards,Rectangle area){
        var near=cards.stream().filter(area::intersects).toList();
        Result aligned=align(new Rectangle(loose,size),near,area);
        if(aligned.origin.equals(loose)||aligned.origin.equals(map.nearest(aligned.origin)))return aligned;
        return new Result(loose,List.of());
    }

    /** Thin lines above the desktop while a card moves. */
    static final class Overlay {
        private final List<JLine> lines=new ArrayList<>();
        private List<Guide> shown=List.of();
        private static final class JLine extends javax.swing.JWindow {
            private static final long serialVersionUID=1;
            JLine(Color color){setFocusableWindowState(false);setAlwaysOnTop(true);getContentPane().setBackground(color);}
        }
        // One small window per line. A full-screen layer would take the drop.
        void show(List<Guide> guides){
            if(guides.equals(shown))return;
            close();
            shown=guides;
            for(Guide guide:guides){
                var line=new JLine(guide.distance?new Color(0xffc872):new Color(0x65e7e1));
                boolean flat=guide.y1==guide.y2;
                line.setBounds(flat?new Rectangle(guide.x1,guide.y1-1,Math.max(2,guide.x2-guide.x1),2):
                    new Rectangle(guide.x1-1,guide.y1,2,Math.max(2,guide.y2-guide.y1)));
                lines.add(line);line.setVisible(true);
            }
        }
        void close(){lines.forEach(Window::dispose);lines.clear();shown=List.of();}
    }
}
