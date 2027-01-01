package orbit;

import java.awt.*;
import java.awt.event.*;
import java.awt.image.BufferedImage;
import java.io.*;
import java.nio.*;
import java.nio.file.*;
import java.util.*;
import java.util.List;
import java.util.concurrent.*;
import javax.imageio.ImageIO;
import javax.swing.*;
import javax.swing.plaf.basic.BasicScrollBarUI;
import javax.swing.plaf.basic.BasicTextFieldUI;
import javax.swing.text.JTextComponent;

/** Windows entry point. All model changes are made on the Swing event thread. */
public final class Orbit implements Gallery.Host {
    final Board board;
    final Gallery gallery;
    JFrame frame;
    WindowsDesktop desktop;
    private TrayIcon tray;
    private Nearby nearby;
    private Writer writer;
    private boolean closing;
    private final ReleaseMenu releases;
    private Rectangle normalBounds;
    private final Color border=new Color(0x31343b);
    Orbit(Board board) {
        this.board=board;
        releases=new ReleaseMenu(this,ReleaseMenu.configuration());
        gallery=new Gallery(board,this);
        scrollbars(gallery);
        gallery.query.setUI(new BasicTextFieldUI(){
            @Override protected void paintSafely(Graphics graphics){
                super.paintSafely(graphics);
                if(!gallery.query.getText().isEmpty()||gallery.query.hasFocus())return;
                Graphics2D g=(Graphics2D)graphics.create();Cards.quality(g);g.setColor(Cards.muted);
                g.setFont(gallery.query.getFont().deriveFont(12f));
                g.drawString(Ui.t(gallery.active.equals("Masaüstünde")?"Ekli kartlarda ara":"Widget ara")+"     Ctrl + F",1,(gallery.query.getHeight()+9)/2);g.dispose();
            }
        });
    }
    private static void scrollbars(Container current){
        if(current instanceof JScrollPane pane){
            JScrollBar bar=pane.getVerticalScrollBar();bar.setOpaque(false);
            bar.setUI(new BasicScrollBarUI(){
                private JButton empty(){JButton b=new JButton();b.setPreferredSize(new Dimension());return b;}
                @Override protected JButton createDecreaseButton(int direction){return empty();}
                @Override protected JButton createIncreaseButton(int direction){return empty();}
                @Override protected void paintTrack(Graphics g,JComponent c,Rectangle r){}
                @Override protected void paintThumb(Graphics g,JComponent c,Rectangle r){
                    g.setColor(isThumbRollover()?Cards.muted:new Color(70,74,83));
                    g.fillRoundRect(r.x+2,r.y,Math.max(2,r.width-3),r.height,6,6);
                }
            });
            return;
        }
        for(Component child:current.getComponents())if(child instanceof Container sub)scrollbars(sub);
    }
    public static void main(String[] args) {
        if(args.length>0){
            // These paths are deliberately independent of user accounts, settings and Explorer.
            System.setProperty("java.awt.headless","true");
            try{
                if(args.length!=2)throw new IllegalArgumentException();
                command(args[0],Path.of(args[1]));
            }catch(Exception ex){
                System.err.println("Orbit doğrulama komutu tamamlanamadı. "+ex.getClass().getSimpleName());
                System.exit(1);
            }
            return;
        }
        if(GraphicsEnvironment.isHeadless())throw new IllegalStateException("Orbit bir Windows masaüstü gerektirir.");
        try{
            Ui.detect();
            SwingUtilities.invokeAndWait(()->Ui.activate(Ui.Mode.SYSTEM));
            String base=System.getenv("LOCALAPPDATA");
            if(base==null||base.isBlank()||!Path.of(base).isAbsolute())throw new IOException();
            Path home=Path.of(base).resolve("Orbit");
            Board data=open(home);
            if(data==null)return;
            TimeCards.initialize(home);
            SwingUtilities.invokeLater(()->{
                try{Ui.activate(data.language);new Orbit(data).start(home);}
                catch(RuntimeException ex){
                    JOptionPane.showMessageDialog(null,Ui.t("Masaüstü açılamadı. Orbit’i yeniden başlat."),"Orbit",JOptionPane.ERROR_MESSAGE);
                    System.exit(1);
                }
            });
        }catch(Exception ex){
            if(ex.getMessage()!=null&&ex.getMessage().startsWith("Orbit zaten"))
                JOptionPane.showMessageDialog(null,Ui.t("Orbit zaten açık. Bildirim alanındaki Orbit simgesine tıkla."),"Orbit",JOptionPane.INFORMATION_MESSAGE);
            else unreadable();
        }
    }
    /** Null when the person closes Orbit instead. An empty desk is only ever their own choice. */
    private static Board open(Path home)throws IOException{
        try{return new Board(home);}
        catch(Board.Unreadable damaged){
            Object[] choices={Ui.t("Boş masaüstüyle başla"),Ui.t("Son sürümü indir"),Ui.t("Kapat")};
            int choice=JOptionPane.showOptionDialog(null,
                Ui.t("Kart düzeni dosyası okunamadı, sağlam bir kopyası da yok.")+"\n"+
                Ui.t("Boş masaüstüyle başlarsan okunamayan dosya aynı klasörde saklanır."),
                "Orbit",JOptionPane.DEFAULT_OPTION,JOptionPane.ERROR_MESSAGE,null,choices,choices[2]);
            if(choice==1)download();
            return choice==0?new Board(home,true):null;
        }
    }
    /** Orbit cannot update itself here. A newer version may be the one that reads the workspace. */
    private static void unreadable(){
        Object[] choices={Ui.t("Son sürümü indir"),Ui.t("Kapat")};
        int choice=JOptionPane.showOptionDialog(null,
            Ui.t("Çalışma alanı açılamadı. Mevcut kayıtlar korundu. Yerel uygulama verileri klasörünü kontrol et."),
            "Orbit",JOptionPane.DEFAULT_OPTION,JOptionPane.ERROR_MESSAGE,null,choices,choices[1]);
        if(choice==0)download();
    }
    private static void download(){
        try{Desktop.getDesktop().browse(java.net.URI.create("https://github.com/bedirhancceylan/Orbit/releases/latest"));}
        catch(IOException|RuntimeException unavailable){/* The address stays on the page of the project. */}
    }
    void start(Path home){
        frame=new JFrame("Orbit");
        frame.setUndecorated(true);
        frame.setDefaultCloseOperation(WindowConstants.DO_NOTHING_ON_CLOSE);
        frame.setIconImages(List.of(Cards.icon(16),Cards.icon(32),Cards.icon(48),Cards.icon(128)));
        frame.setContentPane(content());
        Rectangle area=GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
        int w=Math.min(1160,area.width),h=Math.min(794,area.height);
        frame.setMinimumSize(new Dimension(Math.min(840,w),Math.min(525,h)));
        frame.setBounds(area.x+(area.width-w)/2,area.y+(area.height-h)/2,w,h);
        frame.addWindowListener(new WindowAdapter(){
            public void windowClosing(WindowEvent event){hideCatalog();}
            public void windowIconified(WindowEvent event){if(tray!=null)hideCatalog();gallery.syncMotion();}
            public void windowDeiconified(WindowEvent event){gallery.syncMotion();}
        });
        frame.addWindowFocusListener(new WindowAdapter(){
            public void windowGainedFocus(WindowEvent event){gallery.foreground(true);}
            public void windowLostFocus(WindowEvent event){gallery.foreground(false);}
        });
        writer=new Writer(board,()->status(Ui.t("Kaydedilemedi. Disk alanını ve klasör izinlerini kontrol et.")),
            (snapshot,ok)->{
                tell(false);
                if(!closing&&desktop!=null)for(var tile:desktop.tiles.values()){
                    if(tile.view() instanceof Tools.Card card)card.written(snapshot,tile.data().id,ok);
                }
            });
        desktop=new WindowsDesktop(this);
        tray=installTray();
        KeyboardFocusManager.getCurrentKeyboardFocusManager().addKeyEventDispatcher(this::shortcut);
        showCatalog();
        desktop.start();
        nearby=new Nearby(board,home);
        releases.start(home);
        // The damaged file gets its own name now, not at the next edit.
        if(board.recovered())changed();
        new javax.swing.Timer(15000,e->Ui.zone()).start();
        Runtime.getRuntime().addShutdownHook(new Thread(()->{
            try {writer.finishPending();}catch(Exception ignored){/* normal quit reports write failures in the UI */}
        },"Orbit • son kayıt"));
        if(tray==null)status(Ui.t("Bildirim alanı kullanılamıyor. Küçültülen katalog görev çubuğunda kalır."));
    }
    /** What happened to a file that Orbit could not use, and where it is now. */
    static String told(Board.Kept file){
        String text=switch(file.reason()){
            case REPAIRED -> Ui.t("Kart düzeni dosyasının bir bölümü okunamadı. Okunabilen her şey açıldı.");
            case BACKUP -> Ui.t("Kart düzeni dosyası okunamadı. Şu tarihli son sağlam kopya açıldı:")+" "+
                Ui.input(false).format(file.since().toInstant().atZone(java.time.ZoneId.systemDefault()).toLocalDateTime());
            case EMPTY -> Ui.t("Kart düzeni dosyası okunamadı. Boş masaüstü açıldı.");
            case MISSING -> Ui.t("Kart düzeni dosyası bulunamadı. Boş masaüstü açıldı.");
            case REPLACED -> Ui.t("Kart düzeni dosyası Orbit açıkken değiştirildi. Ekrandaki düzen kaydedildi.");
        };
        String place=switch(file.reason()){
            case MISSING -> "Son sağlam kopya şu adla duruyor:";
            case REPLACED -> "Öteki dosya şu adla duruyor:";
            default -> "Dosyanın ilk hâli şu adla duruyor:";
        };
        return text+"\n"+Ui.t(place)+" "+file.name();
    }
    private JDialog told;
    /** Cards stay usable behind the message. Only on the way out it has to be closed first. */
    private void tell(boolean leaving){
        var files=board.kept();
        if(files.isEmpty())return;
        String text=String.join("\n\n",files.stream().map(Orbit::told).toList());
        if(leaving){JOptionPane.showMessageDialog(frame,text,"Orbit",JOptionPane.INFORMATION_MESSAGE);return;}
        status(text.replace('\n',' '));
        if(told!=null)told.dispose();
        told=new JOptionPane(text,JOptionPane.INFORMATION_MESSAGE).createDialog(frame,"Orbit");
        told.setModal(false);told.setVisible(true);
    }
    private boolean shortcut(KeyEvent e){
        if(e.getID()!=KeyEvent.KEY_PRESSED||!e.isControlDown()||e.isAltDown()||e.isShiftDown())return false;
        Component source=e.getComponent();
        Window target=source instanceof Window w?w:SwingUtilities.getWindowAncestor(source);
        if(target!=frame&&!desktop.tiles.containsKey(target))return false;
        // Whoever writes on a card keeps the keyboard there.
        if(target!=frame&&source instanceof JTextComponent)return false;
        if(e.getKeyCode()==KeyEvent.VK_Z&&(!(source instanceof JTextComponent)||source==gallery.query&&gallery.query.getText().isEmpty())){undo();return true;}
        if(e.getKeyCode()==KeyEvent.VK_F){showCatalog();gallery.query.requestFocusInWindow();gallery.query.selectAll();return true;}
        return false;
    }
    /** Same chrome for the interactive window and the headless catalog capture. */
    JPanel content(){
        JPanel pane=new JPanel(new BorderLayout());pane.setBackground(Cards.bg);
        pane.setBorder(BorderFactory.createLineBorder(border));pane.add(gallery);
        JPanel title=new JPanel(new BorderLayout());title.setBackground(Cards.side);title.setPreferredSize(new Dimension(0,34));
        JLabel caption=new CardStyle.Words("     Masaüstüm");Ui.bind(caption,"     Masaüstüm");caption.setForeground(Cards.muted);
        caption.setFont(CardStyle.font(Font.PLAIN,12));title.add(caption);
        JPanel buttons=Gallery.plain(new GridLayout(1,3,3,0));
        String[] names={"Küçült","Büyüt","Kaldır"},hints={"Küçült","Büyüt veya geri yükle","Kataloğu kapat"};
        for(int i=0;i<3;i++){
            JButton b=Gallery.glyph(names[i],hints[i],i==1?this::maximize:this::hideCatalog);
            b.setPreferredSize(new Dimension(44,32));b.setBorder(null);
            b.setBackground(title.getBackground());b.setForeground(Cards.muted);buttons.add(b);
        }
        releases.title(title,buttons);pane.add(title,BorderLayout.NORTH);
        MouseAdapter drag=new MouseAdapter(){
            Point grab;
            public void mousePressed(MouseEvent e){
                if(SwingUtilities.isLeftMouseButton(e))grab=SwingUtilities.convertPoint(caption,e.getPoint(),frame);
            }
            public void mouseDragged(MouseEvent e){
                if(grab==null||normalBounds!=null)return;
                Point p=e.getLocationOnScreen();Rectangle r=WindowsDesktop.screen(p);
                int x=Math.max(r.x+100-frame.getWidth(),Math.min(r.x+r.width-100,p.x-grab.x));
                int y=Math.max(r.y,Math.min(r.y+r.height-34,p.y-grab.y));
                frame.setLocation(x,y);
            }
            public void mouseReleased(MouseEvent e){grab=null;}
            public void mouseClicked(MouseEvent e){if(SwingUtilities.isLeftMouseButton(e)&&e.getClickCount()==2)maximize();}
        };
        caption.addMouseListener(drag);caption.addMouseMotionListener(drag);
        JPanel bottom=Gallery.plain(new BorderLayout());JLabel grip=new CardStyle.Words("  ◢ ");grip.setFont(CardStyle.font(Font.PLAIN,12));
        grip.setForeground(border.brighter());grip.setPreferredSize(new Dimension(26,14));
        grip.setCursor(Cursor.getPredefinedCursor(Cursor.SE_RESIZE_CURSOR));
        MouseAdapter size=new MouseAdapter(){
            Point start;Dimension initial;
            public void mousePressed(MouseEvent e){start=e.getLocationOnScreen();initial=frame.getSize();}
            public void mouseDragged(MouseEvent e){
                if(start==null||normalBounds!=null)return;
                Point p=e.getLocationOnScreen();Dimension min=frame.getMinimumSize();
                frame.setSize(Math.max(min.width,initial.width+p.x-start.x),Math.max(min.height,initial.height+p.y-start.y));
            }
            public void mouseReleased(MouseEvent e){start=null;}
        };
        grip.addMouseListener(size);grip.addMouseMotionListener(size);
        bottom.add(grip,BorderLayout.EAST);pane.add(bottom,BorderLayout.SOUTH);return pane;
    }
    private void maximize(){
        if(normalBounds==null){
            normalBounds=frame.getBounds();frame.setBounds(WindowsDesktop.screen(WindowsDesktop.center(normalBounds)));
        }else{frame.setBounds(normalBounds);normalBounds=null;}
    }
    private TrayIcon installTray(){
        if(!SystemTray.isSupported())return null;
        try{
            PopupMenu menu=new PopupMenu();
            MenuItem open=new MenuItem("Orbit’i aç"),group=new MenuItem("Toplu seç"),leave=new MenuItem("Orbit’ten çık");
            open.addActionListener(e->showCatalog());group.addActionListener(e->arrange());leave.addActionListener(e->exit());
            MenuItem mute=new MenuItem("Alarmları sustur");
            mute.addActionListener(e->silence());
            MenuItem peers=new MenuItem("Yakınlar");
            peers.addActionListener(e->friends());
            for(MenuItem item:new MenuItem[]{open,peers,group,mute,leave}){
                String key=item.getLabel();item.setLabel(Ui.t(key));
                Ui.on(gallery,()->item.setLabel(Ui.t(key)));
            }
            menu.add(open);menu.add(peers);menu.add(group);menu.add(mute);releases.tray(menu);menu.addSeparator();menu.add(leave);
            TrayIcon icon=new TrayIcon(Cards.icon(32),"Orbit",menu);icon.setImageAutoSize(true);
            icon.addMouseListener(new MouseAdapter(){
                public void mouseClicked(MouseEvent e){if(SwingUtilities.isLeftMouseButton(e))showCatalog();}
            });
            icon.addActionListener(e->showCatalog());SystemTray.getSystemTray().add(icon);return icon;
        }catch(AWTException|RuntimeException ex){return null;}
    }
    void status(String text){gallery.status.setText(text);gallery.status.setToolTipText(text);}
    void showCatalog(){
        if(closing)return;
        desktop.finishArrange();desktop.cancel();
        if(WindowsDesktop.screens().stream().noneMatch(r->r.intersects(frame.getBounds()))){
            frame.setLocationRelativeTo(null);normalBounds=null;
        }
        frame.setExtendedState(Frame.NORMAL);frame.setVisible(true);frame.toFront();frame.requestFocus();
        desktop.refreshIcons();
    }
    @Override public void hideCatalog(){
        desktop.cancel();
        if(tray!=null)frame.setVisible(false);
        else frame.setExtendedState(Frame.ICONIFIED);
    }
    @Override public void showCard(UUID id){desktop.showCard(id);}
    @Override public void addCard(String kind,Point where){desktop.add(kind,where);}
    @Override public void ghost(String kind,Point where,BufferedImage image){desktop.ghost(kind,where,image);}
    @Override public void cancel(){desktop.cancel();}
    @Override public void favorite(String kind){
        if(!board.stars.add(kind))board.stars.remove(kind);
        gallery.refresh();if(board.stars.contains(kind))gallery.starred(kind);changed();
    }
    @Override public void arrange(){desktop.arrange();}
    @Override public void undo(){desktop.cancel();desktop.undo();}
    @Override public void silence(){
        int count=0;
        for(var tile:desktop.tiles.values())if(TimeCards.silence(tile.view()))count++;
        status(count==0?Ui.t("Şu anda çalan alarm yok."):Ui.t("Alarmlar susturuldu."));
    }
    @Override public void icons(boolean on){
        board.protectIcons=on;changed();
        desktop.placementSettingsChanged();
        status(on?Ui.t("Yerleştirmede Explorer simgeleri korunuyor."):Ui.t("Yerleştirmede yalnızca kartlar korunuyor."));
    }
    @Override public void language(Ui.Mode mode){
        if(board.language==mode&&mode!=Ui.Mode.SYSTEM)return;
        board.language=mode;
        Ui.activate(mode);
        if(writer!=null)writer.schedule(board.snapshot());
    }
    @Override public void reduceMotion(boolean on) {
        board.reduceMotion=on;Ink.reduced=on||Ui.reduced();
        for(var tile:desktop.tiles.values()){
            var motion=ToolVisual.motion(tile.view());if(motion!=null)motion.sync();
        }
        NearbyCard.bind(nearby);gallery.refresh();changed();
    }
    @Override public void autoShift(boolean on){
        board.autoShift=on;changed();
        desktop.placementSettingsChanged();
        status(on?Ui.t("Çakışan kilitsiz kartlar geçici olarak kayacak."):Ui.t("Dosyalar taşındığında kartlar yerinde kalacak."));
    }
    @Override public void friends(){if(nearby!=null)nearby.open();}
    void changed(){
        if(!EventQueue.isDispatchThread()){EventQueue.invokeLater(this::changed);return;}
        if(!closing){writer.schedule(board.snapshot());if(nearby!=null)nearby.changed();}
    }
    @Override public void updates(JPopupMenu menu){releases.settings(menu);}
    @Override public void privacy(JPopupMenu menu){releases.privacy(menu);}
    boolean updateIdle(){
        if(closing||TimeCards.busyForUpdate()||UpdateGuard.busy(board)||TimeCards.history().unreadable())return false;
        // Cards are dialogs of their own and do not hold back an update.
        for(Window window:Window.getWindows())
            if(window instanceof Dialog && window.isShowing() && !desktop.tiles.containsKey(window))return false;
        for(var tile:desktop.tiles.values()){
            var view=tile.view();
            if(TimeCards.editing(view) || CardSheet.waiting(view) || view instanceof Tools.Card tool && tool.busy())return false;
        }
        return true;
    }
    boolean finishForUpdate(UpdateInstaller.Prepared prepared){
        if(!EventQueue.isDispatchThread()||!updateIdle())return false;
        try{
            Path data=UpdateGuard.home();
            prepared.layout().writable(data);
            desktop.cancel();desktop.finishArrange();
            writer.finishPending();
            // Study time up to this moment belongs to the history, the rest to the next start.
            TimeCards.checkpoint();
            if(!updateIdle() || !TimeCards.flushHistory())return false;
            var snapshot=board.snapshot();
            writer.schedule(snapshot);writer.finishPending();
            // A message about a kept file would be lost with this window.
            if(board.telling())return false;
            String saved=UpdateGuard.saved(data,snapshot);
            if(!updateIdle())return false;
            // No nested event loop from the last check through the approval.
            prepared.approve(saved);
        }catch(Exception error){return false;}
        closing=true;
        shutdown();
        return true;
    }
    @Override public void exit(){
        if(releases.installing()){showCatalog();status(ReleaseMenu.title(true,false,true));return;}
        if(closing)return;
        closing=true;desktop.cancel();desktop.finishArrange();
        try{
            TimeCards.checkpoint();
            writer.schedule(board.snapshot());
            writer.finishPending();
            tell(true);
            if(!TimeCards.flushHistory())throw new IOException(Ui.t("Çalışma geçmişi kaydedilemedi."));
        }catch(Exception ex){
            closing=false;showCatalog();
            if(JOptionPane.showConfirmDialog(frame,Ui.t("Son değişiklikler kaydedilemedi. Kaydetmeden çıkılsın mı?"),
                "Orbit",JOptionPane.YES_NO_OPTION)!=JOptionPane.YES_OPTION)return;
            closing=true;
        }
        shutdown();
    }
    private void shutdown(){
        releases.stop();
        if(nearby!=null)nearby.stop();
        desktop.stop();writer.close();
        if(tray!=null)SystemTray.getSystemTray().remove(tray);
        frame.dispose();
        try{board.close();}catch(IOException ignored){}
        System.exit(0);
    }

