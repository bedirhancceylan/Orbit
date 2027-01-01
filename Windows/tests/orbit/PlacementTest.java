package orbit;

import java.awt.Point;
import java.awt.Rectangle;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.*;
import static orbit.DesktopIcons.Stability.Result.*;

/** Synthetic Explorer data only. No desktop access, sleeping or real user profile. */
public final class PlacementTest {
    private static final List<Rectangle> SCREEN=List.of(new Rectangle(0,0,2400,1400));
    private static final Rectangle ON_CARD=new Rectangle(345,320,60,60);
    private static final Rectangle FREE=new Rectangle(820,920,60,60);
    private static final long SECOND=1_000_000_000L;

    private static void equal(Object expected,Object actual){
        if(!Objects.equals(expected,actual))throw new AssertionError("Expected "+expected+", got "+actual);
    }
    private static void check(boolean value,String message){
        if(!value)throw new AssertionError(message);
    }
    private static Board.Item timer(int x,int y){
        return new Board.Item("timer",new Point(x,y));
    }
    private static List<Rectangle> frames(List<Board.Item> items){
        return items.stream().map(Board.Item::frame).toList();
    }
    private static void unchanged(Board board,List<Rectangle> before,List<Rectangle> icons){
        equal(Set.of(),DesktopLayout.adjustIcons(board.items,SCREEN,icons,board.autoShift));
        equal(before,frames(board.items));
    }

