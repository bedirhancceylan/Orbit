package orbit;

import java.awt.Point;
import java.awt.Rectangle;
import java.util.*;
import java.util.List;
import java.util.function.Predicate;

/** Placement decisions on the event thread. Explorer never owns a saved coordinate. */
final class DesktopLayout {
    private DesktopLayout() {}

    private static boolean fits(Rectangle frame,List<Rectangle> screens){
        return screens.stream().anyMatch(s->s.contains(frame));
    }
    static boolean clear(Rectangle frame,Collection<Rectangle> obstacles){
        Rectangle r=new Rectangle(frame);
        r.grow(FreePlacement.GAP,FreePlacement.GAP);
        return obstacles.stream().noneMatch(r::intersects);
    }

    // A displaced card may have three distinct seats. Keep all of them free
    // for a restart, a monitor reconnect or the removal of an icon.
    static List<Rectangle> reserved(Board.Item item){
        List<Rectangle> frames=new ArrayList<>(3);
        frames.add(item.frame());
        Rectangle screen=item.screenFrame(),preferred=item.preferredFrame();
        if(!frames.contains(screen))frames.add(screen);
        if(!frames.contains(preferred))frames.add(preferred);
        return frames;
    }
    private static List<Rectangle> neighbours(Collection<Board.Item> items,Board.Item except){
        List<Rectangle> frames=new ArrayList<>();
        for(var item:items)if(item!=except)frames.addAll(reserved(item));
        return frames;
    }

    static void setLocked(Board.Item item,boolean locked,List<Rectangle> screens){
        // An explicit lock pins the visible position, including an Explorer
        // correction, but it must never save a temporary monitor fallback.
        Rectangle preferred=item.preferredFrame(),visible=item.frame();
        if(locked&&!item.locked&&!visible.equals(preferred)&&item.screenFrame().equals(preferred)
                &&fits(preferred,screens)&&fits(visible,screens))item.place(visible.getLocation());
        item.locked=locked;
    }

    private static void reserveTemporary(Board.Item item,Collection<Rectangle> blocked){
        Rectangle home=item.preferredFrame();
        Rectangle base=item.screenFrame(),visible=item.frame();
        if(!base.equals(home))blocked.add(base);
        if(!visible.equals(base))blocked.add(visible);
    }

    /** Cards that grew may cover others. Every card that still has its place
     * keeps it, locked ones first and grown ones last. The others take the
     * nearest free place, and that becomes their own. Two cards that did not
     * grow stay as they are, whatever lies between them. Runs once. A card of
     * a screen that is not connected waits for its screen. */
    static Set<Board.Item> spread(List<Board.Item> items,List<Rectangle> screens,Set<String> kinds){
        for(var item:items)if(!reachable(item,screens))item.grew=kinds.contains(item.kind);
        return seat(items.stream().filter(item->reachable(item,screens)).toList(),List.of(),item->kinds.contains(item.kind),screens);
    }
    /** The same for the cards whose screen is back. Only they can move. A card that was placed or added
     * since then does not. True when a card has waited, so the desk has to be saved. */
    static boolean settle(List<Board.Item> items,List<Rectangle> screens){
        var back=items.stream().filter(item->item.grew!=null&&reachable(item,screens)).toList();
        if(back.isEmpty())return false;
        var grown=Set.copyOf(back.stream().filter(item->item.grew).toList());
        seat(back,items.stream().filter(item->!back.contains(item)).toList(),grown::contains,screens);
        for(var item:back)item.grew=null;
        return true;
    }
    private static boolean reachable(Board.Item item,List<Rectangle> screens){
        Rectangle home=item.preferredFrame();
        return screens.stream().anyMatch(s->s.contains(home.x,home.y));
    }
    private static Set<Board.Item> seat(List<Board.Item> items,List<Board.Item> fixed,Predicate<Board.Item> grown,List<Rectangle> screens){
        List<Board.Item> order=new ArrayList<>(items);
        order.sort(Comparator.comparing((Board.Item item)->!item.locked).thenComparing(grown::test));
        List<Board.Item> seated=new ArrayList<>(fixed);
        List<Board.Item> homeless=new ArrayList<>();
        Set<Board.Item> moved=new LinkedHashSet<>();
        for(var item:order){
            Rectangle home=item.preferredFrame();
            boolean free=seated.stream().noneMatch(other->(grown.test(item)||grown.test(other))&&home.intersects(other.preferredFrame()));
            if(free&&(!grown.test(item)||fits(home,screens)))seated.add(item);
            else homeless.add(item);
        }
        List<Rectangle> taken=new ArrayList<>(seated.stream().map(Board.Item::preferredFrame).toList());
        for(var item:homeless){
            Point home=item.preferredFrame().getLocation(),best=null;
            for(Rectangle area:screens){
                Point p=new FreePlacement(area,item.size(),taken,List.of()).nearest(home);
                // Its own screen comes before a nearer place on another one.
                if(p!=null&&area.contains(home)){best=p;break;}
                if(p!=null&&(best==null||p.distanceSq(home)<best.distanceSq(home)))best=p;
            }
            if(best==null)continue;
            item.place(best);taken.add(item.preferredFrame());moved.add(item);
        }
        return moved;
    }

