package orbit;

import java.awt.*;
import java.awt.event.*;
import java.nio.file.*;
import java.util.*;
import javax.swing.*;

/** Opt-in smoke test. New temporary profile, no Explorer scan or account. */
public final class DesktopSmoke {
    private static Orbit app;
    interface Step {void run() throws Exception;}
    /** One step on the event thread, then whatever it has started. */
    private static void step(Step step) throws Exception {
        EventQueue.invokeAndWait(()->{try{step.run();}catch(RuntimeException e){throw e;}catch(Exception e){throw new RuntimeException(e);}});
        for(int i=0;i<3;i++)EventQueue.invokeAndWait(()->{});
    }
    private static void check(boolean ok,String issue){if(!ok)throw new AssertionError(issue);}
    /** For what comes a moment later. A busy computer takes longer and a fault never gets there. */
    private static void until(java.util.function.BooleanSupplier there,java.util.function.Supplier<String> issue) throws Exception {
        boolean[] done={false};String[] now={""};
        for(long limit=System.nanoTime()+5_000_000_000L;!done[0]&&System.nanoTime()<limit;){
            step(()->{done[0]=there.getAsBoolean();if(!done[0])now[0]=issue.get();});if(!done[0])Thread.sleep(5);
        }
        check(done[0],now[0]);
    }
    /** A new card with its data and the window that carries it. */
    private static WindowsDesktop.Tile tile(String kind,String... data) throws Exception {
        var made=new WindowsDesktop.Tile[1];
        step(()->{
            var item=Ink.item(kind,WindowsDesktop.center(WindowsDesktop.screens().get(0)));
            for(int i=0;i<data.length;i+=2)item.content.setProperty(data[i],data[i+1]);
            app.board.items.add(item);made[0]=app.desktop.install(item);app.desktop.show(made[0]);made[0].window().requestFocus();
        });
        for(int i=0;i<50&&!made[0].window().isFocused();i++)Thread.sleep(20);
        return made[0];
    }
    /** Where the keyboard is, or will be as soon as the window is the active one. */
    private static Component keyboard(WindowsDesktop.Tile tile){
        return tile.window().isFocused()?KeyboardFocusManager.getCurrentKeyboardFocusManager().getFocusOwner():tile.window().getMostRecentFocusOwner();
    }
    /** The desktop answers a request for the keyboard a moment later. */
    private static void keyboard(WindowsDesktop.Tile tile,java.util.function.Predicate<Component> wanted,String issue) throws Exception {
        boolean[] there={false};String[] now={""};
        for(int i=0;i<100&&!there[0];i++){step(()->{var at=keyboard(tile);there[0]=at!=null&&wanted.test(at);now[0]=at==null?"nowhere":named(at);});if(!there[0])Thread.sleep(20);}
        check(there[0],issue+", the keyboard is at "+now[0]);
    }
    private static String named(Component part){return part instanceof JComponent c?c.getAccessibleContext().getAccessibleName():String.valueOf(part);}
    private static <T> java.util.List<T> all(Container root,Class<T> type){
        var found=new ArrayList<T>();
        for(var child:root.getComponents())if(child.isVisible()){if(type.isInstance(child))found.add(type.cast(child));if(child instanceof Container box)found.addAll(all(box,type));}
        return found;
    }
    private static JButton button(WindowsDesktop.Tile tile,String name){
        return all(tile.surface(),JButton.class).stream().filter(b->name.equals(b.getText())||name.equals(named(b))).findFirst().orElseThrow(()->new AssertionError("no "+name));
    }
    /** Presses the button of a row like the keyboard does, from the place where the keyboard is. */
    private static void press(WindowsDesktop.Tile tile,String name,int row) throws Exception {
        var button=all(tile.surface(),JButton.class).stream().filter(b->name.equals(named(b))).skip(row).findFirst().orElseThrow();
        step(button::requestFocusInWindow);keyboard(tile,at->at==button,name);step(()->button.doClick(0));
    }
    private static void remove(WindowsDesktop.Tile tile) throws Exception {
        step(()->app.desktop.menu(tile,new MouseEvent(tile.surface(),MouseEvent.MOUSE_PRESSED,0,0,20,20,1,true,MouseEvent.BUTTON3)));
        step(()->{
            var path=MenuSelectionManager.defaultManager().getSelectedPath();
            for(var part:((JPopupMenu)path[0]).getComponents())if(part instanceof JMenuItem entry&&entry.getText().equals(Ui.t("Kartı kaldır…"))){MenuSelectionManager.defaultManager().clearSelectedPath();entry.doClick(0);return;}
            throw new AssertionError("no entry");
        });
    }
    private static boolean moving(Component part){
        if(part instanceof JComponent c&&c.getClientProperty(ResultMotion.KEY) instanceof ResultMotion m&&m.running())return true;
        if(part instanceof Container box)for(var child:box.getComponents())if(moving(child))return true;
        return false;
    }
    /** The chart of the study card is one stop of the keyboard, and only a change moves it. */
    private static void study() throws Exception {
        // With one week before this one both arrows come to rest in turn. Each hands the keyboard to the other one.
        long now=System.currentTimeMillis(),week=7*86_400_000L;TimeCards.history().save(new TimeHistory.Entry("recent",now-week-600_000,now-week,""));
        var card=tile("rhythm");String[][] ends={{"Önceki hafta","Sonraki hafta"},{"Sonraki hafta","Önceki hafta"}};
        for(var way:ends){press(card,way[0],0);keyboard(card,at->way[1].equals(named(at)),"The other arrow after "+way[0]);}
        // The first record lies four weeks back, there is no way beyond it.
        TimeCards.history().save(new TimeHistory.Entry("first",now-4*week-600_000,now-4*week,""));
        var chart=RhythmTest.find(card.surface(),"plot");var today=java.time.LocalDate.now();
        java.util.function.IntFunction<java.util.function.Predicate<Component>> day=back->
            at->at.getName()!=null&&at.getName().startsWith("day")&&named(at).startsWith(Ui.date(today.minusDays(back)))&&named(at).endsWith(Ui.t(", seçili"));
        step(()->all(chart,JButton.class).stream().filter(Component::isFocusable).findFirst().orElseThrow().requestFocusInWindow());
        keyboard(card,day.apply(0),"Today in the chart");
        for(int back=1;back<=8;back++){
            step(()->{
                if(keyboard(card) instanceof JComponent part)SwingUtilities.processKeyBindings(new KeyEvent(part,KeyEvent.KEY_PRESSED,System.currentTimeMillis(),0,KeyEvent.VK_LEFT,KeyEvent.CHAR_UNDEFINED));
            });
            keyboard(card,day.apply(back),"Day "+back+" before today");
        }
        step(()->check(all(chart,JButton.class).stream().filter(Component::isFocusable).count()==1,"More than one stop in the chart"));
        press(card,"Önceki hafta",0);keyboard(card,at->"Önceki hafta".equals(named(at)),"The arrow after a press");
        for(var way:ends){
            while(button(card,way[0]).isEnabled())press(card,way[0],0);
            keyboard(card,at->way[1].equals(named(at)),"The end of "+way[0]);
        }
        press(card,"Önceki hafta",0);
        until(()->!moving(card.surface()),()->"A resting card moves");
        step(()->{button(card,"Saatler").doClick(0);check(moving(card.surface()),"Another view comes without a motion");});
        step(()->{
            Ink.reduced=true;
            try{button(card,"Hafta").doClick(0);button(card,"Bugüne dön").doClick(0);check(!moving(card.surface()),"Motion although it is reduced");}
            finally{Ink.reduced=false;}
        });
    }
    /** The page with the laps covers the card. The time in its head runs like the card did, and rests with the watch. */
    private static void laps() throws Exception {
        var watch=tile("stopwatch","time.carried","61000","time.laps","30000,60000");var view=(JComponent)watch.view();
        var drawn=new ArrayList<Long>();var usual=RepaintManager.currentManager(view);
        step(()->{
            // Only one clock runs at a time.
            TimerGate.live().forEach(clock->{if(clock.running())TimerGate.blocker(null).pause();});
            RepaintManager.setCurrentManager(new RepaintManager(){
                @Override public void addDirtyRegion(JComponent part,int x,int y,int w,int h){if(part.getClass().getSimpleName().equals("Total"))drawn.add(System.nanoTime());super.addDirtyRegion(part,x,y,w,h);}
            });
            TimeCards.resumeRecovered(view);InteractionTest.click(view,157*view.getWidth()/320,132*view.getHeight()/168);
        });
        try{
            keyboard(watch,at->at==button(watch,"Kapat"),"The laps");
            // Under the page the card itself only looks four times a second.
            int many=13;step(drawn::clear);
            until(()->drawn.size()>=many&&drawn.get(drawn.size()-1)-drawn.get(drawn.size()-many)<600_000_000L,()->"The time above the laps never moved "+many+" times in 600 ms, "+drawn.size()+" times in all");
            step(()->TimeCards.pauseRunning(view));step(drawn::clear);Thread.sleep(300);
            step(()->check(drawn.isEmpty(),"A watch that stands still is drawn again"));
            step(()->button(watch,"Kapat").doClick(0));step(()->check(view.isVisible()&&!CardSheet.open(watch.surface()),"The card does not come back"));
        }finally{step(()->RepaintManager.setCurrentManager(usual));}
        step(()->watch.window().setVisible(false));
    }
    /** The notice grows upwards with its news. No step on the way may lie outside of the screen. */
    private static void notice() throws Exception {
        var screen=WindowsDesktop.screens().get(0);var asked=new ArrayList<Rectangle>();var made=new ReleaseNotice[1];
        step(()->{
            // Every size and every place that a window asks for goes through here.
            made[0]=new ReleaseNotice("4.4.0 (120)",()->{},()->{},ReleaseNews::included){
                @Override public void setBounds(int x,int y,int width,int height){asked.add(new Rectangle(x,y,width,height));super.setBounds(x,y,width,height);}
            };
            made[0].setVisible(true);
            var face=(JComponent)made[0].getContentPane();face.paint(new java.awt.image.BufferedImage(1,1,java.awt.image.BufferedImage.TYPE_INT_ARGB).createGraphics());
            check(CardMotion.of(face).running()||Ink.reduced,"The notice is simply there");
        });
        var small=arrived(made[0],asked);
        // It comes once. The news below do not bring it a second time.
        until(()->!CardMotion.of((JComponent)made[0].getContentPane()).running(),()->"The notice never comes to rest");
        step(()->{asked.clear();made[0].list(ReleaseNews.included());check(app.updateIdle(),"The notice holds back an update");});
        var large=arrived(made[0],asked);
        step(()->check(!CardMotion.of((JComponent)made[0].getContentPane()).running(),"The news bring the notice a second time"));
        for(var place:asked)check(screen.contains(place),"Update notice off the screen at "+place);
        check(screen.contains(small)&&large.height>small.height&&large.y+large.height==small.y+small.height&&large.x==small.x,"Update notice from "+small+" to "+large);
        step(made[0]::close);
        // 1366 × 768 at 125 %, and 1920 × 1080 at 200 %. What does not fit is left out, and the heading never is.
        for(int room:new int[]{566,492}){
            var low=new Rectangle(screen.x,screen.y+40,screen.width,room);
            step(()->{made[0]=new ReleaseNotice("4.4.0 (120)",()->{},()->{},ReleaseNews::included){@Override Rectangle area(){return low;}};made[0].setVisible(true);made[0].list(ReleaseNews.included());});
            step(()->check(low.contains(made[0].getBounds())&&made[0].getHeight()>room*2/3,"Update notice "+made[0].getBounds()+" in "+low));
            step(made[0]::close);
        }
    }
    /** The system moves a window a little after it was asked to, and until then the window can report a place that it has left. */
    private static Rectangle arrived(Window window,java.util.List<Rectangle> asked) throws Exception {
        var wanted=new Rectangle[1];step(()->wanted[0]=asked.get(asked.size()-1));
        until(()->window.getBounds().equals(wanted[0])&&window.getLocationOnScreen().equals(wanted[0].getLocation()),
            ()->"The notice asked for "+wanted[0]+" and is "+window.getBounds()+" on the screen at "+window.getLocationOnScreen());
        return wanted[0];
    }
    /** What only a real window can show: the keyboard, long lists and pages that lie above a card. */
    private static void pages() throws Exception {
        step(()->app.language(Ui.Mode.TR));study();
        var count=tile("countdown");step(()->button(count,"Düzenle").doClick(0));
        step(()->check(!app.updateIdle(),"An update would lose a form on a card"));
        step(()->{var date=all(count.view(),JTextField.class).get(1);date.setText("31.04.2027 10:00");date.postActionEvent();});
        keyboard(count,at->at==all(count.view(),JTextField.class).get(1),"A wrong date");
        step(()->button(count,"Vazgeç").doClick(0));step(()->check(app.updateIdle(),"A closed form still holds back an update"));
        step(()->CardSheet.tell((Tools.Card)count.view(),"Pano şu anda kullanılamıyor."));
        keyboard(count,at->at==button(count,"Tamam"),"A message");step(()->button(count,"Tamam").doClick(0));

        var world=tile("world");step(()->button(world,"Şehir seç").doClick(0));
        for(String typed:new String[]{"a","t","","i",""}){
            long began=System.nanoTime();step(()->all(world.view(),JTextField.class).get(0).setText(typed));
            long spent=(System.nanoTime()-began)/1_000_000;check(spent<1500,"One letter in the city search took "+spent+" ms");
        }
        step(()->CardSheet.leave((JComponent)world.view()));

        var tasks=tile("tasks","item.0","0Bir","item.1","0İki","item.size","2");step(()->button(tasks,"Listeden kaldır").doClick(0));
        keyboard(tasks,at->at==button(tasks,"Geri al"),"A removed task");
        step(()->button(tasks,"Geri al").doClick(0));keyboard(tasks,at->"Bir".equals(named(at)),"A task that came back");
        // Before a round and at its last question the way back is not in sight. The keyboard stays in the card.
        step(()->TimerGate.blocker(null).pause());step(()->button(tasks,"Odaklan").doClick(0));
        press(tasks,"Listeden kaldır",1);keyboard(tasks,at->at instanceof JTextField,"The last task before a round");
        var round=tile("tasks","item.0","0Bir","item.1","0İki","item.2","0Üç","item.size","3");
        step(()->button(round,"Odaklan").doClick(0));press(round,"Listeden kaldır",1);
        keyboard(round,at->"Üç".equals(named(at)),"A task before a round");
        step(()->button(round,"Başlat").doClick(0));step(()->button(round,"Bitir").doClick(0));press(round,"Listeden kaldır",1);
        keyboard(round,at->at==button(round,"Duraklatılmış bırak"),"The last task at the question");

        var links=new ArrayList<String>();for(int i=0;i<10;i++)links.addAll(java.util.List.of("item."+i,"https://example.org/"+i));links.addAll(java.util.List.of("item.size","10"));
        var reading=tile("reading",links.toArray(String[]::new));
        step(()->all(reading.view(),JButton.class).stream().filter(b->"Okundu say".equals(named(b))).skip(1).findFirst().orElseThrow().doClick(0));
        keyboard(reading,at->at==button(reading,"Okunmadı say"),"A marked link");
        step(()->{var draft=all(reading.view(),JTextField.class).get(0);draft.setText("example.org/yeni");draft.postActionEvent();});
        step(()->{
            var row=all(reading.view(),JButton.class).stream().filter(b->"example.org/yeni".equals(named(b))).findFirst().orElseThrow();
            check(!row.getVisibleRect().isEmpty(),"A new link is out of sight");
        });

        var note=tile("note");var paper=all(note.view(),JTextArea.class).get(0);step(()->{app.frame.setVisible(false);note.window().requestFocus();paper.requestFocusInWindow();});
        keyboard(note,at->at==paper,"A note");
        step(()->KeyboardFocusManager.getCurrentKeyboardFocusManager().dispatchEvent(new KeyEvent(paper,KeyEvent.KEY_PRESSED,System.currentTimeMillis(),InputEvent.CTRL_DOWN_MASK,KeyEvent.VK_F,KeyEvent.CHAR_UNDEFINED)));
        step(()->check(!app.frame.isVisible(),"A shortcut took the keyboard from a note"));step(app::showCatalog);

        var many=new ArrayList<String>();for(int i=0;i<9;i++){many.add("item."+i);many.add("0Görev "+i);}many.add("item.size");many.add("9");
        step(()->TimerGate.live().forEach(clock->{if(clock.running())TimerGate.blocker(null).pause();}));
        var queue=tile("tasks",many.toArray(String[]::new));
        step(()->all(queue.surface(),JButton.class).stream().filter(b->b.getText().equals("Odaklan")).skip(8).findFirst().orElseThrow().doClick(0));
        step(()->check(!button(queue,"Görev 8").getVisibleRect().isEmpty(),"The chosen task is out of sight"));
        step(()->button(queue,"Başlat").doClick(0));keyboard(queue,at->at==button(queue,"Duraklat"),"A round that has begun");
        step(()->check(!button(queue,"Görev 8").getVisibleRect().isEmpty(),"The task of the round is out of sight"));

        var sky=tile("stars");var stars=ToolVisual.motion(sky.view());until(()->stars.time()>0,()->"The stars stand still");
        double[] seen=new double[1];long[] shown=new long[1];
        step(()->{sky.window().setVisible(false);seen[0]=stars.time();});Thread.sleep(400);
        step(()->{check(stars.time()==seen[0],"Hidden stars went on for "+(stars.time()-seen[0])+" s");shown[0]=System.nanoTime();sky.window().setVisible(true);});
        until(()->stars.time()>seen[0],()->"The stars do not go on");
        step(()->{double on=stars.time()-seen[0],since=(System.nanoTime()-shown[0])/1e9;check(on<=since,"The stars went on for "+on+" s in "+since+" s");});

        var files=tile("files","item.0","C:\\rapor1.txt","item.1","C:\\kapak.txt","item.2","C:\\rapor2.txt","item.3","C:\\rapor3.txt","item.size","4");
        step(()->all(files.view(),JButton.class).stream().filter(b->"Ara".equals(b.getText())).findFirst().orElseThrow().doClick(0));
        step(()->all(files.view(),JTextField.class).get(0).setText("rapor"));
        step(()->all(files.view(),JButton.class).stream().filter(b->"Raftan kaldır".equals(named(b))).skip(1).findFirst().orElseThrow().doClick(0));
        step(()->button(files,"Geri al").doClick(0));
        keyboard(files,at->at instanceof JButton row&&row.getToolTipText()!=null&&row.getToolTipText().contains("rapor2"),"A file that came back");
        step(()->button(files,"+ Ekle").doClick(0));
        step(()->{
            var path=MenuSelectionManager.defaultManager().getSelectedPath();
            check(path.length>0&&((JPopupMenu)path[0]).getComponentCount()==2,"Files and folders");MenuSelectionManager.defaultManager().clearSelectedPath();
        });

        laps();
        // An arrow that comes to rest and a way back that goes hand the keyboard on.
        var costs=tile("budget");press(costs,"Önceki ay",0);keyboard(costs,at->at==button(costs,"Önceki ay"),"The month before");
        press(costs,"Sonraki ay",0);keyboard(costs,at->at==button(costs,"Önceki ay"),"The last arrow");
        press(costs,"Önceki ay",0);press(costs,"Bu aya dön",0);keyboard(costs,at->at==all(costs.view(),JTextField.class).get(0),"Back to this month");
        // A second press after the undo of a purchase must not turn the month.
        step(()->all(costs.view(),JTextField.class).get(0).setText("5"));press(costs,"Ekle",0);press(costs,"Geri al",0);
        keyboard(costs,at->at==all(costs.view(),JTextField.class).get(0),"The line of a purchase");
        var watch=tile("stopwatch");step(()->CardSheet.show(watch.surface(),"Tur süreleri",new JLabel()));
        remove(watch);step(()->check(CardSheet.waiting(watch.view()),"No question above an open page"));
        // A press at the place of the entry that was chosen just before does not answer.
        var place=new Point[1];
        step(()->{var yes=button(watch,"Kaldır");place[0]=SwingUtilities.convertPoint(yes,yes.getWidth()/2,yes.getHeight()/2,watch.window());});
        click(watch,place[0],true);check(app.desktop.tiles.containsKey(watch.window()),"A double click removed the card");
        Thread.sleep(500);click(watch,place[0],false);check(!app.desktop.tiles.containsKey(watch.window()),"A click of its own does not count");
    }
    /** Through the queue of the system, like Windows. Late is the second half of a double click that began in the menu. */
    private static void click(WindowsDesktop.Tile tile,Point at,boolean late) throws Exception {
        var queue=Toolkit.getDefaultToolkit().getSystemEventQueue();var origin=tile.window().getLocationOnScreen();long now=System.currentTimeMillis();
        if(late){
            var menu=app.frame;var home=menu.getLocationOnScreen();
            for(int id:new int[]{MouseEvent.MOUSE_PRESSED,MouseEvent.MOUSE_RELEASED})
                queue.postEvent(new MouseEvent(menu,id,now,id==MouseEvent.MOUSE_PRESSED?InputEvent.BUTTON1_DOWN_MASK:0,origin.x+at.x-home.x,origin.y+at.y-home.y,origin.x+at.x,origin.y+at.y,1,false,MouseEvent.BUTTON1));
            now+=120;
        }
        for(int id:new int[]{MouseEvent.MOUSE_PRESSED,MouseEvent.MOUSE_RELEASED,MouseEvent.MOUSE_CLICKED})
            queue.postEvent(new MouseEvent(tile.window(),id,now,id==MouseEvent.MOUSE_PRESSED?InputEvent.BUTTON1_DOWN_MASK:0,at.x,at.y,origin.x+at.x,origin.y+at.y,1,false,MouseEvent.BUTTON1));
        step(()->{});
    }
    public static void main(String[] args) throws Exception {
        if (GraphicsEnvironment.isHeadless()) throw new IllegalStateException("Interactive desktop required");
        Path root=Files.createTempDirectory("orbit-desktop-");
        Board board=new Board(root);
        board.protectIcons=false;
        TimeCards.initialize(root);
        Thread watchdog=new Thread(()->{
            try{Thread.sleep(30_000);}catch(InterruptedException e){return;}
            System.err.println("Windows desktop smoke test timed out");
            System.exit(2);
        });
        watchdog.setDaemon(true);
        watchdog.start();
        EventQueue.invokeAndWait(()->{
            try {
                app=new Orbit(board);
                app.start(root);
                if(!app.frame.isShowing())throw new AssertionError("Catalog hidden");
                Rectangle screen=WindowsDesktop.screens().get(0);
                Point target=WindowsDesktop.center(screen);
                var image=new java.awt.image.BufferedImage(252,118,java.awt.image.BufferedImage.TYPE_INT_ARGB);
                app.ghost("timer",target,image);
                app.cancel();
                app.addCard("timer",target);
                if(!board.items.isEmpty())throw new AssertionError("Canceled drop created a timer");
                for(int i=0;i<2;i++){
                    app.ghost("timer",target,image);
                    app.addCard("timer",target);
                    app.showCatalog();
                }
                if(board.items.size()!=2)throw new AssertionError("Missing cards");
                var cards=Arrays.stream(Window.getWindows()).filter(w->w instanceof JDialog && w.isShowing()).toList();
                if(cards.size()!=2)throw new AssertionError("Expected two visible widgets");
                Rectangle zone=cards.get(0).getBounds();
                zone.grow(6,6);
                if(zone.intersects(cards.get(1).getBounds()))throw new AssertionError("Overlap");
                for(var item:board.items)if(cards.stream().noneMatch(w->w.getBounds().equals(item.frame())))
                    throw new AssertionError("Model and window disagree");
                if(!app.updateIdle())throw new AssertionError("Resting cards on the desktop hold back an update");
                TimerGate.live().iterator().next().toggle(System.currentTimeMillis());
                if(!app.updateIdle())throw new AssertionError("A running counter holds back an update");
                var dialog=new JDialog(app.frame,"Editor",false);
                dialog.setSize(200,100);dialog.setVisible(true);
                if(app.updateIdle())throw new AssertionError("An open editor lost its protection");
                dialog.dispose();
            }catch(Throwable failure){
                failure.printStackTrace();
                System.exit(1);
            }
        });
        try{notice();step(app::silence);pages();}catch(Throwable failure){failure.printStackTrace();System.exit(1);}
        System.out.println("Desktop smoke: catalog, two live timer windows, collisions, model positions, pages and the keyboard passed.");
        EventQueue.invokeAndWait(app::exit);
    }
}