    private static Rectangle card(int x,int y,WidgetSize size){return new Rectangle(new Point(x,y),size.size());}
    /** Edges, the usual distance, a kept distance and the edge of the screen. */
    private static void alignment(){
        var area=new Rectangle(0,0,1600,1000);
        var fixed=card(400,300,WidgetSize.WIDE);
        equal(new Point(400,480),CardAlignment.align(card(406,487,WidgetSize.WIDE),List.of(fixed),area).origin());
        equal(new Point(732,300),CardAlignment.align(card(737,294,WidgetSize.WIDE),List.of(fixed),area).origin());
        equal(new Point(68,300),CardAlignment.align(card(60,307,WidgetSize.WIDE),List.of(fixed),area).origin());
        equal(new Point(732,300),CardAlignment.align(card(735,305,WidgetSize.SQUARE),List.of(fixed),area).origin());
        var loose=CardAlignment.align(card(900,700,WidgetSize.WIDE),List.of(fixed),area);
        equal(new Point(900,700),loose.origin());check(loose.guides().isEmpty(),"No line without a neighbour");
        var second=card(750,300,WidgetSize.WIDE);
        var third=CardAlignment.align(card(1106,303,WidgetSize.WIDE),List.of(fixed,second),area);
        equal(new Point(1100,300),third.origin());
        check(third.guides().stream().anyMatch(g->g.distance()&&g.x2()-g.x1()==30),"Equal distance");
        equal(new Point(12,820),CardAlignment.align(card(7,824,WidgetSize.WIDE),List.of(),area).origin());
        var random=new Random(42);
        for(int i=0;i<3000;i++){
            var cards=new ArrayList<Rectangle>();
            for(int n=0;n<5;n++)cards.add(card(random.nextInt(1280),random.nextInt(680),random.nextBoolean()?WidgetSize.WIDE:WidgetSize.SQUARE));
            var map=new FreePlacement(area,WidgetSize.WIDE.size(),cards,List.of());
            Point free=map.nearest(new Point(random.nextInt(1280),random.nextInt(830)));
            if(free==null)continue;
            var result=CardAlignment.place(map,free,WidgetSize.WIDE.size(),cards,area);
            var frame=new Rectangle(result.origin(),WidgetSize.WIDE.size());
            check(area.contains(frame)&&cards.stream().noneMatch(c->c.intersects(frame)),"Aligned onto another card "+frame);
            check(Math.abs(result.origin().x-free.x)<=CardAlignment.REACH&&Math.abs(result.origin().y-free.y)<=CardAlignment.REACH,"Pulled too far");
        }
    }
    /** A profile from the time of smaller cards opens without overlaps, and
     * every card, its content and its order are still there. */
    private static void olderSizes(Path home)throws Exception{
        try(Board board=new Board(home)){
            for(int i=0;i<12;i++){
                var item=new Board.Item(i%3==0?"timer":i%3==1?"stopwatch":"calendar",new Point(20+190*(i%6),20+190*(i/6)));
                item.compact=i%2==0;item.locked=i==4;
                item.content.setProperty("time.label","Card "+i);
                board.items.add(item);
            }
            var ids=board.items.stream().map(i->i.id).toList();
            var pinned=board.items.get(4).frame();
            Properties old=board.snapshot();
            old.remove("cards");board.save(old);
            check(!DesktopLayout.spread(board.items,SCREEN,Set.copyOf(board.items)).isEmpty(),"Nothing moved");
            equal(pinned,board.items.get(4).preferredFrame());
            equal(Set.copyOf(board.items),DesktopLayout.fitScreens(board.items,SCREEN));
            var settled=frames(board.items);
            equal(Set.of(),DesktopLayout.spread(board.items,SCREEN,Set.copyOf(board.items)));
            equal(settled,frames(board.items));
            var frames=frames(board.items);
            for(int a=0;a<frames.size();a++){
                check(WidgetSize.WIDTH==frames.get(a).width&&(frames.get(a).height==168||frames.get(a).height==320),"Old size "+frames.get(a));
                check(SCREEN.get(0).contains(frames.get(a)),"Outside the screen");
                for(int b=0;b<a;b++)check(!frames.get(a).intersects(frames.get(b)),"Overlap "+a+" "+b);
            }
            equal(ids,board.items.stream().map(i->i.id).toList());
            for(int i=0;i<12;i++)equal("Card "+i,board.items.get(i).content.getProperty("time.label"));
            check(board.items.get(4).locked,"Lost lock");
        }
        try(Board board=new Board(home)){
            check(board.grown().equals(Set.copyOf(board.items))&&!board.snapshot().containsKey("cards"),"An older workspace asks for the change");
            check(DesktopLayout.seat(board,SCREEN),"Something new to save");board.save(board.snapshot());
        }
        try(Board board=new Board(home)){check(board.grown().isEmpty(),"The change runs once");}
    }
    private static Board.Item item(String kind,int x,int y){return new Board.Item(kind,new Point(x,y));}
    /** The study card got a second row. It looks for a place itself, and every other card stays where it was put. */
    private static void tallerStudyCard(Path home)throws Exception{
        try(Board board=new Board(home)){
            board.items.addAll(List.of(item("rhythm",24,24),item("timer",24,204),item("note",368,24),item("timer",400,30),item("rhythm",1056,24)));
            Properties old=board.snapshot();old.remove("taller");board.save(old);
        }
        List<Rectangle> settled;
        try(Board board=new Board(home)){
            equal(Set.of(board.items.get(0),board.items.get(4)),board.grown());
            var before=frames(board.items);
            check(DesktopLayout.seat(board,SCREEN),"Something new to save");
            settled=frames(board.items);
            for(int i=1;i<5;i++)equal(before.get(i),settled.get(i));
            var place=settled.get(0);
            check(!place.equals(before.get(0))&&SCREEN.get(0).contains(place)&&board.items.stream().skip(1).noneMatch(other->other.preferredFrame().intersects(place)),"Its own free place "+place);
            board.save(board.snapshot());
            // The build before this one moves every card that does not find exactly this number.
            equal("320",board.snapshot().getProperty("cards"));
        }
        try(Board board=new Board(home)){
            check(board.grown().isEmpty()&&!DesktopLayout.seat(board,SCREEN),"Once for the taller card too");
            // Back in the build before, which knows nothing of this, and then here again.
            Properties old=board.snapshot();old.remove("taller");board.save(old);
        }
        try(Board board=new Board(home)){DesktopLayout.seat(board,SCREEN);equal(settled,frames(board.items));}
        // One that is locked keeps its place, and the card below it makes room.
        var pinned=item("rhythm",24,24);pinned.locked=true;var below=item("timer",24,204);
        equal(Set.of(below),DesktopLayout.spread(List.of(below,pinned),SCREEN,Set.of(pinned)));
        check(pinned.preferredFrame().getLocation().equals(new Point(24,24))&&!pinned.preferredFrame().intersects(below.preferredFrame()),"Locked in its place");
        studyCardOnFullScreen(home.resolveSibling("full"));
        lockedCardUnderTemporarySeat();
        // On a screen that is away at the first start it waits, over a restart too, and is looked at once.
        var side=new Rectangle(2400,0,1600,900);var both=List.of(SCREEN.get(0),side);
        Path away=home.resolveSibling("neighbours");
        try(Board board=new Board(away)){
            board.items.addAll(List.of(item("rhythm",2424,24),item("timer",2424,204),item("note",2768,24),item("timer",2800,30),item("timer",24,24)));
            Properties old=board.snapshot();old.remove("taller");board.save(old);
        }
        try(Board board=new Board(away)){
            var before=frames(board.items);
            check(DesktopLayout.seat(board,SCREEN)&&!DesktopLayout.seat(board,SCREEN),"Nothing to look at while the screen is away");
            board.save(board.snapshot());equal(before,frames(board.items));
            equal(Set.copyOf(board.items),DesktopLayout.fitScreens(board.items,SCREEN));
            var study=board.items.get(0);
            check(study.waits&&SCREEN.get(0).contains(study.frame()),"Still accessible on a temporary screen");
            equal(before.get(0),study.preferredFrame());
        }
        try(Board board=new Board(away)){
            var before=board.items.stream().map(Board.Item::preferredFrame).toList();
            check(board.items.get(0).waits&&DesktopLayout.seat(board,both),"The screen is back");
            for(int i=1;i<5;i++)equal(before.get(i),board.items.get(i).preferredFrame());
            var place=board.items.get(0).preferredFrame();
            check(!place.equals(before.get(0))&&side.contains(place)&&board.items.stream().skip(1).noneMatch(other->other.preferredFrame().intersects(place)),"Its own free place on its screen "+place);
            check(!DesktopLayout.seat(board,both)&&!board.snapshot().containsKey("waiting"),"Only once");
        }
        // What the person placed since then stays. A move that is taken back does not count as a choice.
        try(Board board=new Board(away)){
            var taller=board.items.get(0);taller.waits=true;
            var drag=new DesktopLayout.Move(List.of(taller));drag.commit(-2000,0);check(!taller.waits,"A drag is a choice");
            drag.undo(List.of(taller));check(taller.waits,"Taken back it waits again");
            var at=new Point(taller.preferredFrame().getLocation());taller.place(at);
            check(board.grown().isEmpty()&&!DesktopLayout.seat(board,both),"Nothing waits");equal(at,taller.preferredFrame().getLocation());
        }
        // At the lower edge of the screen it moves up by itself.
        int bottom=SCREEN.get(0).y+SCREEN.get(0).height-168;var edge=item("rhythm",24,bottom);
        equal(Set.of(edge),DesktopLayout.spread(List.of(edge),SCREEN,Set.of(edge)));
        check(SCREEN.get(0).contains(edge.preferredFrame())&&edge.preferredFrame().x==24,"Still in its column "+edge.preferredFrame());
    }