    /** Restore saved homes together. Old layouts may have overlaps or gaps
     * smaller than today's minimum. Only another card's temporary position
     * can block a return, never its already saved home. */
    static Set<Board.Item> fitScreens(List<Board.Item> items,List<Rectangle> screens){
        Set<Board.Item> returning=new LinkedHashSet<>();
        Queue<Rectangle> blocked=new ArrayDeque<>();
        for(var item:items){
            Rectangle home=item.preferredFrame();
            boolean visible=fits(item.frame(),screens);
            if((!visible||!item.screenFrame().equals(home))&&fits(home,screens))returning.add(item);
            else if(visible)reserveTemporary(item,blocked);
        }
        while(!blocked.isEmpty()&&!returning.isEmpty()){
            Rectangle area=blocked.remove();
            area.grow(FreePlacement.GAP,FreePlacement.GAP);
            for(var it=returning.iterator();it.hasNext();){
                var item=it.next();
                if(!area.intersects(item.preferredFrame()))continue;
                it.remove();
                if(fits(item.frame(),screens))reserveTemporary(item,blocked);
            }
        }
        Set<Board.Item> fixed=new LinkedHashSet<>();
        List<Board.Item> outside=new ArrayList<>();
        for(var item:items){
            if(returning.contains(item))item.fitScreen(item.preferredFrame().getLocation());
            if(fits(item.frame(),screens))fixed.add(item);
            else outside.add(item);
        }
        for(var item:outside){
            Point home=item.preferredFrame().getLocation(),best=null;
            List<Rectangle> occupied=neighbours(fixed,item);
            for(var other:outside)if(item!=other&&!fixed.contains(other)&&fits(other.screenFrame(),screens))
                occupied.add(other.screenFrame());
            for(Rectangle area:screens){
                Point p=new FreePlacement(area,item.size(),occupied,List.of()).nearest(home);
                if(p!=null&&(best==null||p.distanceSq(home)<best.distanceSq(home)))best=p;
            }
            if(best!=null){
                item.fitScreen(best);
                fixed.add(item);
            }
        }
        return fixed;
    }

    /** Only a real intersection can initiate an optional displacement. The
     * 16-unit clearance applies to the destination, not the trigger. Reserve
     * every other card before solving one, including other affected cards. */
    static Set<Board.Item> adjustIcons(List<Board.Item> items,List<Rectangle> screens,
                                      List<Rectangle> raw,boolean enabled){
        List<Rectangle> padded=enabled?DesktopIcons.protectedAreas(raw):List.of();
        Set<Board.Item> changed=new LinkedHashSet<>();
        for(var item:items){
            if(item.locked||!fits(item.frame(),screens))continue;
            Rectangle current=item.frame(),base=item.screenFrame();
            boolean displaced=!current.equals(base);
            boolean hit=enabled&&raw.stream().anyMatch(current::intersects);
            if(!displaced&&!hit)continue;
            if(displaced&&fits(base,screens)&&clear(base,padded)){
                List<Rectangle> blocked=new ArrayList<>();
                if(base.equals(item.preferredFrame())){
                    for(var other:items)if(other!=item)reserveTemporary(other,blocked);
                }else blocked=neighbours(items,item);
                if(clear(base,blocked))item.avoidIcon(base.getLocation());
            }
            if(hit&&current.equals(item.frame())){
                List<Rectangle> obstacles=neighbours(items,item);
                obstacles.addAll(padded);
                for(Rectangle area:screens)if(area.contains(current)){
                    Point p=new FreePlacement(area,current.getSize(),obstacles,List.of()).nearest(current.getLocation());
                    if(p!=null)item.avoidIcon(p);
                    break;
                }
            }
            if(!current.equals(item.frame()))changed.add(item);
        }
        return changed;
    }

    /** The drag preview uses the visible frames. Undo also needs the preferred
     * origins from before the gesture, even when a card was displaced. */
    static final class Move {
        private record Origin(Point preferred,Point screen,Point visible,Boolean grew){}
        private final Map<Board.Item,Origin> origins=new LinkedHashMap<>();
        Move(Collection<Board.Item> items){
            for(var item:items)origins.put(item,new Origin(item.preferredFrame().getLocation(),
                item.screenFrame().getLocation(),item.frame().getLocation(),item.grew));
        }
        Point translated(Board.Item item,int dx,int dy){
            Point p=new Point(origins.get(item).visible);
            p.translate(dx,dy);
            return p;
        }
        boolean commit(int dx,int dy){
            if((dx==0&&dy==0)||origins.keySet().stream().anyMatch(item->item.locked))return false;
            for(var item:origins.keySet())item.place(translated(item,dx,dy));
            return true;
        }
        boolean undo(Collection<Board.Item> items){
            List<Rectangle> occupied=new ArrayList<>();
            for(var item:items)if(!origins.containsKey(item))occupied.addAll(reserved(item));
            // Validate the entire group before writing even one preferred coordinate.
            for(var item:origins.keySet()){
                if(item.locked||!items.contains(item))return false;
                Origin p=origins.get(item);
                var seats=List.of(new Rectangle(p.preferred,item.size()),new Rectangle(p.screen,item.size()),
                                  new Rectangle(p.visible,item.size()));
                for(Rectangle seat:seats)if(!clear(seat,occupied))return false;
                occupied.addAll(seats);
            }
            origins.forEach((item,p)->{
                item.place(p.preferred);item.grew=p.grew;
                item.fitScreen(p.screen);
                item.avoidIcon(p.visible);
            });
            return true;
        }
    }
}
