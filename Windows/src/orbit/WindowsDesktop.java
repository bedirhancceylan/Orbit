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
    final ScheduledExecutorService worker=Executors.newSingleThreadScheduledExecutor(r->{Thread t=new Thread(r,"Orbit Explorer");t.setDaemon(true);return t;});
    List<Rectangle> icons=List.of();
    private final IconRefresh refresh=new IconRefresh();
    private Map<Tile,Point> undo;
    private final SelectionQueue selectionQueue=new SelectionQueue(this::toggleSelection);
    private final javax.swing.Timer monitorTimer=new javax.swing.Timer(2500,e->checkScreens());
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
    private boolean pendingLayout,hiddenCards,closed;
    record Tile(Board.Item data,JDialog window,Cards.Surface surface,JComponent view){}
    WindowsDesktop(Orbit owner){this.owner=owner;}
    static List<Rectangle> screens(){
        List<Rectangle> screens=new ArrayList<>();
        for(var device:GraphicsEnvironment.getLocalGraphicsEnvironment().getScreenDevices()){
            var configuration=device.getDefaultConfiguration();
            Rectangle r=configuration.getBounds();Insets i=Toolkit.getDefaultToolkit().getScreenInsets(configuration);
            r.x+=i.left;r.y+=i.top;r.width-=i.left+i.right;r.height-=i.top+i.bottom;screens.add(r);
        }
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
        reflow();
        monitorTimer.start();
        worker.scheduleWithFixedDelay(()->EventQueue.invokeLater(()->{
            if(!tiles.isEmpty())refreshIcons();
        }),0,12,TimeUnit.SECONDS);
    }
    private void checkScreens(){
        if(closed)return;
        List<Rectangle> current=screens();
        if(!current.isEmpty()&&!lastScreens.equals(current)){
            lastScreens=current;
            finishArrange();
            reflow();
            readIcons();
        }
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
    void readIcons(){requestIcons(true);}
    private void refreshIcons(){requestIcons(false);}
    private void requestIcons(boolean force){
        if(closed || !owner.board.protectIcons || !refresh.begin(System.nanoTime(),force))return;
        worker.execute(()->{
            try{
                List<Rectangle> updated=DesktopIcons.read();
                EventQueue.invokeLater(()->receivedIcons(updated));
            }catch(Exception ex){EventQueue.invokeLater(()->receivedIcons(null));}
        });
    }
    private void receivedIcons(List<Rectangle> updated){
        boolean queued=refresh.finish();
        if(closed || !owner.board.protectIcons)return;
        if(updated==null)owner.status("Explorer simgelerine erişilemedi. Son bilinen konumlar korunuyor.");
        else if(!icons.equals(updated)){
            icons=updated;
            if(drag==null && ghost==null)preserveSelection();
            reflow();
        }
        if(queued)readIcons();
    }
    // A scan may finish immediately after the mouse-up. If placement must be
    // corrected, try the selected formation intact before individual reflow.
    private void preserveSelection(){
        if(selection.size()<2)return;
        Rectangle box=null;
        for(Tile t:selection){
            if(!t.window.isVisible() || t.data.locked)return;
            box=box==null?t.data.frame():box.union(t.data.frame());
        }
        Rectangle monitor=screen(center(box));
        if(!monitor.contains(box))return;
        List<Rectangle> parts=new ArrayList<>();
        for(Tile t:selection){
            Rectangle r=t.data.frame();r.translate(-box.x,-box.y);parts.add(r);
        }
        Point p=new FreePlacement(monitor,box.getSize(),taken(selection),parts).nearest(box.getLocation());
        if(p==null || p.equals(box.getLocation()))return;
        for(Tile t:selection)t.data.point.translate(p.x-box.x,p.y-box.y);
        owner.changed();
    }
    List<Rectangle> taken(Collection<Tile> except){
        List<Rectangle> boxes=new ArrayList<>(icons);
        for(Tile t:tiles.values())if(!except.contains(t)&&t.window.isVisible())boxes.add(t.data.frame());
        return boxes;
    }
    void reflow(){
        if(drag!=null || ghost!=null){
            pendingLayout=true;
            ghostScreen=null;
            if(ghost!=null && ghostCursor!=null)positionGhost(ghostCursor);
            if(drag!=null)drag.invalidate();
            return;
        }
        List<Rectangle> current=screens();
        if(current.isEmpty())return;
        lastScreens=current;
        pendingLayout=false;
        List<Rectangle> occupied=new ArrayList<>(icons);
        List<Tile> later=new ArrayList<>(),retry=new ArrayList<>();
        for(Tile t:tiles.values()){
            if(hiddenCards && !t.window.isVisible()){retry.add(t);continue;}
            Rectangle r=t.data.frame();Rectangle bigger=new Rectangle(r);bigger.grow(6,6);
            if(screen(center(r),current).contains(r) && occupied.stream().noneMatch(bigger::intersects)){
                show(t,r.getLocation());occupied.add(r);
            } else later.add(t);
        }
        later.addAll(retry);
        hiddenCards=false;
        for(Tile t:later){
            Rectangle r=t.data.frame();
            Point p=new FreePlacement(screen(center(r),current),r.getSize(),occupied,List.of()).nearest(r.getLocation());
            if(p==null){
                hiddenCards=true;t.window.setVisible(false);selection.remove(t);t.surface.selected=false;
                owner.status("Ekran dolu. Yer açılınca kartlar tekrar gösterilecek.");
            }
            else {show(t,p);occupied.add(t.data.frame());}
        }
    }
    void show(Tile t,Point p){
        if(!p.equals(t.data.point)){t.data.point=new Point(p);owner.changed();}
        t.window.setBounds(t.data.frame());if(!t.window.isVisible())t.window.setVisible(true);
    }
    private Tile install(Board.Item item) {
        JDialog w=new JDialog((Window)null,Dialog.ModalityType.MODELESS);
        w.setUndecorated(true);w.setType(Window.Type.UTILITY);w.setDefaultCloseOperation(WindowConstants.DO_NOTHING_ON_CLOSE);
        transparent(w);w.setAutoRequestFocus(false);
        JComponent view=Cards.create(item.kind,item.content,owner::changed,false);
        Cards.Surface surface=new Cards.Surface(view,item.surface);
        w.setContentPane(surface);w.setBounds(item.frame());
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
            ghost.add(new JLabel(new ImageIcon(image)));ghost.setSize(Cards.size(kind));
            ghostKind=kind;
            if(owner.frame.getGraphicsConfiguration().getDevice().isWindowTranslucencySupported(GraphicsDevice.WindowTranslucency.TRANSLUCENT))owner.frame.setOpacity(.08f);
        }
        positionGhost(where);
    }
    private void positionGhost(Point where){
        ghostCursor=where;
        Rectangle monitor=ghostScreen!=null && ghostScreen.contains(where)?ghostScreen:screen(where);
        Dimension size=Cards.size(ghostKind);
        if(!monitor.equals(ghostScreen)){
            ghostScreen=monitor;ghostMap=new FreePlacement(monitor,size,taken(List.of()),List.of());
        }
        Point point=ghostMap.nearest(proposed(where,size));
        if(point!=null)ghost.setLocation(point);ghost.setVisible(point!=null);
    }
    void cancel(){
        owner.gallery.cancelPointer();
        if(ghost!=null){ghost.dispose();ghost=null;ghostScreen=null;ghostCursor=null;ghostMap=null;ghostKind=null;owner.frame.setOpacity(1f);}
        if(drag!=null){disarm();drag.finish(false);}
        drag=null;press=null;pressedButton=null;anchor=null;
        if(pendingLayout)reflow();
    }
    void add(String kind,Point where) {
        if(where!=null && !kind.equals(ghostKind))return;
        cancel();finishArrange();
        refreshIcons();
        Rectangle desk=screen(where==null?center(owner.frame.getBounds()):where);
        Dimension size=Cards.size(kind);
        Point p=where==null?new Point(desk.x+20,desk.y+20):proposed(where,size);
        Point available=new FreePlacement(desk,size,taken(List.of()),List.of()).nearest(p);
        if(available==null){owner.status("Bu ekranda yeterli boş alan yok.");return;}
        var item=new Board.Item(kind,available);
        owner.board.items.add(item);Tile t=install(item);show(t,available);
        owner.changed();owner.gallery.refresh();
        if(where!=null)owner.hideCatalog();
        else {t.window.toFront();owner.status(Cards.name(kind)+" eklendi. Ayarlar için karta sağ tıkla.");}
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
                    g.drawString("Kartları çerçeveyle seç, sonra birlikte taşı.    Sağ tık ile çık.",(getWidth()-376)/2,43);g.dispose();
                }
            };
            sheet.setContentPane(overlay);sheet.setBounds(screen);sheet.setAlwaysOnTop(true);
            sheets.add(sheet);sheet.setVisible(true);
        }
    }
    void finishArrange(){sheets.forEach(Window::dispose);sheets.clear();}
    void undo() {
        if(undo==null){owner.status("Geri alınacak taşıma yok.");return;}
        for(var e:undo.entrySet())if(tiles.containsKey(e.getKey().window))e.getKey().data.point=e.getValue();
        undo=null;reflow();owner.changed();
    }
    private final class Move {
        final Map<Tile,Point> original=new LinkedHashMap<>();
        final List<Rectangle> members=new ArrayList<>();
        Rectangle box,monitor;
        FreePlacement map;
        Point at,lastCursor;
        Move(Tile source) {
            refreshIcons();
            Rectangle area=screen(center(source.data.frame()));
            for(Tile tile:tiles.values())if(tile==source || (selection.contains(source)&&selection.contains(tile)&&!tile.data.locked&&area.contains(tile.data.frame()))){
                original.put(tile,new Point(tile.data.point));
                box=box==null?tile.data.frame():box.union(tile.data.frame());
                tile.window.setAlwaysOnTop(true);
            }
            for(Tile tile:original.keySet()){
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
                monitor=screen(cursor);
                map=new FreePlacement(monitor,box.getSize(),taken(original.keySet()),members);
            }
            at=map.nearest(new Point(box.x+cursor.x-anchor.x,box.y+cursor.y-anchor.y));
            Point result=at==null?box.getLocation():at;
            original.forEach((t,p)->t.window.setLocation(p.x+result.x-box.x,p.y+result.y-box.y));
        }
        void finish(boolean commit) {
            original.forEach((t,p)->{
                t.window.setAlwaysOnTop(false);
                if(commit&&at!=null)t.data.point=new Point(p.x+at.x-box.x,p.y+at.y-box.y);
                else t.window.setLocation(p);
            });
            if(commit)refreshIcons();
            if(commit&&at!=null){undo=original;owner.changed();}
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
            if(CardGestures.owns(e))return;
            if(!selection.contains(tile))select(Set.of());
            press=tile;anchor=e.getLocationOnScreen();pressedButton=component instanceof AbstractButton b?b:null;
        } else if(press==tile && e.getID()==MouseEvent.MOUSE_DRAGGED){
            Point p=e.getLocationOnScreen();
            if(drag==null && p.distance(anchor)>=5){drag=new Move(press);selectionQueue.dragged();}
            if(drag!=null){
                disarm();
                drag.update(p);e.consume();
            }
        } else if(press==tile&&e.getID()==MouseEvent.MOUSE_RELEASED){
            if(drag!=null){
                disarm();
                drag.update(e.getLocationOnScreen());drag.finish(true);drag=null;e.consume();
                if(hiddenCards)pendingLayout=true;
            }
            press=null;pressedButton=null;anchor=null;if(pendingLayout)reflow();
        }
    }
    void menu(Tile t,MouseEvent e) {
        JPopupMenu popup=new JPopupMenu();
        java.util.function.BiConsumer<String,Runnable> entry=(name,action)->popup.add(name).addActionListener(ev->action.run());
        entry.accept("Kataloğu aç",owner::showCatalog);
        entry.accept("Toplu seç",this::arrange);
        entry.accept(t.data.locked?"Kilidi aç":"Konumu kilitle",()->{t.data.locked=!t.data.locked;select(Set.of());owner.changed();});
        if(t.data.kind.equals("timer"))entry.accept(t.data.compact?"Geniş · 2 × 1":"Kare · 1 × 1",()->{
            t.data.compact=!t.data.compact;
            Point p=new FreePlacement(screen(center(t.window.getBounds())),t.data.size(),taken(List.of(t)),List.of()).nearest(t.data.point);
            if(p==null){t.data.compact=!t.data.compact;Toolkit.getDefaultToolkit().beep();return;}
            show(t,p);owner.changed();if(hiddenCards)reflow();
        });
        JMenu styles=new JMenu("Görünüm");popup.add(styles);
        String[] names={"Gece camı","Saydam","Koyu"};
        for(int i=0;i<3;i++){int style=i;styles.add(names[i]).addActionListener(ev->{t.data.surface=style;t.surface.style=style;t.surface.repaint();owner.changed();});}
        entry.accept("Geri al",this::undo);
        popup.addSeparator();
        entry.accept("Kartı kaldır…",()->{
            if(JOptionPane.showConfirmDialog(t.window,"Bu kart ve ayarları kaldırılsın mı?","Orbit",JOptionPane.YES_NO_OPTION)!=JOptionPane.YES_OPTION)return;
            tiles.remove(t.window);owner.board.items.remove(t.data);selection.remove(t);undo=null;
            Cards.dispose(t.data.kind,t.view);t.window.dispose();reflow();owner.changed();owner.gallery.refresh();
        });
        popup.show(e.getComponent(),e.getX(),e.getY());
    }
    void stop(){
        monitorTimer.stop();
        selectionQueue.uninstall();
        closed=true;cancel();finishArrange();worker.shutdownNow();Toolkit.getDefaultToolkit().removeAWTEventListener(this);
        for(Tile t:tiles.values()){if(!Cards.time.contains(t.data.kind))Cards.dispose(t.data.kind,t.view);t.window.dispose();}
    }
}