    /** A temporary seat is nobody's own. The card in it makes room for a locked one that has grown. */
    private static void lockedCardUnderTemporarySeat(){
        for(boolean away:new boolean[]{true,false}){
            var pinned=item("rhythm",24,24);pinned.locked=true;
            // One card waits for its screen, the other one was moved off a desktop icon.
            var guest=item("timer",away?2424:400,24);var home=guest.preferredFrame();var seat=new Point(24,204);
            if(away)guest.fitScreen(seat);else guest.avoidIcon(seat);
            check(guest.frame().intersects(pinned.preferredFrame()),"The seat lies under the grown card");
            var both=List.of(guest,pinned);
            equal(Set.of(),DesktopLayout.spread(both,SCREEN,Set.of(pinned)));
            equal(new Point(24,24),pinned.preferredFrame().getLocation());
            equal(Set.of(guest,pinned),DesktopLayout.fitScreens(both,SCREEN));
            equal(pinned.preferredFrame(),pinned.frame());equal(home,guest.preferredFrame());
            check(DesktopLayout.clear(guest.frame(),List.of(pinned.frame())),"Both are free "+guest.frame());
        }
    }

    /** Both frames fit individually, but the timer leaves no free square on this screen. */
    private static void studyCardOnFullScreen(Path full)throws Exception{
        var small=List.of(new Rectangle(0,0,800,600));
        var wide=List.of(new Rectangle(0,0,886,600));
        var original=List.of(card(240,36,WidgetSize.SQUARE),card(240,216,WidgetSize.WIDE));
        try(Board board=new Board(full)){
            board.items.addAll(List.of(item("rhythm",240,36),timer(240,216)));
            Properties old=board.snapshot();old.remove("taller");board.save(old);
        }
        try(Board board=new Board(full)){
            var study=board.items.get(0);var timer=board.items.get(1);
            equal(140,study.frame().intersection(timer.frame()).height);
            check(DesktopLayout.seat(board,small),"Record the blocked migration");
            equal(Set.of(study),board.grown());
            equal(study.id.toString(),board.snapshot().getProperty("waiting"));
            equal(Set.of(timer),DesktopLayout.fitScreens(board.items,small));
            check(!DesktopLayout.seat(board,small),"No repeated save while full");
            equal(original,frames(board.items));
            board.save(board.snapshot());
        }
        try(Board board=new Board(full)){
            var study=board.items.get(0);var timer=board.items.get(1);
            check(study.waits&&!DesktopLayout.seat(board,small),"Still waiting after restart");
            equal(Set.of(timer),DesktopLayout.fitScreens(board.items,small));
            check(new DesktopLayout.Move(List.of(timer)).commit(0,184),"Move the timer down");
            check(DesktopLayout.seat(board,small),"The original seat is free without resizing");
            equal(Set.of(study,timer),DesktopLayout.fitScreens(board.items,small));
            equal(original.get(0),study.frame());
            check(!study.waits&&DesktopLayout.clear(study.frame(),List.of(timer.frame())),"Room after the move");
        }
        try(Board board=new Board(full)){
            var study=board.items.get(0);var timer=board.items.get(1);
            var detached=timer(240,-200);board.items.add(detached);
            equal(Set.of(timer,detached),DesktopLayout.fitScreens(board.items,small));
            check(detached.frame().intersects(study.preferredFrame()),"Temporary seat covers the waiting card");
            board.items.remove(timer);
            check(DesktopLayout.seat(board,small),"Room after removal");
            equal(Set.of(study,detached),DesktopLayout.fitScreens(board.items,small));
            check(DesktopLayout.clear(study.frame(),List.of(detached.frame())),"Keep the temporary seat clear");
        }
        try(Board board=new Board(full)){
            var study=board.items.get(0);var timer=board.items.get(1);
            // A locked study card keeps its seat. The displaced timer now has to wait.
            study.locked=true;
            var shortScreen=List.of(new Rectangle(0,0,800,500));
            check(DesktopLayout.seat(board,shortScreen),"Track the displaced card");
            equal(Set.of(timer),board.grown());
            equal(Set.of(study),DesktopLayout.fitScreens(board.items,shortScreen));
            check(!DesktopLayout.seat(board,shortScreen)&&DesktopLayout.seat(board,small),"Room below the lock");
            equal(Set.of(study,timer),DesktopLayout.fitScreens(board.items,small));
            equal(original.get(0),study.frame());
            check(study.locked&&!timer.waits&&DesktopLayout.clear(study.frame(),List.of(timer.frame())),"Lock retained");
        }
        try(Board board=new Board(full)){
            var study=board.items.get(0);var timer=board.items.get(1);
            check(DesktopLayout.seat(board,wide),"The wider screen has room");
            equal(Set.of(study,timer),DesktopLayout.fitScreens(board.items,wide));
            equal(original.get(1),timer.frame());
            equal(card(566,36,WidgetSize.SQUARE),study.frame());
            check(wide.get(0).contains(study.frame())&&DesktopLayout.clear(study.frame(),List.of(timer.frame())),"Full clearance");
            check(!board.snapshot().containsKey("waiting")&&!DesktopLayout.seat(board,wide),"Settled once");
            board.save(board.snapshot());
        }
        try(Board board=new Board(full)){
            check(board.grown().isEmpty()&&!DesktopLayout.seat(board,wide),"No migration after restart");
            equal(List.of(card(566,36,WidgetSize.SQUARE),original.get(1)),frames(board.items));
        }
    }

