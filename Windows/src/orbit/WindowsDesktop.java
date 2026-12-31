package orbit;

import javax.swing.*;
import java.awt.*;
import java.awt.event.*;
import java.awt.image.BufferedImage;
import java.util.*;
import java.util.List;
import java.util.concurrent.*;

/** Screen coordinates are AWT user units. Only the dispatcher mutates the
 * model. Mouse moves touch window origins, never the saved card data. */
final class WindowsDesktop implements AWTEventListener {
    final Orbit owner;
    final Map<Window,Tile> tiles=new LinkedHashMap<>();
    final Set<Tile> selection=new LinkedHashSet<>();
    final List<JWindow> sheets=new ArrayList<>();
    private final ExecutorService worker=Executors.newSingleThreadExecutor(r->{Thread t=new Thread(r,"Orbit Explorer");t.setDaemon(true);return t;});
    private List<Rectangle> icons=List.of();
    private final DesktopIcons.Stability stability=new DesktopIcons.Stability();
    private final javax.swing.Timer confirm=new javax.swing.Timer(550,e->requestIcons(true));
    private int confirmations;
    private final javax.swing.Timer reveal=new javax.swing.Timer(15000,e->endReveal());
    private Tile revealed;
    private long generation;
    private final IconRefresh refresh=new IconRefresh();
    private DesktopLayout.Move undo;
    private final SelectionQueue selectionQueue=new SelectionQueue(this::toggleSelection);
    private final javax.swing.Timer monitorTimer=new javax.swing.Timer(2500,e->checkScreens());
    private final javax.swing.Timer autoScan=new javax.swing.Timer(12000,e->{
        if(!tiles.isEmpty()&&!interacting())refreshIcons();
    });
    private List<Rectangle> lastScreens=List.of();
    private AbstractButton pressedButton;
    private Tile press;
    private Point anchor;
    private Move drag;
    private JWindow ghost;
    private String ghostKind;
    private Rectangle ghostScreen;
    private Point ghostCursor;
    private FreePlacement ghostMap;
    private final CardAlignment.Overlay guides=new CardAlignment.Overlay();
    /** Ctrl holds the lines back for a free position. */
    private boolean freely;
    private boolean pendingLayout,hiddenCards,closed,awaitingScreens;
    record Tile(Board.Item data,JDialog window,Cards.Surface surface,JComponent view){}
    WindowsDesktop(Orbit owner){
        this.owner=owner;
        confirm.setRepeats(false);
        reveal.setRepeats(false);
    }
    static List<Rectangle> screens(){
        List<Rectangle> screens=new ArrayList<>();
        for(var device:GraphicsEnvironment.getLocalGraphicsEnvironment().getScreenDevices()){
            var configuration=device.getDefaultConfiguration();
            Rectangle r=configuration.getBounds();Insets i=Toolkit.getDefaultToolkit().getScreenInsets(configuration);
            r.x+=i.left;r.y+=i.top;r.width-=i.left+i.right;r.height-=i.top+i.bottom;
            if(!r.isEmpty())screens.add(r);
        }
        screens.sort(Comparator.comparingInt((Rectangle r)->r.x).thenComparingInt(r->r.y)
                .thenComparingInt(r->r.width).thenComparingInt(r->r.height));
        return screens;
    }
    static Rectangle screen(Point p){
        return screen(p,screens());
    }
    static Rectangle screen(Point p,List<Rectangle> screens){
        for(Rectangle r:screens)if(r.contains(p))return r;
        return screens.stream().min(Comparator.comparingDouble(r->distance(r,p))).orElseThrow();
    }
    static double distance(Rectangle r,Point p){
        return p.distanceSq(Math.min(r.getMaxX(),Math.max(r.x,p.x)),Math.min(r.getMaxY(),Math.max(r.y,p.y)));
    }
    static Point center(Rectangle r){return new Point((int)r.getCenterX(),(int)r.getCenterY());}
    static void transparent(Window window) {
        if(window.getGraphicsConfiguration().getDevice().isWindowTranslucencySupported(GraphicsDevice.WindowTranslucency.PERPIXEL_TRANSLUCENT))
            window.setBackground(new Color(0,0,0,0));
        else window.setBackground(Cards.bg);
        if(window instanceof RootPaneContainer root){
            root.getRootPane().setOpaque(false);root.getLayeredPane().setOpaque(false);
            if(root.getContentPane() instanceof JComponent c)c.setOpaque(false);
        }
    }
    private static void corners(Window window,Shape shape){
        // Legacy display drivers without per-pixel alpha may still support shaped windows.
        if(window.isOpaque() && window.getGraphicsConfiguration().getDevice()
                .isWindowTranslucencySupported(GraphicsDevice.WindowTranslucency.PERPIXEL_TRANSPARENT))window.setShape(shape);
    }
    void start() {
        Toolkit.getDefaultToolkit().getSystemEventQueue().push(selectionQueue);
        Toolkit.getDefaultToolkit().addAWTEventListener(this,AWTEvent.MOUSE_EVENT_MASK|AWTEvent.MOUSE_MOTION_EVENT_MASK);
        KeyboardFocusManager.getCurrentKeyboardFocusManager().addKeyEventDispatcher(e->{
            if(e.getID()!=KeyEvent.KEY_PRESSED || e.getKeyCode()!=KeyEvent.VK_ESCAPE)return false;
            for(Tile t:tiles.values())if(t.view instanceof MediaCard media && media.cancelScrub())return true;
            boolean active=press!=null || ghost!=null || owner.gallery.hasPointer() || !sheets.isEmpty() || !selection.isEmpty();
            if(active){cancel();finishArrange();select(Set.of());}return active;
        });
        for(Board.Item item:owner.board.items)if(Cards.list.contains(item.kind))install(item);
        if(!owner.board.sized){
            var known=screens();
            if(!known.isEmpty()){
                DesktopLayout.spread(installedItems(),known);
                owner.board.sized=true;owner.changed();
            }
        }
        var paused=TimerGate.recover(System.currentTimeMillis());
        if(!paused.isEmpty()){
            owner.changed();
            SwingUtilities.invokeLater(()->{if(!closed)TimerGate.choose(owner.frame,paused);});
        }
        reflow();
        monitorTimer.start();
        if(owner.board.autoShift)autoScan.start();
    }
    /** A drop belongs to the coordinate system in which its preview started.
     * Check again on mouse-up, not just at the 2.5 second monitor poll. */
    private boolean checkScreens(){
        if(closed)return false;
        List<Rectangle> current=screens();
        if(!awaitingScreens&&!current.isEmpty()&&lastScreens.equals(current))return true;
        awaitingScreens=current.isEmpty();
        invalidateScans();
        icons=List.of();
        finishArrange();
        cancel();
        if(!awaitingScreens){
            reflow();
            readIcons();
        }
        return false;
    }
    /** Start and drop usually share one scan. Long drags can request a fresh
     * sample on release. Never query on each mouse event. EDT-owned. */
    static final class IconRefresh {
        private static final long MAX_AGE=TimeUnit.MILLISECONDS.toNanos(1250);
        private long last;
        private boolean started,running,again;
        boolean begin(long now,boolean force){
            if(!force && started && now-last<MAX_AGE)return false;
            if(running){again=true;return false;}
            started=running=true;
            last=now;
            return true;
        }
        boolean finish(){
            boolean queued=again;
            again=running=false;
            return queued;
        }
    }
    private boolean interacting(){
        return drag!=null||ghost!=null||press!=null||!sheets.isEmpty()||revealed!=null;
    }
    private void invalidateScans(){
        generation++;
        confirmations=0;
        confirm.stop();
        stability.reset();
    }
    void placementSettingsChanged(){
        invalidateScans();
        if(owner.board.autoShift)autoScan.start();else autoScan.stop();
        if(!owner.board.protectIcons)icons=List.of();
        if(!owner.board.autoShift)adjustIcons(List.of());
        readIcons();
    }
    void readIcons(){confirmations=0;requestIcons(true);}
    void refreshIcons(){confirmations=0;requestIcons(false);}
    private void requestIcons(boolean force){
        long start=System.nanoTime();
        if(closed||(!owner.board.protectIcons&&!owner.board.autoShift)||!refresh.begin(start,force))return;
        long epoch=generation;
        worker.execute(()->{
            try{
                var sample=DesktopIcons.scan();
                EventQueue.invokeLater(()->receivedIcons(sample,epoch,start));
            }catch(Exception ex){EventQueue.invokeLater(()->receivedIcons(null,epoch,start));}
        });
    }
    private void receivedIcons(DesktopIcons.Sample sample,long epoch,long start){
        boolean queued=refresh.finish();
        if(closed)return;
        long now=System.nanoTime();
        if(epoch==generation&&!awaitingScreens&&lastScreens.equals(screens())){
            if(now-start>DesktopIcons.Stability.MAX_AGE)sample=null;
            boolean busy=interacting();
            var result=stability.observe(busy||queued?null:sample,start,now);
            if(sample==null){
                owner.status(Ui.t("Explorer simgelerine erişilemedi. Son bilinen konumlar korunuyor."));
            }else{
                // The current preview may use fresh geometry while a button is held.
                // It must not authorize a move of any installed window.
                boolean empty=sample.bounds().isEmpty()&&!icons.isEmpty();
                boolean verified=result==DesktopIcons.Stability.Result.CHANGED||result==DesktopIcons.Stability.Result.SAME;
                if(owner.board.protectIcons&&(!empty||verified)){
                    List<Rectangle> padded=DesktopIcons.protectedAreas(sample.bounds());
                    if(!icons.equals(padded)){
                        icons=padded;
                        invalidatePreview();
                    }
                }
                if(owner.board.autoShift&&result==DesktopIcons.Stability.Result.CHANGED)adjustIcons(sample.bounds());
                // Bound extra scans during a stream of downloads or rearrangements.
                if(!queued&&!busy&&(owner.board.autoShift||empty)&&result==DesktopIcons.Stability.Result.CONFIRM&&confirmations++<3)
                    confirm.restart();
            }
        }
        if(queued)readIcons();
    }
    private void invalidatePreview(){
        ghostScreen=null;
        if(ghost!=null&&ghostCursor!=null)positionGhost(ghostCursor);
        if(drag!=null)drag.invalidate();
    }
    private boolean placed(Tile tile){return tile.window.isVisible()||tile==revealed;}
    private List<Board.Item> installedItems(){
        return tiles.values().stream().map(Tile::data).toList();
    }
    private void adjustIcons(List<Rectangle> raw){
        var moved=DesktopLayout.adjustIcons(installedItems(),lastScreens,raw,owner.board.autoShift);
        if(!moved.isEmpty())for(Tile t:tiles.values())if(moved.contains(t.data))show(t);
    }
    List<Rectangle> taken(Collection<Tile> except){
        List<Rectangle> boxes=new ArrayList<>(icons);
        for(Tile t:tiles.values())if(!except.contains(t))boxes.addAll(DesktopLayout.reserved(t.data));
        return boxes;
    }
    // Screen recovery and user actions only. An Explorer reply never calls reflow.
    void reflow(){
        if(drag!=null || ghost!=null){
            pendingLayout=true;
            invalidatePreview();
            return;
        }
        List<Rectangle> current=screens();
        if(current.isEmpty())return;
        lastScreens=current;
        pendingLayout=false;
        List<Board.Item> items=new ArrayList<>();
        for(Tile t:tiles.values())if(!hiddenCards||placed(t))items.add(t.data);
        if(hiddenCards)for(Tile t:tiles.values())if(!placed(t))items.add(t.data);
        Set<Board.Item> visible=DesktopLayout.fitScreens(items,current);
        if(!owner.board.autoShift)DesktopLayout.adjustIcons(items,current,List.of(),false);
        hiddenCards=visible.size()!=items.size();
        for(Tile t:tiles.values()){
            if(visible.contains(t.data))show(t);
            else{
                if(t==revealed){reveal.stop();revealed=null;}
                t.window.setVisible(false);selection.remove(t);t.surface.selected=false;
            }
        }
        if(hiddenCards)owner.status(Ui.t("Ekran dolu. Yer açılınca kartlar tekrar gösterilecek."));
    }
    void showCard(UUID id){
        for(Tile tile:tiles.values())if(tile.data.id.equals(id)){
            if(tile==revealed)endReveal();
            if(!tile.window.isVisible()){
                owner.status(Ui.t("Kart için masaüstünde yer aç."));return;
            }
            owner.hideCatalog();tile.window.toFront();tile.window.requestFocus();tile.view.requestFocusInWindow();
            return;
        }
    }
    void show(Tile t){
        Rectangle frame=t.data.frame();
        if(!t.window.getBounds().equals(frame))t.window.setBounds(frame);
        if(t!=revealed&&!t.window.isVisible())t.window.setVisible(true);
    }
    private void revealIcon(Tile tile){
        endReveal();
        revealed=tile;
        select(Set.of());
        tile.window.setVisible(false);
        reveal.restart();
    }
    private void endReveal(){
        if(revealed==null)return;
        reveal.stop();
        Tile tile=revealed;revealed=null;
        show(tile);
        if(owner.board.autoShift)readIcons();
    }
    private Tile install(Board.Item item) {
        JDialog w=new JDialog((Window)null,Dialog.ModalityType.MODELESS);
        w.setUndecorated(true);w.setType(Window.Type.UTILITY);w.setDefaultCloseOperation(WindowConstants.DO_NOTHING_ON_CLOSE);
        transparent(w);w.setAutoRequestFocus(false);
        JComponent view=Cards.create(item.kind,item.content,owner::changed,false);
        if(Cards.time.contains(item.kind)||item.kind.equals("tasks"))
            TimerGate.route(view,()->showCard(item.id));
        Cards.Surface surface=new Cards.Surface(view,item.surface);
        w.setContentPane(surface);w.setBounds(item.frame());
        Runnable mask=()->corners(w,surface.outline(0));
        surface.addComponentListener(new ComponentAdapter(){public void componentResized(ComponentEvent e){mask.run();}});
        view.addPropertyChangeListener(Ink.flag,e->mask.run());
        Tile t=new Tile(item,w,surface,view);tiles.put(w,t);
        return t;
    }
    private static Point proposed(Point where,Dimension size){
        return new Point(where.x-size.width/2,where.y-size.height/2);
    }
    void ghost(String kind,Point where,BufferedImage image) {
        if(ghost==null) {
            refreshIcons();
            ghost=new JWindow();transparent(ghost);ghost.setFocusableWindowState(false);ghost.setAlwaysOnTop(true);
            Dimension size=Cards.size(kind);
            ghost.add(new JComponent(){
                protected void paintComponent(Graphics context){
                    var g=(Graphics2D)context.create();Cards.quality(g);
                    g.drawImage(image,0,0,getWidth(),getHeight(),null);g.dispose();
                }
            });
            ghost.setSize(size);
            int arc=70;
            corners(ghost,new java.awt.geom.RoundRectangle2D.Double(0,0,size.width,size.height,arc,arc));
            ghostKind=kind;
            if(owner.frame.getGraphicsConfiguration().getDevice().isWindowTranslucencySupported(GraphicsDevice.WindowTranslucency.TRANSLUCENT))owner.frame.setOpacity(.08f);
        }
        positionGhost(where);
    }
    private void positionGhost(Point where){
        ghostCursor=where;
        if(lastScreens.isEmpty())return;
        Rectangle monitor=ghostScreen!=null && ghostScreen.contains(where)?ghostScreen:screen(where,lastScreens);
        Dimension size=Cards.size(ghostKind);
        if(!monitor.equals(ghostScreen)){
            ghostScreen=monitor;ghostMap=new FreePlacement(monitor,size,taken(List.of()),List.of());
        }
        Point point=aligned(ghostMap,ghostMap.nearest(proposed(where,size)),size,List.of(),monitor);
        if(point!=null)ghost.setLocation(point);ghost.setVisible(point!=null);
    }
    private Point aligned(FreePlacement map,Point loose,Dimension size,Collection<Tile> except,Rectangle monitor){
        if(loose==null||freely){guides.close();return loose;}
        var cards=new ArrayList<Rectangle>();
        for(Tile t:tiles.values())if(!except.contains(t)&&t.window.isVisible())cards.add(t.window.getBounds());
        var result=CardAlignment.place(map,loose,size,cards,monitor);
        guides.show(result.guides());
        return result.origin();
    }
    void cancel(){
        owner.gallery.cancelPointer();
        guides.close();
        if(ghost!=null){
            stability.gestureEnded(System.nanoTime());
            ghost.dispose();ghost=null;ghostScreen=null;ghostCursor=null;ghostMap=null;ghostKind=null;owner.frame.setOpacity(1f);
        }
        if(drag!=null){disarm();drag.finish(false);}
        drag=null;press=null;pressedButton=null;anchor=null;
        if(pendingLayout)reflow();
    }
    void add(String kind,Point where) {
        if(where!=null && !kind.equals(ghostKind))return;
        if(!checkScreens()&&(where!=null||awaitingScreens||closed))return;
        cancel();finishArrange();
        refreshIcons();
        Rectangle desk=screen(where==null?center(owner.frame.getBounds()):where,lastScreens);
        Dimension size=Cards.size(kind);
        Point p=where==null?new Point(desk.x+20,desk.y+20):proposed(where,size);
        var map=new FreePlacement(desk,size,taken(List.of()),List.of());
        Point available=aligned(map,map.nearest(p),size,List.of(),desk);
        guides.close();
        if(available==null){owner.status(Ui.t("Bu ekranda yeterli boş alan yok."));return;}
        stability.gestureEnded(System.nanoTime());
        var item=Ink.item(kind,available);
        owner.board.items.add(item);Tile t=install(item);show(t);
        owner.changed();owner.gallery.refresh();owner.gallery.added(kind);
        if(where!=null)owner.hideCatalog();
        else {t.window.toFront();owner.status(Cards.name(kind)+Ui.t(" eklendi. Ayarlar için karta sağ tıkla."));}
    }
    void select(Collection<Tile> ids){
        selection.clear();
        for(Tile tile:ids)if(!tile.data.locked && tile.window.isVisible())selection.add(tile);
        for(Tile tile:tiles.values()){
            boolean chosen=selection.contains(tile);
            if(tile.surface.selected!=chosen){tile.surface.selected=chosen;tile.surface.repaint();}
        }
    }
    private boolean toggleSelection(Component c){
        if(c==null)return false;
        Tile t=tiles.get(c instanceof Window w?w:SwingUtilities.getWindowAncestor(c));
        if(t==null)return false;
        if(!t.data.locked){
            var copy=new LinkedHashSet<>(selection);
            if(!copy.add(t))copy.remove(t);
            select(copy);
        }
        return true;
    }
    private void disarm(){
        if(pressedButton!=null){
            ButtonModel model=pressedButton.getModel();
            model.setArmed(false);
            model.setPressed(false);
        }
    }
    void arrange() {
        cancel();finishArrange();owner.hideCatalog();select(Set.of());
        for(Rectangle screen:screens()){
            JWindow sheet=new JWindow();transparent(sheet);
            JComponent overlay=new JComponent(){
                Rectangle band;
                Point start;
                {
                    MouseAdapter m=new MouseAdapter(){
                        public void mousePressed(MouseEvent e){start=e.getPoint();if(e.isPopupTrigger()||SwingUtilities.isRightMouseButton(e)){finishArrange();owner.showCatalog();}}
                        public void mouseDragged(MouseEvent e){
                            if(start==null)return;
                            band=new Rectangle(start);band.add(e.getPoint());repaint();
                            Rectangle r=new Rectangle(band);r.translate(screen.x,screen.y);
                            select(tiles.values().stream().filter(t->t.data.frame().intersects(r)).toList());
                        }
                        public void mouseReleased(MouseEvent e){
                            if(!selection.isEmpty())finishArrange();
                            else {band=null;repaint();}
                        }
                    };
                    addMouseListener(m);addMouseMotionListener(m);
                }
                @Override protected void paintComponent(Graphics raw){
                    Graphics2D g=(Graphics2D)raw.create();Cards.quality(g);g.setColor(new Color(10,19,44,52));g.fillRect(0,0,getWidth(),getHeight());
                    if(band!=null){g.setColor(new Color(41,140,255,64));g.fill(band);g.setColor(Color.CYAN);g.draw(band);}
                    g.setColor(Cards.bg);g.fillRoundRect((getWidth()-418)/2,18,418,40,30,30);g.setColor(Color.WHITE);
                    g.drawString(Ui.t("Kartları çerçeveyle seç, sonra birlikte taşı.    Sağ tık ile çık."),(getWidth()-376)/2,43);g.dispose();
                }
            };
            sheet.setContentPane(overlay);sheet.setBounds(screen);sheet.setAlwaysOnTop(true);
            sheets.add(sheet);sheet.setVisible(true);
        }
    }
    void finishArrange(){sheets.forEach(Window::dispose);sheets.clear();}
    void undo() {
        if(undo==null){owner.status(Ui.t("Geri alınacak taşıma yok."));return;}
        if(!undo.undo(installedItems())){owner.status(Ui.t("Önceki konum dolu veya kart kilitli."));return;}
        undo=null;
        reflow();
        placementSettingsChanged();
        owner.changed();
    }
    private final class Move {
        final List<Tile> moving=new ArrayList<>();
        final List<Rectangle> members=new ArrayList<>();
        final DesktopLayout.Move origins;
        Rectangle box,monitor;
        FreePlacement map;
        Point at,lastCursor;
        Move(Tile source) {
            refreshIcons();
            Rectangle area=screen(center(source.data.frame()),lastScreens);
            for(Tile tile:tiles.values())if(tile==source || (selection.contains(source)&&selection.contains(tile)&&!tile.data.locked&&area.contains(tile.data.frame()))){
                moving.add(tile);
                box=box==null?tile.data.frame():box.union(tile.data.frame());
                tile.window.setAlwaysOnTop(true);
            }
            origins=new DesktopLayout.Move(moving.stream().map(Tile::data).toList());
            for(Tile tile:moving){
                Rectangle local=tile.data.frame();local.translate(-box.x,-box.y);members.add(local);
            }
        }
        void invalidate(){
            monitor=null;
            if(lastCursor!=null)update(lastCursor);
        }
        void update(Point cursor){
            lastCursor=cursor;
            if(monitor==null || !monitor.contains(cursor)){
                monitor=screen(cursor,lastScreens);
                map=new FreePlacement(monitor,box.getSize(),taken(moving),members);
            }
            at=aligned(map,map.nearest(new Point(box.x+cursor.x-anchor.x,box.y+cursor.y-anchor.y)),box.getSize(),moving,monitor);
            Point result=at==null?box.getLocation():at;
            for(Tile t:moving)t.window.setLocation(origins.translated(t.data,result.x-box.x,result.y-box.y));
        }
        void finish(boolean commit) {
            guides.close();
            stability.gestureEnded(System.nanoTime());
            if(commit&&at!=null&&origins.commit(at.x-box.x,at.y-box.y)){undo=origins;owner.changed();}
            for(Tile t:moving){
                t.window.setAlwaysOnTop(false);
                show(t);
            }
            if(commit)refreshIcons();
        }
    }
    @Override public void eventDispatched(AWTEvent event) {
        if(!(event instanceof MouseEvent e))return;
        Component component=e.getComponent();
        Tile tile=tiles.get(component instanceof Window w?w:SwingUtilities.getWindowAncestor(component));
        if(tile==null)return;
        if(e.getID()==MouseEvent.MOUSE_PRESSED){
            if(SwingUtilities.isRightMouseButton(e)){menu(tile,e);return;}
            if(!SwingUtilities.isLeftMouseButton(e)||tile.data.locked)return;
            // A selected group must not steal a control's drag.
            if(CardGestures.blocksMove(e))return;
            if(!selection.contains(tile))select(Set.of());
            press=tile;anchor=e.getLocationOnScreen();pressedButton=component instanceof AbstractButton b?b:null;
        } else if(press==tile && e.getID()==MouseEvent.MOUSE_DRAGGED){
            Point p=e.getLocationOnScreen();
            freely=e.isControlDown();
            if(drag==null && p.distance(anchor)>=5){drag=new Move(press);selectionQueue.dragged();}
            if(drag!=null){
                disarm();
                drag.update(p);e.consume();
            }
        } else if(press==tile&&e.getID()==MouseEvent.MOUSE_RELEASED&&SwingUtilities.isLeftMouseButton(e)){
            if(drag!=null){
                disarm();
                if(!checkScreens())return;
                freely=e.isControlDown();
                drag.update(e.getLocationOnScreen());drag.finish(true);drag=null;freely=false;e.consume();
                if(hiddenCards)pendingLayout=true;
            }
            press=null;pressedButton=null;anchor=null;if(pendingLayout)reflow();
        }
    }
    void menu(Tile t,MouseEvent e) {
        JPopupMenu popup=new JPopupMenu();
        java.util.function.BiConsumer<String,Runnable> entry=(name,action)->popup.add(name).addActionListener(ev->action.run());
        entry.accept(Ui.t("Kataloğu aç"),owner::showCatalog);
        entry.accept(Ui.t("Toplu seç"),this::arrange);
        entry.accept(Ui.t("Alttaki dosyalara eriş (15 sn)"),()->revealIcon(t));
        entry.accept(t.data.locked?Ui.t("Kilidi aç"):Ui.t("Konumu kilitle"),()->{
            if(!checkScreens())return;
            DesktopLayout.setLocked(t.data,!t.data.locked,lastScreens);select(Set.of());owner.changed();
            if(!t.data.locked)placementSettingsChanged();
        });
        String motion=ToolVisual.motionLabel(t.view);
        if(motion!=null)entry.accept(motion,ToolVisual.motion(t.view)::toggle);
        JMenu styles=new JMenu(Ui.t("Görünüm"));popup.add(styles);
        if(Ink.supports(t.data.kind))styles.add("Ink 01").addActionListener(ev->{
            t.data.content.setProperty(Ink.flag,"1");
            Ink.apply(t.view,true);t.surface.repaint();owner.changed();
        });
        String[] names={Ui.t("Gece camı"),Ui.t("Saydam"),Ui.t("Koyu")};
        for(int i=0;i<3;i++){int style=i;styles.add(names[i]).addActionListener(ev->{t.data.content.remove(Ink.flag);Ink.apply(t.view,false);t.data.surface=style;t.surface.style=style;t.surface.repaint();owner.changed();});}
        entry.accept(Ui.t("Geri al"),this::undo);
        popup.addSeparator();
        entry.accept(Ui.t("Kartı kaldır…"),()->{
            TaskFocus task=TaskFocus.from(t.view);
            if(task!=null&&task.unverified()){
                String[] options={Ui.t("Kartı kaldır"),Ui.t("Vazgeç")};
                if(JOptionPane.showOptionDialog(t.window,Ui.t("Bu karttaki doğrulanamayan tur silinecek. Kayıtlı geçmişin korunur."),"Orbit",
                        JOptionPane.DEFAULT_OPTION,JOptionPane.WARNING_MESSAGE,null,options,options[1])!=0)return;
            }else if(task!=null&&task.occupied()||TimeCards.removeActive(t.view)){
                String[] options={Ui.t("Bitir ve kaldır"),Ui.t("Vazgeç")};
                if(JOptionPane.showOptionDialog(t.window,Ui.t("Onayladığında geçen çalışma süresi kaydedilecek."),"Orbit",
                        JOptionPane.DEFAULT_OPTION,JOptionPane.WARNING_MESSAGE,null,options,options[1])!=0)return;
                if(task!=null?!task.finish():!TimeCards.closeStudy(t.view)){
                    JOptionPane.showMessageDialog(t.window,Ui.t("Süre kaydedilemedi. Tekrar dene."),"Orbit",JOptionPane.WARNING_MESSAGE);return;
                }
            }else if(JOptionPane.showConfirmDialog(t.window,Ui.t("Bu kart ve ayarları kaldırılsın mı?"),"Orbit",JOptionPane.YES_NO_OPTION)!=JOptionPane.YES_OPTION)return;
            tiles.remove(t.window);owner.board.items.remove(t.data);selection.remove(t);undo=null;
            Cards.dispose(t.data.kind,t.view);t.window.dispose();reflow();owner.changed();owner.gallery.refresh();
        });
        popup.show(e.getComponent(),e.getX(),e.getY());
    }
    void stop(){
        monitorTimer.stop();autoScan.stop();confirm.stop();reveal.stop();
        selectionQueue.uninstall();
        closed=true;cancel();finishArrange();worker.shutdownNow();Toolkit.getDefaultToolkit().removeAWTEventListener(this);
        for(Tile t:tiles.values()){if(!Cards.time.contains(t.data.kind))Cards.dispose(t.data.kind,t.view);t.window.dispose();}
    }
}
