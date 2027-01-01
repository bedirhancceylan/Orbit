package orbit;

import java.awt.Dimension;
import java.awt.Point;
import java.awt.Rectangle;
import java.util.*;
import java.util.List;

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

    /** Retry when the original screen or enough free space becomes available.
     * True when there is something new to save. */
    static boolean seat(Board board,List<Rectangle> screens){
        Set<Board.Item> grown=board.grown();
        if(grown.isEmpty()||screens.isEmpty())return false;
        Dimension before=board.before();
        Set<Board.Item> later=new LinkedHashSet<>();
        for(var item:grown)if(!fits(new Rectangle(item.preferredFrame().getLocation(),before),screens))later.add(item);
        grown.removeAll(later);
        var moved=spread(board.items.stream().filter(item->Cards.list.contains(item.kind)).toList(),screens,grown,later);
        // place() already cleared the wait flag on moved cards.
        return board.sized(later)||!moved.isEmpty();
    }

    /** Cards that grew may cover others. Every card that still has its place
     * keeps it, locked ones first and grown ones last. The others take the
     * nearest free place, and that becomes their own. Two cards that did not
     * grow stay as they are, whatever lies between them. */
    static Set<Board.Item> spread(List<Board.Item> items,List<Rectangle> screens,Set<Board.Item> grew){
        return spread(items,screens,grew,new LinkedHashSet<>());
    }
    private static Set<Board.Item> spread(List<Board.Item> items,List<Rectangle> screens,Set<Board.Item> grew,
                                         Set<Board.Item> later){
        List<Board.Item> order=new ArrayList<>(items);
        order.sort(Comparator.comparing((Board.Item item)->!item.locked).thenComparing(grew::contains));
        List<Board.Item> seated=new ArrayList<>();
        List<Board.Item> homeless=new ArrayList<>();
        Set<Board.Item> moved=new LinkedHashSet<>();
        // A locked card never makes room for a temporary seat. The card in
        // that seat gives it up, and fitScreens finds it another one.
        for(var pinned:items)if(pinned.locked&&grew.contains(pinned)&&fits(pinned.preferredFrame(),screens))
            for(var other:items)if(!grew.contains(other)){
                List<Rectangle> seats=new ArrayList<>();reserveTemporary(other,seats);
                if(seats.stream().anyMatch(pinned.preferredFrame()::intersects))other.fitScreen(other.preferredFrame().getLocation());
            }
        // While a card waited, a monitor fallback or an icon correction may
        // have taken its old place or the nearest free one.
        List<Rectangle> taken=new ArrayList<>();
        for(var item:items)if(!grew.contains(item))reserveTemporary(item,taken);
        for(var item:order){
            Rectangle home=item.preferredFrame();
            // A card of a screen that is not connected waits for its screen.
            boolean known=screens.stream().anyMatch(s->s.contains(home.x,home.y));
            if(!known)continue;
            boolean grown=grew.contains(item);
            boolean available=!grown||fits(home,screens)&&taken.stream().noneMatch(home::intersects);
            if(available&&seated.stream().noneMatch(other->(grown||grew.contains(other))&&home.intersects(other.preferredFrame())))seated.add(item);
            else homeless.add(item);
        }
        for(var item:seated)taken.add(item.preferredFrame());
        for(var item:homeless){
            Point home=item.preferredFrame().getLocation(),best=null;
            for(Rectangle area:screens){
                Point p=new FreePlacement(area,item.size(),taken,List.of()).nearest(home);
                // Its own screen comes before a nearer place on another one.
                if(p!=null&&area.contains(home)){best=p;break;}
                if(p!=null&&(best==null||p.distanceSq(home)<best.distanceSq(home)))best=p;
            }
            if(best==null){item.fitScreen(home);later.add(item);continue;}
            item.place(best);taken.add(item.preferredFrame());moved.add(item);
        }
        return moved;
    }

    // A waiting card on a missing screen can still use a temporary seat.
    // On a full screen its saved frame may fit but overlap another card.
    private static boolean waitingForRoom(Board.Item item,List<Rectangle> screens){
        return item.waits&&fits(item.preferredFrame(),screens);
    }

    /** Restore saved homes together. Old layouts may have overlaps or gaps
     * smaller than today's minimum. Only another card's temporary position
     * can block a return, never its already saved home. */
    static Set<Board.Item> fitScreens(List<Board.Item> items,List<Rectangle> screens){
        items=items.stream().filter(item->!waitingForRoom(item,screens)).toList();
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
            if(item.locked||waitingForRoom(item,screens)||!fits(item.frame(),screens))continue;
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
        private record Origin(Point preferred,Point screen,Point visible,boolean waits){}
        private final Map<Board.Item,Origin> origins=new LinkedHashMap<>();
        Move(Collection<Board.Item> items){
            for(var item:items)origins.put(item,new Origin(item.preferredFrame().getLocation(),
                item.screenFrame().getLocation(),item.frame().getLocation(),item.waits));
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
                item.place(p.preferred);item.waits=p.waits;
                item.fitScreen(p.screen);
                item.avoidIcon(p.visible);
            });
            return true;
        }
    }
}