    /** The study card stands on a second screen that is away while the new version starts for the first time. */
    private static void tallerOnAnotherScreen(Path home)throws Exception{
        var both=List.of(SCREEN.get(0),new Rectangle(SCREEN.get(0).x+SCREEN.get(0).width,0,1920,1040));
        int x=both.get(1).x+40;Point first=new Point(x,24);
        try(Board board=new Board(home)){
            // A second one is low on a screen that has fewer lines for now.
            board.items.addAll(List.of(item("rhythm",x,24),item("timer",x,204),item("rhythm",24,SCREEN.get(0).y+SCREEN.get(0).height-168)));
            Properties old=board.snapshot();old.remove("taller");board.save(old);
        }
        var small=List.of(new Rectangle(SCREEN.get(0).x,SCREEN.get(0).y,SCREEN.get(0).width,SCREEN.get(0).height-100));
        try(Board board=new Board(home)){
            var before=frames(board.items);
            check(DesktopLayout.seat(board,small)&&!DesktopLayout.seat(board,small),"It is noted once");
            equal(before,frames(board.items));equal(Set.of(board.items.get(0),board.items.get(2)),board.grown());
            board.save(board.snapshot());
        }
        try(Board board=new Board(home)){
            var timer=board.items.get(1).preferredFrame();
            check(DesktopLayout.seat(board,both),"Both screens are back");
            equal(timer,board.items.get(1).preferredFrame());
            var place=board.items.get(0).preferredFrame();
            check(!place.getLocation().equals(first)&&both.get(1).contains(place)&&!place.intersects(timer),"Room on its own screen "+place);
            check(SCREEN.get(0).contains(board.items.get(2).preferredFrame()),"Inside of the whole screen");
            check(board.grown().isEmpty()&&!DesktopLayout.seat(board,both),"Nothing waits any more");
            board.save(board.snapshot());
        }
        try(Board board=new Board(home)){check(board.grown().isEmpty(),"Also after a new start");}
    }

