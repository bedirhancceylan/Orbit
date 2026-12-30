package orbit;

import java.awt.*;
import java.awt.event.*;
import java.awt.geom.*;
import java.awt.image.BufferedImage;
import java.util.*;
import java.util.List;
import javax.swing.*;

final class Gallery extends JPanel {
    interface Host {
        void addCard(String kind,Point where);
        void ghost(String kind,Point where,BufferedImage image);
        void cancel();
        void favorite(String kind);
        void arrange();
        void undo();
        void silence();
        void icons(boolean on);
        void autoShift(boolean on);
        default void reduceMotion(boolean on) {}
        default void friends() {}
        void hideCatalog();
        void exit();
    }
    private static final Color text=new Color(0xf4f5f7),mint=new Color(0xa2ead5),tint=new Color(0x223e3c),
        control=new Color(0x282b32),line=new Color(0x30333c);
    final Host host;
    final Board board;
    final JLabel status=new JLabel(" ");
    final JLabel title=new JLabel();
    final JTextField query=new JTextField();
    final Shelf grid=new Shelf();
    final JPanel rail=new JPanel();
    final Map<String,JButton> filters=new LinkedHashMap<>();
    private final JScrollPane catalog=scroll(grid);
    private final JLabel hint=new JLabel();
    private final javax.swing.Timer motion=new javax.swing.Timer(16,e->animate());
    private final List<Cover> covers=new ArrayList<>();
    private MouseAdapter pointer;
    private String previous="";
    String active="Seçki";
    boolean hasPointer(){return pointer!=null;}
    void cancelPointer(){pointer=null;}
    private static Font font(int weight,int size){return new Font("Dialog",weight,size);}
    private static void pad(JComponent c,int v,int h){c.setBorder(BorderFactory.createEmptyBorder(v,h,v,h));}
    static JButton button(String name,Runnable task){
        JButton b=new JButton(name){
            @Override protected void paintComponent(Graphics g0){
                Graphics2D g=(Graphics2D)g0.create();Cards.quality(g);
                Color c=getBackground();
                g.setColor(getModel().isPressed()?c.darker():getModel().isRollover()?c.brighter():c);
                int r=Math.min(getWidth()==getHeight()?getWidth():20,getHeight());
                g.fillRoundRect(0,0,getWidth(),getHeight(),r,r);
                if(isFocusOwner()){
                    g.setColor(text);g.setStroke(new BasicStroke(1.5f));
                    g.drawRoundRect(1,1,getWidth()-3,getHeight()-3,r,r);
                }
                super.paintComponent(g);
                if(this.getClientProperty("count") instanceof Integer count){
                    g.setColor(getForeground());g.setFont(font(Font.PLAIN,12));
                    String s=Integer.toString(count);
                    g.drawString(s,getWidth()-11-g.getFontMetrics().stringWidth(s),(getHeight()+9)/2);
                }
                g.dispose();
            }
        };
        b.setUI(new javax.swing.plaf.basic.BasicButtonUI());
        b.setForeground(text);b.setBackground(control);b.setFont(font(Font.BOLD,12));
        b.setContentAreaFilled(false);b.setOpaque(false);b.setFocusPainted(false);b.setRolloverEnabled(true);
        b.setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));pad(b,8,11);b.addActionListener(e->task.run());return b;
    }
    static JButton glyph(String icon,String label,Runnable task){
        JButton b=button("",task);b.setIcon(new Glyph(icon,18));pad(b,0,0);
        b.setPreferredSize(new Dimension(32,32));b.getAccessibleContext().setAccessibleName(label);b.setToolTipText(label);return b;
    }
    static JPanel plain(LayoutManager layout){JPanel p=new JPanel(layout);p.setOpaque(false);return p;}
    static String normalized(String text){
        return java.text.Normalizer.normalize(text.toLowerCase(Locale.ROOT).replace('ı','i'),java.text.Normalizer.Form.NFD)
            .replaceAll("\\p{M}+","").trim();
    }
    private static JButton nav(String name,Runnable task){
        var b=button(name,task);
        b.setHorizontalAlignment(SwingConstants.LEADING);b.setAlignmentX(0);
        b.setIcon(new Glyph(name,17));b.setIconTextGap(11);
        b.setMaximumSize(new Dimension(350,32));b.setPreferredSize(new Dimension(182,32));
        b.setFont(font(Font.PLAIN,13));b.setForeground(Cards.muted);b.setBackground(Cards.side);return b;
    }
    private JPanel sidebar(){
        JPanel left=new JPanel(new BorderLayout(0,11));left.setBackground(Cards.side);
        left.setBorder(BorderFactory.createCompoundBorder(BorderFactory.createMatteBorder(0,0,0,1,line),
            BorderFactory.createEmptyBorder(16,13,8,11)));
        JLabel logo=new JLabel("Orbit",new ImageIcon(new java.awt.image.BaseMultiResolutionImage(
            Cards.icon(36),Cards.icon(54),Cards.icon(72),Cards.icon(108))),SwingConstants.LEFT);
        logo.setIconTextGap(10);pad(logo,4,8);
        logo.setForeground(text);logo.setFont(font(Font.BOLD,24));left.add(logo,BorderLayout.NORTH);
        rail.setLayout(new BoxLayout(rail,BoxLayout.Y_AXIS));rail.setOpaque(false);
        var choices=new LinkedHashSet<>(List.of("Seçki","Tümü","Favoriler","Masaüstünde","Ders","Günlük","Saat ve sayaç","Çalışma alanı"));
        for(String k:Cards.list)if(!Ink.secondary.contains(k))choices.add(Cards.category(k));
        for(String f:choices){
            if(f.equals("Ders")){
                var head=new JLabel("Kategoriler");head.setFont(font(Font.BOLD,11));head.setForeground(Cards.muted);
                head.setBorder(BorderFactory.createEmptyBorder(17,11,9,0));rail.add(head);
            }
            JButton b=nav(f,()->{active=f;query.setText("");refresh();});
            filters.put(f,b);rail.add(b);rail.add(Box.createVerticalStrut(2));
        }
        left.add(scroll(rail),BorderLayout.CENTER);
        var commands=plain(new GridLayout(0,1,0,2));
        commands.setBorder(BorderFactory.createCompoundBorder(BorderFactory.createMatteBorder(1,0,0,0,line),
            BorderFactory.createEmptyBorder(9,0,0,0)));
        commands.add(nav("Arkadaşlar",host::friends));
        commands.add(nav("Alarmları sustur",host::silence));
        JButton preferences=nav("Ayarlar",()->{});
        var settings=new JPopupMenu();
        var placement=new JMenu("Yerleşim");
        var protect=new JCheckBoxMenuItem("Simgeleri koru",board.protectIcons);
        protect.setToolTipText("Ekleme veya taşıma sırasında simgelere yer bırak.");
        protect.addActionListener(e->host.icons(protect.isSelected()));
        var shift=new JCheckBoxMenuItem("Dosyalar taşındığında widget’ları kaydır",board.autoShift);
        shift.setToolTipText("Bir simgeyle çakışan kilitsiz kartları geçici olarak kaydır.");
        shift.addActionListener(e->host.autoShift(shift.isSelected()));
        placement.add(protect);placement.add(shift);settings.add(placement);
        var reduce=new JCheckBoxMenuItem("Hareketi azalt",board.reduceMotion);
        reduce.addActionListener(e->host.reduceMotion(reduce.isSelected()));settings.add(reduce);
        settings.addSeparator();
        settings.add("Kataloğu gizle").addActionListener(e->host.hideCatalog());
        settings.add("Orbit’ten çık").addActionListener(e->host.exit());
        preferences.setComponentPopupMenu(settings);
        preferences.addActionListener(e->settings.show(preferences,0,-settings.getPreferredSize().height));
        commands.add(preferences);
        left.add(commands,BorderLayout.SOUTH);left.setPreferredSize(new Dimension(216,650));return left;
    }
    private JPanel header(){
        var header=plain(new BorderLayout(0,16));
        var bar=plain(new BorderLayout(12,0));
        query.setOpaque(false);query.setForeground(text);query.setCaretColor(text);query.setSelectionColor(tint);query.setSelectedTextColor(mint);
        query.setFont(font(Font.PLAIN,14));pad(query,7,0);query.setToolTipText("Widget ara  ·  Ctrl+F");
        query.getAccessibleContext().setAccessibleName("Widget ara");
        JPanel search=new JPanel(new BorderLayout(9,0)){
            protected void paintComponent(Graphics graphics){
                var g=(Graphics2D)graphics.create();Cards.quality(g);g.setColor(control);g.fillRoundRect(0,0,getWidth(),getHeight(),22,22);
                if(query.isFocusOwner()){g.setColor(mint);g.drawRoundRect(0,0,getWidth()-1,getHeight()-1,22,22);}
                g.dispose();
            }
        };
        query.addFocusListener(new FocusAdapter(){
            public void focusGained(FocusEvent e){search.repaint();}
            public void focusLost(FocusEvent e){search.repaint();}
        });
        search.setOpaque(false);pad(search,2,11);
        var lens=new JLabel(new Glyph("Ara",18));lens.setForeground(Cards.muted);
        var clear=glyph("Kaldır","Aramayı temizle",()->{query.setText("");query.requestFocusInWindow();});clear.setVisible(false);
        clear.setPreferredSize(new Dimension(26,26));
        search.add(lens,BorderLayout.WEST);search.add(query);search.add(clear,BorderLayout.EAST);bar.add(search);
        Tools.listen(query,()->{clear.setVisible(!query.getText().isEmpty());refresh();});
        query.registerKeyboardAction(e->query.setText(""),KeyStroke.getKeyStroke("ESCAPE"),WHEN_FOCUSED);
        JPanel actions=plain(new FlowLayout(FlowLayout.RIGHT,7,0));
        var undo=glyph("Geri al","Son hareketi geri al  ·  Ctrl+Z",host::undo);undo.setPreferredSize(new Dimension(38,38));actions.add(undo);
        JButton select=button("Toplu seç",host::arrange);select.setIcon(new Glyph("Toplu seç",17));select.setIconTextGap(8);
        select.setBackground(mint);select.setForeground(Cards.bg);select.setPreferredSize(new Dimension(122,38));actions.add(select);
        bar.add(actions,BorderLayout.EAST);header.add(bar,BorderLayout.NORTH);
        var heading=plain(new BorderLayout(14,0));
        title.setFont(font(Font.BOLD,25));title.setForeground(text);heading.add(title);
        hint.setFont(font(Font.PLAIN,12));hint.setForeground(Cards.muted);pad(hint,0,10);heading.add(hint,BorderLayout.EAST);
        header.add(heading);return header;
    }
    Gallery(Board board,Host host) {
        super(new BorderLayout());this.host=host;this.board=board;Ink.reduced=board.reduceMotion;setBackground(Cards.bg);
        add(sidebar(),BorderLayout.WEST);
        JPanel content=plain(new BorderLayout(0,13));content.setBorder(BorderFactory.createEmptyBorder(20,26,2,16));
        content.add(header(),BorderLayout.NORTH);content.add(catalog);
        status.setFont(font(Font.PLAIN,12));status.setForeground(Cards.muted);content.add(status,BorderLayout.SOUTH);
        add(content);motion.setCoalesce(true);
        addHierarchyListener(e->{if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)!=0)syncMotion();});
        catalog.getViewport().addChangeListener(e->syncMotion());
        registerKeyboardAction(e->{query.requestFocusInWindow();query.selectAll();},KeyStroke.getKeyStroke(KeyEvent.VK_F,InputEvent.CTRL_DOWN_MASK),WHEN_IN_FOCUSED_WINDOW);
        refresh();
    }
    private static JScrollPane scroll(JComponent c){
        var sp=new JScrollPane(c,ScrollPaneConstants.VERTICAL_SCROLLBAR_AS_NEEDED,ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
        sp.setOpaque(false);sp.getViewport().setOpaque(false);sp.setBorder(null);sp.getVerticalScrollBar().setUnitIncrement(30);
        sp.getVerticalScrollBar().setPreferredSize(new Dimension(8,8));return sp;
    }
    private boolean belongs(String k,String section){
        return switch(section) {
            case "Seçki"->Ink.pick(k);
            case "Tümü"->true;
            case "Favoriler"->board.stars.contains(k);
            case "Masaüstünde"->board.items.stream().anyMatch(t->Ink.id(t).equals(k));
            case "Ders"->List.of("rhythm","nearby","pomodoro","timer","stopwatch","tasks","note","reading","calendar","calculator","countdown").contains(Ink.base(k));
            default->Cards.category(k).equals(section);
        };
    }
    List<String> results(String section,String key){
        boolean search=!key.isEmpty(),home=section.equals("Seçki");
        boolean full=List.of("Favoriler","Tümü","Masaüstünde").contains(section);
        return Ink.catalog.stream().filter(k->(search && home || belongs(k,section)) &&
            (search || full || !Ink.secondary.contains(k)) && (key.isEmpty() ||
            normalized(Cards.name(k)+" "+k+" "+Cards.category(k)+(k.equals("nearby")?" arkadaş arkadaşlar odak peer friends":Ink.base(k).equals("timer")?" timer süre sayaç":Ink.base(k).equals("pomodoro")?" ders odak mola":"")).contains(key))).toList();
    }
    private static final List<String> groups=List.of("Günlük ve sağlık","Çalışma alanı","Saat ve sayaç","Sistem","Araçlar ve finans","Geliştirme","Keyif ve görsel");
    private static String group(String k){
        if(k.equals("nearby")||k.equals("tasks")||k.equals("rhythm"))return "Çalışma alanı";
        if(k.equals("photo"))return "Günlük ve sağlık";
        return switch(Cards.category(k)){
            case "Günlük","Sağlık" -> "Günlük ve sağlık";
            case "Araçlar","Finans" -> "Araçlar ve finans";
            case "Keyif","3B ve görsel" -> "Keyif ve görsel";
            default -> Cards.category(k);
        };
    }
    void refresh(){
        if(hasPointer()){cancelPointer();host.cancel();}
        motion.stop();
        for(var entry:filters.entrySet()){
            String f=entry.getKey();JButton b=entry.getValue();boolean chosen=active.equals(f);
            b.setBackground(chosen?tint:Cards.side);b.setForeground(chosen?mint:Cards.muted);
            int count=results(f,"").size();b.putClientProperty("count",count);b.repaint();
            b.getAccessibleContext().setAccessibleName(f+", "+count+" widget"+(chosen?", seçili":""));
        }
        for(Cover cover:covers)cover.release();
        covers.clear();grid.removeAll();
        String key=normalized(query.getText());
        List<String> matches=results(active,key);
        grid.grouped=active.equals("Tümü")&&key.isEmpty();
        if(grid.grouped)matches=matches.stream().sorted(Comparator
                .comparingInt((String k)->groups.indexOf(group(k)))
                .thenComparingInt(k->-Cards.size(k).height)).toList();
        for(String k:matches)grid.add(tile(k));
        title.setText(active.equals("Seçki")&&!key.isEmpty()?"Arama sonuçları":active);
        hint.setText(matches.isEmpty()?"":"Örnek veriler    ·    Eklemek için sürükle");
        if(matches.isEmpty()){
            JPanel empty=plain(new GridBagLayout());
            var stack=plain(new GridLayout(0,1,0,9));
            var icon=new JLabel(new Glyph(!key.isEmpty()?"Ara":active,32));icon.setForeground(mint);stack.add(icon);
            stack.add(Tools.center(!key.isEmpty()?"Eşleşen widget yok":active.equals("Favoriler")?"Favorilerin burada görünecek":"Masaüstün henüz boş",18,text));
            stack.add(Tools.center(!key.isEmpty()?"Daha kısa bir ad dene.":active.equals("Favoriler")?"Bir widget’ın yıldızına tıkla.":"Bir widget’ı + ile ekle.",14,Cards.muted));
            stack.add(button(!key.isEmpty()?"Aramayı temizle":"Seçkiye git",()->{if(key.isEmpty())active="Seçki";query.setText("");refresh();}));
            empty.add(stack);grid.add(empty);
        }
        String position=active+"\n"+key;
        if(!position.equals(previous))catalog.getViewport().setViewPosition(new Point());
        if(!position.equals(previous))status.setText(" ");
        previous=position;grid.revalidate();grid.repaint();syncMotion();
    }

    // Pack short and square widgets without scaling a screenshot or cropping a tall card.
    final class Shelf extends JPanel implements Scrollable {
        boolean grouped;
        final Map<String,Integer> sections=new LinkedHashMap<>();
        Shelf(){super(null);setOpaque(false);}
        @Override protected void paintComponent(Graphics context){
            if(!grouped)return;
            Graphics2D g=(Graphics2D)context.create();Cards.quality(g);g.setFont(font(Font.BOLD,14));
            for(var section:sections.entrySet()){
                int y=section.getValue()+17;String name=section.getKey();
                g.setColor(Cards.muted);g.drawString(name,2,y);
                g.setColor(line);g.drawLine(g.getFontMetrics().stringWidth(name)+17,y-5,getWidth()-12,y-5);
            }
            g.dispose();
        }
        private Dimension arrange(boolean place){
            int width=Math.max(1,getParent()==null?800:getParent().getWidth());
            int gap=22,cols=Math.max(1,Math.min(5,(width+gap)/(active.equals("Seçki")?345:297)));
            int slot=Math.min(470,(width-9+gap)/cols-gap);
            slot=Math.max(1,slot);
            int margin=Math.max(0,(width-9-cols*slot-(cols-1)*gap)/2);
            int[] heights=new int[cols];String current="";if(place)sections.clear();
            for(int i=0;i<getComponentCount();i++){
                Component tile=getComponent(i);
                if(covers.isEmpty()){
                    if(place)tile.setBounds(0,0,width,280);
                    return new Dimension(width,280);
                }
                if(grouped&&!current.equals(group(covers.get(i).key))){
                    current=group(covers.get(i).key);
                    int y=Arrays.stream(heights).max().orElse(0)+(i>0?4:0);
                    if(place)sections.put(current,y);
                    Arrays.fill(heights,y+30);
                }
                int col=0;
                for(int j=1;j<cols;j++)if(heights[j]<heights[col])col=j;
                Dimension natural=Cards.size(covers.get(i).key);
                int height=(int)Math.round((double)slot*natural.height/natural.width)+39;
                if(place)tile.setBounds(margin+col*(slot+gap),heights[col],slot,height);
                heights[col]+=height+18;
            }
            return new Dimension(width,Arrays.stream(heights).max().orElse(0));
        }
        @Override public Dimension getPreferredSize(){return arrange(false);}
        @Override public void doLayout(){arrange(true);syncMotion();}
        public Dimension getPreferredScrollableViewportSize(){return new Dimension(780,530);}
        public int getScrollableUnitIncrement(Rectangle r,int axis,int direction){return 29;}
        public int getScrollableBlockIncrement(Rectangle r,int axis,int direction){return Math.max(29,r.height-70);}
        public boolean getScrollableTracksViewportWidth(){return true;}
        public boolean getScrollableTracksViewportHeight(){return false;}
    }

    private boolean canAnimate(){
        Window w=SwingUtilities.getWindowAncestor(this);
        return !Ink.reduced && isShowing() && (!(w instanceof Frame f) || (f.getExtendedState()&Frame.ICONIFIED)==0);
    }
    void syncMotion(){
        if(!canAnimate()){motion.stop();for(Cover cover:covers)cover.last=0;return;}
        Rectangle visible=catalog.getViewport().getViewRect();
        int automatic=0;boolean needed=false;
        for(Cover cover:covers){
            Rectangle bounds=cover.getParent().getBounds();
            bounds.height=Math.max(0,bounds.height-39);
            boolean here=visible.intersects(bounds);
            boolean hot=cover.hover||cover.isFocusOwner();
            cover.live=here && cover.motionCapable && (hot||cover.ambient && automatic++<2);
            cover.target=here&&hot?1:0;
            needed|=cover.live || cover.target!=cover.lift;
            if(!here)cover.release();
        }
        if(needed&&!motion.isRunning())motion.start();
        else if(!needed)motion.stop();
    }
    private void animate(){
        if(!canAnimate()){motion.stop();for(Cover cover:covers)cover.last=0;return;}
        long now=System.nanoTime();boolean needed=false;
        for(Cover cover:covers){
            if(!cover.live && cover.lift==cover.target){cover.last=0;continue;}
            long delta=cover.last==0?0:Math.min(60_000_000L,now-cover.last);
            cover.last=now;
            if(cover.live)cover.ms+=delta/1e6;
            cover.lift+=(cover.target-cover.lift)*(1-Math.exp(-delta/48_000_000.));
            if(Math.abs(cover.target-cover.lift)<.002)cover.lift=cover.target;
            cover.repaint();needed|=cover.live || cover.target!=cover.lift;
        }
        if(!needed)motion.stop();
    }
    private final class Cover extends JComponent {
        final String key;
        final boolean motionCapable,ambient;
        boolean hover,live;
        long last;
        double lift,target,ms;
        Cards.Surface demo;
        Cover(String k){
            key=k;
            String kind=Ink.base(k);
            ambient=Set.of("timer","music","stopwatch","breathe","cube","stars","clock","weather").contains(kind)||k.equals("ink.limits");
            motionCapable=ambient||kind.equals("nearby")||kind.equals("pomodoro")||kind.equals("cpu")||kind.equals("water");
            setFocusable(true);setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
            getAccessibleContext().setAccessibleName(Cards.name(k)+" · Masaüstüne ekle");
            setToolTipText("Masaüstüne sürükle veya çift tıkla");
            addFocusListener(new FocusAdapter(){
                public void focusGained(FocusEvent e){scrollRectToVisible(new Rectangle(0,0,getWidth(),getHeight()));syncMotion();repaint();}
                public void focusLost(FocusEvent e){syncMotion();repaint();}
            });
            addMouseListener(new MouseAdapter(){
                public void mouseEntered(MouseEvent e){hover=true;syncMotion();repaint();}
                public void mouseExited(MouseEvent e){hover=false;syncMotion();repaint();}
            });
            registerKeyboardAction(e->host.addCard(key,null),KeyStroke.getKeyStroke("ENTER"),WHEN_FOCUSED);
        }
        @Override public javax.accessibility.AccessibleContext getAccessibleContext(){
            if(accessibleContext==null)accessibleContext=new AccessibleJComponent(){
                public javax.accessibility.AccessibleRole getAccessibleRole(){return javax.accessibility.AccessibleRole.PUSH_BUTTON;}
            };
            return accessibleContext;
        }
        void release(){
            if(demo!=null){Cards.dispose(key,(JComponent)demo.getComponent(0));demo=null;}
            last=0;
        }
        @Override protected void paintComponent(Graphics context){
            if(demo==null)demo=Cards.sample(key);
            JComponent sample=(JComponent)demo.getComponent(0);
            sample.putClientProperty("ink.demo",(long)ms);
            Graphics2D g=(Graphics2D)context.create();Cards.quality(g);
            int w=getWidth(),h=getHeight();
            double ratio=Math.min((double)w/demo.getWidth(),(double)h/demo.getHeight());
            double inset=Ink.reduced?0:1.5*(1-lift);
            ratio*=Math.max(0,1-2*inset/w);
            g.translate((w-ratio*demo.getWidth())/2,(h-ratio*demo.getHeight())/2);
            g.scale(ratio,ratio);demo.printAll(g);
            if(isFocusOwner()||hover||lift>0){
                g.setColor(new Color(162,234,213,isFocusOwner()?255:Ink.reduced?130:(int)(153*lift)));
                g.setStroke(new BasicStroke(isFocusOwner()?2.5f:1.5f));g.draw(demo.outline(1.6));
            }
            g.dispose();
        }
    }
    private JPanel tile(String k){
        JPanel tile=plain(new BorderLayout(0,7));
        Cover cover=new Cover(k);covers.add(cover);
        var drag=new MouseAdapter(){
            Point start;boolean dragging;BufferedImage ghost;
            public void mousePressed(MouseEvent e){if(SwingUtilities.isLeftMouseButton(e)){pointer=this;start=e.getLocationOnScreen();dragging=false;ghost=null;}}
            public void mouseDragged(MouseEvent e){
                if(pointer==this && start!=null && (dragging || start.distance(e.getLocationOnScreen())>=5)){
                    dragging=true;if(ghost==null)ghost=Cards.preview(k,2);
                    host.ghost(k,e.getLocationOnScreen(),ghost);
                }
            }
            public void mouseReleased(MouseEvent e){
                if(pointer!=this || start==null || !SwingUtilities.isLeftMouseButton(e))return;
                cancelPointer();ghost=null;
                start=null;if(dragging)host.addCard(k,e.getLocationOnScreen());
                else if(e.getClickCount()==2)host.addCard(k,null);
                dragging=false;
            }
        };
        cover.addMouseListener(drag);cover.addMouseMotionListener(drag);tile.add(cover);
        var under=plain(new BorderLayout(5,0));pad(under,0,4);
        String name=Ink.base(k).equals("cpu")&&Ink.pick(k)?"CPU ve bellek":Cards.name(Ink.base(k));
        var label=new JLabel(name);label.setForeground(text);label.setFont(font(Font.BOLD,14));
        label.addMouseListener(drag);label.addMouseMotionListener(drag);
        var names=plain(new BorderLayout(8,0));names.add(label);
        if(Ink.supports(Ink.base(k)) && (!active.equals("Seçki")||!query.getText().isBlank())){
            var face=new JLabel(Ink.pick(k)?"Ink":"Klasik");face.setFont(font(Font.PLAIN,12));face.setForeground(Cards.muted);names.add(face,BorderLayout.EAST);
        }
        under.add(names);var row=plain(new GridLayout(1,2,7,0));
        boolean favorite=board.stars.contains(k);
        var star=glyph(favorite?"Yıldız":"Favoriler",name+(favorite?" · Favorilerden çıkar":" · Favorilere ekle"),()->host.favorite(k));
        star.setBackground(Cards.bg);star.setForeground(favorite?new Color(0xffdb88):Cards.muted);row.add(star);
        var plus=glyph("Ekle",name+" · Masaüstüne ekle",()->host.addCard(k,null));plus.setBackground(tint);plus.setForeground(mint);row.add(plus);
        under.add(row,BorderLayout.EAST);tile.add(under,BorderLayout.SOUTH);return tile;
    }
}