    /** Coalesce rapid edits. Only immutable snapshots reach the one I/O thread. */
    static final class Writer implements AutoCloseable {
        private final Board board;
        private final Runnable failed;
        private final java.util.function.BiConsumer<Properties,Boolean> completed;
        private final ScheduledThreadPoolExecutor queue=new ScheduledThreadPoolExecutor(1,r->{
            Thread t=new Thread(r,"Orbit • çalışma alanı");t.setDaemon(true);return t;
        });
        private ScheduledFuture<?> pending;
        private Properties latest;
        Writer(Board board,Runnable failed){this(board,failed,null);}
        Writer(Board board,Runnable failed,java.util.function.BiConsumer<Properties,Boolean> completed){
            this.board=board;this.failed=failed;this.completed=completed;queue.setRemoveOnCancelPolicy(true);
        }
        synchronized void schedule(Properties snapshot){
            if(queue.isShutdown())return;
            latest=snapshot;
            if(pending!=null)pending.cancel(false);
            pending=queue.schedule(()->{
                try{write(snapshot);}catch(IOException|RuntimeException ex){EventQueue.invokeLater(failed);}
            },240,TimeUnit.MILLISECONDS);
        }
        private void write(Properties data)throws IOException{
            try{board.save(data);}
            catch(IOException|RuntimeException failure){
                if(completed!=null)EventQueue.invokeLater(()->completed.accept(data,false));
                throw failure;
            }
            synchronized(this){if(latest==data)latest=null;}
            if(completed!=null)EventQueue.invokeLater(()->completed.accept(data,true));
        }
        void finishPending()throws Exception{
            Future<?> task;
            synchronized(this){
                if(queue.isShutdown()||latest==null)return;
                if(pending!=null)pending.cancel(false);
                Properties snapshot=latest;
                task=queue.submit(()->{write(snapshot);return null;});
            }
            task.get(8,TimeUnit.SECONDS);
        }
        @Override public synchronized void close(){
            if(pending!=null)pending.cancel(false);
            queue.shutdown();
        }
    }