    private static void defaultLayout(Path home)throws Exception{
        try(Board board=new Board(home)){
            check(board.protectIcons&&!board.autoShift,"Default placement settings");
            for(int i=0;i<10;i++){
                var item=timer(50+450*(i%5),80+355*(i/5));
                item.locked=i%2==0;
                board.items.add(item);
            }
            var live=new TimeModel("timer",board.items.get(0).content,new TimeHistory(null));
            live.toggle(100);
            var data=board.snapshot();
            var ids=board.items.stream().map(i->i.id).toList();
            var before=frames(board.items);
            for(int i=0;i<100;i++)unchanged(board,before,List.of(new Rectangle(50+21*i,80+4*i,60,60)));
            for(Rectangle frame:before)unchanged(board,before,List.of(frame));
            for(int i=0;i<12;i++)unchanged(board,before,List.of(new Rectangle(420,10+55*i,60,60)));
            List<Rectangle> batch=new ArrayList<>();
            for(int i=0;i<50;i++)batch.add(new Rectangle(60+200*(i%10),75+120*(i/10),80,75));
            unchanged(board,before,batch);
            Collections.reverse(batch);
            unchanged(board,before,batch);
            unchanged(board,before,List.of());
            equal(data,board.snapshot());
            equal(ids,board.items.stream().map(i->i.id).toList());
            check(live.running()&&live.elapsed(10100)==10000,"Placement affected running timer");

            // Schema 1 from a release without an automatic shift preference.
            data.remove("autoShift");
            board.save(data);
        }
        try(Board restored=new Board(home)){
            check(restored.protectIcons&&!restored.autoShift,"Legacy workspace opted in");
            equal(10,restored.items.size());
            for(int i=0;i<10;i++)equal(new Point(50+450*(i%5),80+355*(i/5)),restored.items.get(i).frame().getLocation());
            equal("running",restored.items.get(0).content.getProperty("time.state"));
        }
    }

    private static void optIn(Path home,Path second)throws Exception{
        var card=timer(345,320);
        var other=timer(745,320);
        var locked=timer(345,85);
        locked.locked=true;
        card.content.setProperty("time.label","CS 300");
        List<Board.Item> items=List.of(card,other,locked);
        List<Rectangle> before=frames(items);
        try(Board board=new Board(home)){
            board.items.addAll(items);
            // Reproduces the old (345,320) -> (345,396) persistent drift.
            unchanged(board,before,List.of(ON_CARD));
            unchanged(board,before,List.of(locked.frame()));
            board.protectIcons=false;
            board.autoShift=true;
            var data=board.snapshot();
            equal(Set.of(),DesktopLayout.adjustIcons(items,SCREEN,List.of(new Rectangle(698,330,40,50)),true));
            equal(Set.of(),DesktopLayout.adjustIcons(items,SCREEN,List.of(locked.frame()),true));
            equal(Set.of(card),DesktopLayout.adjustIcons(items,SCREEN,List.of(ON_CARD,locked.frame()),true));
            equal(new Point(345,396),card.frame().getLocation());
            equal(before.get(1),other.frame());
            equal(before.get(2),locked.frame());
            equal(data,board.snapshot());
            equal(Set.of(),DesktopLayout.adjustIcons(items,SCREEN,List.of(locked.frame(),ON_CARD),true));
            equal(new Point(345,396),card.frame().getLocation());
            board.save(board.snapshot());
            equal(Set.of(card),DesktopLayout.adjustIcons(items,SCREEN,List.of(FREE),true));
            equal(before,frames(items));

            // One occupied destination cannot push another card. No space leaves
            // this widget accessible through its context menu instead of hiding it.
            equal(Set.of(),DesktopLayout.adjustIcons(items,SCREEN,SCREEN,true));
            equal(before,frames(items));
            DesktopLayout.adjustIcons(items,SCREEN,List.of(ON_CARD),true);
            DesktopLayout.adjustIcons(items,SCREEN,List.of(ON_CARD),false);
            equal(before,frames(items));
            equal(data,board.snapshot());
            equal(Set.of(card,other),DesktopLayout.adjustIcons(items,SCREEN,
                List.of(ON_CARD,new Rectangle(745,320,60,60)),true));
            check(DesktopLayout.clear(card.frame(),List.of(other.frame())),"Two corrections collided");
            equal(before.get(2),locked.frame());
            equal(Set.of(card,other),DesktopLayout.adjustIcons(items,SCREEN,List.of(),true));
            equal(before,frames(items));
        }
        try(Board profile=new Board(second)){
            check(!profile.autoShift&&profile.protectIcons,"Settings crossed profiles");
            profile.items.add(timer(1000,200));
            profile.save(profile.snapshot());
        }
        try(Board restored=new Board(home)){
            equal(before,frames(restored.items));
            equal(card.id,restored.items.get(0).id);
            equal("CS 300",restored.items.get(0).content.getProperty("time.label"));
            check(restored.autoShift&&!restored.protectIcons,"Independent options lost on restart");
        }
        try(Board profile=new Board(second)){
            equal(new Point(1000,200),profile.items.get(0).frame().getLocation());
        }
    }

    private static void stability()throws Exception{
        var gate=new DesktopIcons.Stability();
        var displays=List.of(new DesktopIcons.Display(SCREEN.get(0),1,1));
        var held=DesktopIcons.decode("345 320 405 380\r\nHELD\r\nEND\r\n",displays);
        check(held.mouseHeld(),"Explorer drag not identified");
        var normal=new DesktopIcons.Sample(List.of(ON_CARD,FREE),false);
        var reordered=new DesktopIcons.Sample(List.of(FREE,ON_CARD,ON_CARD),false);
        var partial=new DesktopIcons.Sample(List.of(ON_CARD),false);
        var empty=new DesktopIcons.Sample(List.of(),false);
        equal(normal,reordered);
        equal(CONFIRM,gate.observe(normal,0,0));
        equal(CONFIRM,gate.observe(normal,100,100));
        equal(IGNORE,gate.observe(held,SECOND,SECOND));
        equal(IGNORE,gate.observe(held,2*SECOND,2*SECOND));
        equal(CONFIRM,gate.observe(reordered,3*SECOND,3*SECOND));
        equal(IGNORE,gate.observe(null,4*SECOND,4*SECOND));
        equal(CONFIRM,gate.observe(normal,5*SECOND,5*SECOND));
        equal(IGNORE,gate.observe(normal,6*SECOND,13*SECOND));
        equal(CONFIRM,gate.observe(normal,14*SECOND,14*SECOND));
        equal(CHANGED,gate.observe(reordered,15*SECOND,15*SECOND));
        equal(SAME,gate.observe(normal,16*SECOND,16*SECOND));
        equal(CONFIRM,gate.observe(partial,17*SECOND,17*SECOND));
        equal(CONFIRM,gate.observe(partial,18*SECOND,18*SECOND));
        equal(SAME,gate.observe(normal,19*SECOND,19*SECOND));
        equal(CONFIRM,gate.observe(empty,20*SECOND,20*SECOND));
        equal(CONFIRM,gate.observe(empty,21*SECOND,21*SECOND));
        equal(CHANGED,gate.observe(empty,22*SECOND,22*SECOND));
        equal(SAME,gate.observe(empty,23*SECOND,23*SECOND));
        equal(CONFIRM,gate.observe(normal,24*SECOND,24*SECOND));
        equal(CONFIRM,gate.observe(normal,50*SECOND,50*SECOND)); // sleep
        gate.reset();
        equal(CONFIRM,gate.observe(normal,51*SECOND,51*SECOND));
        equal(CHANGED,gate.observe(normal,52*SECOND,52*SECOND));
        equal(CONFIRM,gate.observe(partial,53*SECOND,53*SECOND));
        gate.gestureEnded(55*SECOND);
        equal(IGNORE,gate.observe(partial,54*SECOND,56*SECOND)); // read started before the drop
        equal(CONFIRM,gate.observe(partial,57*SECOND,57*SECOND));
        equal(CONFIRM,gate.observe(partial,58*SECOND,58*SECOND));
        equal(CHANGED,gate.observe(partial,59*SECOND,59*SECOND));
    }