    static void command(String option,Path output)throws Exception{
        // Refuse a pre-existing path, including a link. CREATE_NEW also closes
        // the race between rendering and opening the requested destination.
        if(Files.exists(output,LinkOption.NOFOLLOW_LINKS))throw new FileAlreadyExistsException(output.toString());
        switch(option){
            case "--icon" -> Files.write(output,iconBytes(),StandardOpenOption.CREATE_NEW);
            case "--self-test" -> {
                if(Orbit.class.getResource("/"+ReleaseInfo.STAMP)!=null && Files.isRegularFile(UpdateLayout.runningJar()))
                    ReleaseInfo.Stamp.read(UpdateLayout.runningJar());
                SwingUtilities.invokeAndWait(Orbit::checkPreviews);
                Files.writeString(output,"OK",StandardOpenOption.CREATE_NEW);
            }
            case "--preview" -> {
                Path scratch=Files.createTempDirectory("orbit-preview-");
                try(Board temp=new Board(scratch)){
                    BufferedImage page=new BufferedImage(1160,794,BufferedImage.TYPE_INT_ARGB);
                    SwingUtilities.invokeAndWait(()->{
                        JPanel pane=new Orbit(temp).content();pane.setSize(page.getWidth(),page.getHeight());Cards.layout(pane);
                        Graphics2D g=page.createGraphics();Cards.quality(g);pane.printAll(g);g.dispose();
                    });
                    Files.write(output,png(page),StandardOpenOption.CREATE_NEW);
                }finally{
                    Files.deleteIfExists(scratch.resolve("orbit.lock"));Files.deleteIfExists(scratch);
                }
            }
            default -> throw new IllegalArgumentException();
        }
    }
    static void checkPreviews(){
        if(Cards.list.isEmpty()||new HashSet<>(Cards.list).size()!=Cards.list.size())throw new IllegalStateException();
        for(String kind:Ink.catalog){
            BufferedImage image=Cards.preview(kind);Dimension size=Cards.size(kind);
            if(image.getWidth()!=size.width||image.getHeight()!=size.height)throw new IllegalStateException(kind);
            int visible=0;
            for(int x=2;x<size.width;x+=2)for(int y=2;y<size.height;y+=2){
                int rgb=image.getRGB(x,y);
                if((rgb>>>24)>128&&((rgb&255)>140||((rgb>>>8)&255)>140||((rgb>>>16)&255)>140))visible++;
            }
            if(visible<12)throw new IllegalStateException("Boş önizleme: "+kind);
        }
    }
    private static byte[] png(BufferedImage image)throws IOException{
        ByteArrayOutputStream buffer=new ByteArrayOutputStream();
        if(!ImageIO.write(image,"png",buffer))throw new IOException();
        return buffer.toByteArray();
    }
    static byte[] iconBytes()throws IOException{
        int[] sizes={16,20,24,32,40,48,64,128,256};
        int offset=6+16*sizes.length;
        List<byte[]> data=new ArrayList<>();
        for(int size:sizes)data.add(png(Cards.icon(size)));
        int total=offset+data.stream().mapToInt(a->a.length).sum();
        ByteBuffer ico=ByteBuffer.allocate(total).order(ByteOrder.LITTLE_ENDIAN);
        ico.putShort((short)0).putShort((short)1).putShort((short)sizes.length);
        for(int i=0;i<sizes.length;i++){
            int size=sizes[i],length=data.get(i).length;
            ico.put((byte)size).put((byte)size).putShort((short)0).putShort((short)1).putShort((short)32);
            ico.putInt(length).putInt(offset);offset+=length;
        }
        for(byte[] item:data)ico.put(item);
        return ico.array();
    }
}