    private static void monitors(){
        var removed=new Rectangle(-1440,-150,1440,1000);
        var left=timer(-485,400);
        left.locked=true;
        var right=timer(50,410);
        var items=List.of(left,right);
        var before=frames(items);
        equal(Set.of(left,right),DesktopLayout.fitScreens(items,SCREEN));
        equal(before.get(1),right.frame());
        equal(before.get(0),left.preferredFrame());
        check(SCREEN.get(0).contains(left.frame()),"Detached monitor left widget unreachable");
        check(DesktopLayout.clear(left.frame(),List.of(right.frame())),"Fallback collided");
        var displaced=frames(items);
        DesktopLayout.fitScreens(items,SCREEN);
        equal(displaced,frames(items));
        DesktopLayout.fitScreens(items,List.of(removed,SCREEN.get(0)));
        equal(before,frames(items));
        var edge=timer(2010,1180);
        var smaller=List.of(new Rectangle(0,0,1920,1040));
        DesktopLayout.fitScreens(List.of(edge),smaller);
        equal(new Point(1600,872),edge.frame().getLocation());
        equal(new Point(2010,1180),edge.preferredFrame().getLocation());
        DesktopLayout.fitScreens(List.of(edge),SCREEN);
        equal(edge.preferredFrame(),edge.frame());
        var old=List.of(timer(75,100),timer(300,120));
        old.get(1).locked=true;
        var overlap=frames(old);
        DesktopLayout.fitScreens(old,SCREEN);
        equal(overlap,frames(old)); // an existing profile never rearranges itself on launch
        var icon=new Rectangle(90,115,60,60);
        equal(Set.of(old.get(0)),DesktopLayout.adjustIcons(old,SCREEN,List.of(icon),true));
        equal(Set.of(old.get(0)),DesktopLayout.adjustIcons(old,SCREEN,List.of(),false));
        equal(overlap,frames(old));

        // A reconnect is a return to the user's saved layout, not a new drop.
        var narrow=List.of(new Rectangle(0,0,1000,768));
        for(int x:List.of(480,680,980)){
            var legacy=List.of(timer(x,50),timer(x+225,70));
            legacy.get(1).locked=true;
            var original=frames(legacy);
            DesktopLayout.fitScreens(legacy,narrow);
            check(!original.equals(frames(legacy)),"Screen fallback not exercised");
            DesktopLayout.fitScreens(legacy,SCREEN);
            equal(original,frames(legacy));
        }

        // A card awaiting a different monitor must keep its visible seat.
        var waiting=timer(-600,100);
        var partial=timer(860,100);
        waiting.fitScreen(new Point(760,100));
        partial.fitScreen(new Point(390,100));
        var reconnect=List.of(waiting,partial);
        var temporary=frames(reconnect);
        DesktopLayout.fitScreens(reconnect,SCREEN);
        equal(temporary,frames(reconnect));
        DesktopLayout.fitScreens(reconnect,List.of(removed,SCREEN.get(0)));
        equal(waiting.preferredFrame(),waiting.frame());
        equal(partial.preferredFrame(),partial.frame());
    }

    private static void locks(Path profile)throws Exception{
        var a=timer(345,320);
        var b=timer(900,350);
        var pair=List.of(a,b);
        DesktopLayout.adjustIcons(pair,SCREEN,List.of(ON_CARD),true);
        var visible=frames(pair);
        var move=new DesktopLayout.Move(pair);
        DesktopLayout.setLocked(a,true,SCREEN);
        check(!move.commit(0,200),"A mid-drag lock allowed a partial group commit");
        DesktopLayout.adjustIcons(pair,SCREEN,List.of(),false);
        equal(visible,frames(pair));
        try(Board board=new Board(profile)){
            board.items.addAll(pair);
            board.save(board.snapshot());
        }
        try(Board board=new Board(profile)){
            check(board.items.get(0).locked,"Lost lock on relaunch");
            equal(visible,frames(board.items));
        }
        // Pinning a fallback must not overwrite the disconnected monitor.
        var detached=timer(-500,320);
        var original=detached.preferredFrame();
        DesktopLayout.fitScreens(List.of(detached),SCREEN);
        DesktopLayout.adjustIcons(List.of(detached),SCREEN,List.of(new Rectangle(0,320,60,60)),true);
        DesktopLayout.setLocked(detached,true,SCREEN);
        equal(original,detached.preferredFrame());
        DesktopLayout.fitScreens(List.of(detached),List.of(new Rectangle(-1440,0,1440,1000),SCREEN.get(0)));
        equal(original,detached.frame());
    }

    private static void moves(){
        var a=timer(345,320);
        var b=timer(900,350);
        var c=timer(1650,400);
        var group=List.of(a,b);
        var items=List.of(a,b,c);
        var home=frames(items);
        DesktopLayout.adjustIcons(items,SCREEN,List.of(ON_CARD),true);
        var shown=frames(items);
        var preview=new DesktopLayout.Move(group);
        equal(new Point(385,466),preview.translated(a,40,70));
        equal(new Point(940,420),preview.translated(b,40,70));
        equal(shown,frames(items)); // Esc discards the preview
        equal(home.get(0),a.preferredFrame());
        var move=new DesktopLayout.Move(group);
        check(move.commit(40,70),"Group move not committed");
        equal(new Point(385,466),a.preferredFrame().getLocation());
        equal(new Point(940,420),b.preferredFrame().getLocation());
        equal(home.get(2),c.frame());
        DesktopLayout.adjustIcons(items,SCREEN,List.of(FREE),true);
        equal(a.frame(),a.preferredFrame());
        DesktopLayout.adjustIcons(items,SCREEN,List.of(new Rectangle(940,420,60,60)),true);
        check(move.undo(items),"Automatic adjustment lost group undo");
        equal(shown,frames(items));
        equal(home.get(0),a.preferredFrame());
        DesktopLayout.adjustIcons(items,SCREEN,List.of(FREE),true);
        equal(home,frames(items));
        var single=new DesktopLayout.Move(List.of(a));
        single.commit(0,300);
        equal(home.get(1),b.frame());
        equal(home.get(2),c.frame());
        equal(new Point(345,620),a.preferredFrame().getLocation());
        check(single.undo(items),"Single-card undo failed");
        equal(home,frames(items));
    }

    private static void reservations(){
        var a=timer(345,320);
        var group=timer(900,320);
        DesktopLayout.adjustIcons(List.of(a,group),SCREEN,List.of(ON_CARD),true);
        equal(new Point(345,396),a.frame().getLocation());
        var move=new DesktopLayout.Move(List.of(group,a));
        check(move.commit(0,650),"Group move did not commit");
        var newcomer=timer(345,150);
        var items=List.of(a,group,newcomer);
        var before=frames(items);
        check(!move.undo(items),"Undo persisted an overlap at the displaced card's preferred position");
        equal(before,frames(items)); // rejection must be atomic, including the first group member
        equal(a.frame(),a.preferredFrame());
        equal(group.frame(),group.preferredFrame());
        newcomer.avoidIcon(new Point(1300,150));
        check(!move.undo(items),"Undo ignored the neighbour's preferred position");
        newcomer.place(new Point(1450,150));
        check(move.undo(items),"Undo stayed blocked after the conflicting position became free");
        equal(new Point(345,320),a.preferredFrame().getLocation());

        // The monitor fallback and the icon correction have different destinations.
        var detached=timer(-500,320);
        DesktopLayout.fitScreens(List.of(detached),SCREEN);
        var folder=new Rectangle(0,320,60,60);
        DesktopLayout.adjustIcons(List.of(detached),SCREEN,List.of(folder),true);
        equal(new Point(0,320),detached.screenFrame().getLocation());
        equal(new Point(0,396),detached.frame().getLocation());
        var taken=DesktopLayout.reserved(detached);
        equal(3,taken.size());
        var proposed=new Point(0,150);
        var nearest=new FreePlacement(SCREEN.get(0),detached.size(),taken,List.of()).nearest(proposed);
        equal(new Point(0,146),nearest);
        var fallback=timer(-950,150);
        DesktopLayout.fitScreens(List.of(detached,fallback),SCREEN);
        equal(nearest,fallback.frame().getLocation());
        var moved=new DesktopLayout.Move(List.of(detached));
        moved.commit(900,0);
        check(!moved.undo(List.of(detached,timer(0,150))),"Undo occupied another card's monitor fallback");
        check(moved.undo(List.of(detached,fallback)),"Valid fallback undo rejected");
        DesktopLayout.adjustIcons(List.of(detached,fallback),SCREEN,List.of(),true);
        equal(new Point(0,320),detached.frame().getLocation());
        equal(nearest,fallback.frame().getLocation());

        var first=timer(-600,320);
        var second=timer(0,320);
        second.avoidIcon(new Point(0,396));
        DesktopLayout.fitScreens(List.of(first,second),List.of(new Rectangle(0,0,1600,496)));
        equal(second.preferredFrame(),second.frame());
        equal(new Point(0,146),first.frame().getLocation());
    }


    public static void main(String[] args)throws Exception{
        stability();monitors();moves();reservations();alignment();
        Path root=Files.createTempDirectory("orbit-layout-");
        try{
            defaultLayout(root.resolve("legacy"));
            optIn(root.resolve("first"),root.resolve("second"));
            locks(root.resolve("locks"));
            olderSizes(root.resolve("sizes"));tallerStudyCard(root.resolve("taller"));tallerOnAnotherScreen(root.resolve("away"));
        }finally{
            try(var files=Files.walk(root)){
                for(Path path:files.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(path);
            }
        }
        System.out.println("Placement · 10 widgets, 100 moves, 50 files, Explorer stability, locks, screens, undo and profiles passed");
    }
}
