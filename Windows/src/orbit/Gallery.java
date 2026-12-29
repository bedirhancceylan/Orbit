package orbit;

import java.awt.*;
import java.awt.event.*;
import java.awt.geom.Path2D;
import java.awt.image.BufferedImage;
import java.util.*;
import java.util.List;
import javax.swing.*;
import javax.swing.event.*;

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
        void hideCatalog();
        void exit();
    }
    final Host host;
    final Board board;
    final JLabel status=new JLabel(" ");
    final JLabel title=new JLabel();
    final JTextField query=new JTextField();
    final JPanel grid=new JPanel(new GridLayout(0,3,16,18));
    final JPanel rail=new JPanel();
    final Map<String,BufferedImage> images=new HashMap<>();
    final Map<String,JButton> filters=new LinkedHashMap<>();
    String active="Seçki";
    private MouseAdapter pointer;
    boolean hasPointer(){return pointer!=null;}
    void cancelPointer(){pointer=null;}
    private static Font font(int weight,int size){return new Font("Dialog",weight,size);}
    private static void pad(JComponent c,int v,int h){c.setBorder(BorderFactory.createEmptyBorder(v,h,v,h));}
    static JButton button(String name,Runnable task){
        JButton b=new JButton(name){
            @Override protected void paintComponent(Graphics g0){
                var g=(Graphics2D)g0.create();Cards.quality(g);
                Color c=getBackground();
                g.setColor(getModel().isPressed()?c.darker():getModel().isRollover()?c.brighter():c);
                g.fillRoundRect(0,0,getWidth(),getHeight(),15,15);g.dispose();super.paintComponent(g0);
            }
        };
        b.setForeground(Color.WHITE);b.setBackground(new Color(43,45,64));b.setFont(font(Font.BOLD,12));
        b.setContentAreaFilled(false);b.setOpaque(false);b.setFocusPainted(false);b.setRolloverEnabled(true);
        b.setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));pad(b,8,11);b.addActionListener(e->task.run());return b;
    }
    static JPanel plain(LayoutManager layout){JPanel p=new JPanel(layout);p.setOpaque(false);return p;}
    static String normalized(String text){
        return java.text.Normalizer.normalize(text.toLowerCase(Locale.ROOT).replace('ı','i'),java.text.Normalizer.Form.NFD)
            .replaceAll("\\p{M}+","").trim();
    }
    Gallery(Board board,Host host) {
        super(new BorderLayout());this.host=host;this.board=board;Ink.reduced=board.reduceMotion;setBackground(Cards.bg);
        JPanel left=new JPanel(new BorderLayout(0,12));left.setBackground(Cards.side);pad(left,17,13);
        JLabel logo=new JLabel(" Orbit",new ImageIcon(Cards.icon(38)),SwingConstants.LEFT);
        logo.setForeground(Color.WHITE);logo.setFont(font(Font.BOLD,25));left.add(logo,BorderLayout.NORTH);
        rail.setLayout(new BoxLayout(rail,BoxLayout.Y_AXIS));rail.setOpaque(false);
        var choices=new LinkedHashSet<>(List.of("Seçki","Tümü","Favoriler","Masaüstünde","Ders","Günlük","Saat ve sayaç","Çalışma alanı"));
        for(String k:Cards.list)if(!Ink.secondary.contains(k))choices.add(Cards.category(k));
        for(String f:choices) {
            if(f.equals("Ders")){
                JLabel head=new JLabel("  KATEGORİLER");head.setFont(font(Font.BOLD,10));head.setForeground(Cards.muted);
                rail.add(Box.createVerticalStrut(18));rail.add(head);rail.add(Box.createVerticalStrut(5));
            }
            JButton b=button(f,()->{active=f;query.setText("");refresh();});
            b.setHorizontalAlignment(SwingConstants.LEADING);b.setMaximumSize(new Dimension(185,34));b.setAlignmentX(0);
            filters.put(f,b);rail.add(b);rail.add(Box.createVerticalStrut(3));
        }
        left.add(scroll(rail),BorderLayout.CENTER);
        var commands=plain(new GridLayout(0,1,0,5));
        commands.add(button("Alarmları sustur",host::silence));
        commands.add(button("Bildirim alanına küçült",host::hideCatalog));commands.add(button("Orbit’ten çık",host::exit));
        left.add(commands,BorderLayout.SOUTH);left.setPreferredSize(new Dimension(209,650));add(left,BorderLayout.WEST);
        JPanel content=plain(new BorderLayout(0,14));pad(content,19,23);
        JPanel header=plain(new BorderLayout(0,17));
        JPanel bar=plain(new BorderLayout(13,0));
        query.setBackground(new Color(37,39,54));query.setForeground(Color.WHITE);query.setCaretColor(Color.WHITE);
        query.setFont(font(Font.PLAIN,14));pad(query,8,13);
        query.setToolTipText("Widget ara  ·  Ctrl+F");
        JPanel search=plain(new BorderLayout(10,0));JLabel text=new JLabel("Ara");text.setForeground(Cards.muted);
        search.add(text,BorderLayout.WEST);search.add(query);bar.add(search);
        JPanel actions=plain(new FlowLayout(FlowLayout.RIGHT,6,0));
        var settings=new JPopupMenu();
        var placement=new JMenu("Yerleşim");
        var protect=new JCheckBoxMenuItem("Simgeleri koru",board.protectIcons);
        protect.setToolTipText("Kart eklerken ve taşırken simgelere boşluk bırak.");
        protect.addActionListener(e->host.icons(protect.isSelected()));
        var shift=new JCheckBoxMenuItem("Dosyalar taşındığında widget’ları otomatik kaydır",board.autoShift);
        shift.setToolTipText("Yalnızca bir simgeyle çakışan kilitsiz kartları geçici olarak kaydır.");
        shift.addActionListener(e->host.autoShift(shift.isSelected()));
        placement.add(protect);placement.add(shift);settings.add(placement);
        var reduce=new JCheckBoxMenuItem("Hareketi azalt",board.reduceMotion);
        reduce.addActionListener(e->host.reduceMotion(reduce.isSelected()));settings.add(reduce);
        for(JComponent item:List.of(placement,protect,shift,reduce)){
            item.setOpaque(true);item.setForeground(Color.WHITE);item.setBackground(Cards.side);item.setFont(font(Font.PLAIN,13));
        }
        var preferences=button("Ayarlar",()->{});
        preferences.setComponentPopupMenu(settings);
        preferences.addActionListener(e->settings.show(preferences,0,preferences.getHeight()));
        actions.add(preferences);
        actions.add(button("Geri al",host::undo));
        JButton select=button("Toplu seç",host::arrange);select.setBackground(Cards.blue);actions.add(select);
        bar.add(actions,BorderLayout.EAST);
        header.add(bar,BorderLayout.NORTH);title.setForeground(Color.WHITE);title.setFont(font(Font.BOLD,22));header.add(title);
        content.add(header,BorderLayout.NORTH);
        grid.setOpaque(false);
        JPanel wrapper=plain(new BorderLayout());wrapper.add(grid,BorderLayout.NORTH);content.add(scroll(wrapper));
        status.setFont(font(Font.PLAIN,12));status.setForeground(Cards.muted);content.add(status,BorderLayout.SOUTH);
        add(content);
        query.getDocument().addDocumentListener(new DocumentListener(){
            public void insertUpdate(DocumentEvent e){refresh();}
            public void removeUpdate(DocumentEvent e){refresh();}
            public void changedUpdate(DocumentEvent e){refresh();}
        });
        registerKeyboardAction(e->query.requestFocusInWindow(),KeyStroke.getKeyStroke(KeyEvent.VK_F,InputEvent.CTRL_DOWN_MASK),WHEN_IN_FOCUSED_WINDOW);
        refresh();
    }
    private static JScrollPane scroll(JComponent c){
        var sp=new JScrollPane(c,ScrollPaneConstants.VERTICAL_SCROLLBAR_AS_NEEDED,ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
        sp.setOpaque(false);sp.getViewport().setOpaque(false);sp.setBorder(null);sp.getVerticalScrollBar().setUnitIncrement(28);
        sp.getVerticalScrollBar().setPreferredSize(new Dimension(8,8));return sp;
    }
    private boolean belongs(String k,String section){
        return switch(section) {
            case "Seçki"->Ink.pick(k);
            case "Tümü"->true;
            case "Favoriler"->board.stars.contains(k);
            case "Masaüstünde"->board.items.stream().anyMatch(t->Ink.id(t).equals(k));
            case "Ders"->List.of("pomodoro","timer","stopwatch","tasks","note","reading","calendar","calculator","countdown").contains(Ink.base(k));
            default->Cards.category(k).equals(section);
        };
    }
    java.util.List<String> results(String section,String key){
        boolean search=!key.isEmpty(),home=section.equals("Seçki");
        boolean full=List.of("Favoriler","Tümü","Masaüstünde").contains(section);
        return Ink.catalog.stream().filter(k->(search && home || belongs(k,section)) &&
            (search || full || !Ink.secondary.contains(k)) &&
            normalized(Cards.name(k)+" "+k+" "+Cards.category(k)).contains(key)).toList();
    }
    void refresh(){
        if(hasPointer()){cancelPointer();host.cancel();}
        for(var entry:filters.entrySet()){
            String f=entry.getKey();JButton b=entry.getValue();
            b.setBackground(active.equals(f)?Cards.blue:Cards.side);
            b.setText(f+"   "+results(f,"").size());
        }
        grid.removeAll();
        String key=normalized(query.getText());
        boolean featured=active.equals("Seçki") && key.isEmpty();
        grid.setLayout(new GridLayout(0,featured?2:3,16,18));
        for(String k:results(active,key))grid.add(tile(k));
        int count=grid.getComponentCount();
        title.setText(featured?"Seçki    ·    Ink 01     /     Örnek veriler":(active.equals("Tümü")?"Widget kataloğu":active)+"   ·   "+count);
        if(count==0) {JLabel empty=new JLabel("Gösterilecek widget yok.");empty.setForeground(Cards.muted);grid.add(empty);}
        grid.revalidate();grid.repaint();
        status.setText("Kartı masaüstüne sürükle veya + ile ekle.    Ctrl + tıklama ile seçim yapabilirsin.");
    }
    private JPanel tile(String k) {
        JPanel tile=plain(new BorderLayout(0,7));
        JComponent cover=new JComponent(){
            private boolean hover;
            private long start;
            private Cards.Surface demo;
            private javax.swing.Timer animation;
            {
                if(Ink.pick(k)) {
                    setFocusable(true);
                    addFocusListener(new FocusAdapter(){
                        public void focusGained(FocusEvent e){sync();}
                        public void focusLost(FocusEvent e){sync();}
                    });
                    addMouseListener(new MouseAdapter(){
                        public void mouseEntered(MouseEvent e){hover=true;sync();}
                        public void mouseExited(MouseEvent e){hover=false;sync();}
                    });
                    addHierarchyListener(e->{if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)!=0)sync();});
                    getInputMap().put(KeyStroke.getKeyStroke("ENTER"),"add");
                    getActionMap().put("add",new AbstractAction(){
                        public void actionPerformed(ActionEvent e){host.addCard(k,null);}
                    });
                }
            }
            private void sync() {
                boolean visible=isShowing() && !getVisibleRect().isEmpty();
                if(Ink.moving(k,visible,hover||isFocusOwner())){
                    if(animation!=null)return;
                    JComponent sample=Cards.create(k,new Properties(),()->{},true);
                    demo=new Cards.Surface(sample,1);demo.setSize(Cards.size(k));Cards.layout(demo);
                    start=System.nanoTime();
                    animation=new javax.swing.Timer(80,e->{
                        if(!isShowing() || getVisibleRect().isEmpty() || Ink.reduced){sync();return;}
                        sample.putClientProperty("ink.demo",(System.nanoTime()-start)/1000000);
                        repaint();
                    });
                    animation.start();
                } else if(animation!=null){
                    animation.stop();animation=null;
                    Cards.dispose(k,(JComponent)demo.getComponent(0));demo=null;
                }
                repaint();
            }
            @Override protected void paintComponent(Graphics context){
                Graphics2D g=(Graphics2D)context.create();Cards.quality(g);
                int w=getWidth(),h=getHeight(),index=Cards.list.indexOf(k);
                if(!Ink.pick(k)){
                g.clip(new java.awt.geom.RoundRectangle2D.Double(0,0,w,h,30,30));
                Color[] colors={new Color(115,79,224),new Color(48,115,219),new Color(167,73,137),new Color(49,153,157)};
                g.setPaint(new GradientPaint(0,0,new Color(15,20,54),w,h,colors[index%4]));g.fillRect(0,0,w,h);
                for(int i=0;i<4;i++){
                    Path2D p=new Path2D.Double();p.moveTo(-3,h*(0.25+i*0.14));
                    p.curveTo(w*.43,h*(.6+i*.19),w*.73,h*(-.3+i*.13),w+2,h*(.06+i*.12));
                    p.lineTo(w+2,h+1);p.lineTo(-3,h+1);p.closePath();
                    g.setColor(new Color(190,207,255,20));g.fill(p);g.setColor(new Color(245,248,255,45));g.draw(p);
                }
                }
                BufferedImage image=images.computeIfAbsent(k,Cards::preview);
                double pad=Ink.pick(k)?0:22;
                double ratio=Math.min((w-pad)/image.getWidth(),(h-pad)/image.getHeight());
                int x=(int)(ratio*image.getWidth()),y=(int)(ratio*image.getHeight());
                if(demo==null)g.drawImage(image,(w-x)/2,(h-y)/2,x,y,null);
                else {g.translate((w-x)/2,(h-y)/2);g.scale(ratio,ratio);demo.printAll(g);}
                if(isFocusOwner()){g.setColor(Color.WHITE);g.drawRoundRect(2,2,getWidth()-5,getHeight()-5,32,32);}
                g.dispose();
            }
        };
        cover.setPreferredSize(new Dimension(190,active.equals("Seçki") && query.getText().isEmpty()?204:166));cover.setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
        var drag=new MouseAdapter(){
            Point start;boolean dragging;
            public void mousePressed(MouseEvent e){if(SwingUtilities.isLeftMouseButton(e)){pointer=this;start=e.getLocationOnScreen();dragging=false;}}
            public void mouseDragged(MouseEvent e){
                if(pointer==this && start!=null && (dragging || start.distance(e.getLocationOnScreen())>=5)){
                    dragging=true;host.ghost(k,e.getLocationOnScreen(),images.computeIfAbsent(k,Cards::preview));
                }
            }
            public void mouseReleased(MouseEvent e){
                if(pointer!=this || start==null || !SwingUtilities.isLeftMouseButton(e))return;
                cancelPointer();
                start=null;if(dragging)host.addCard(k,e.getLocationOnScreen());
                else if(e.getClickCount()==2)host.addCard(k,null);
                dragging=false;
            }
        };
        cover.addMouseListener(drag);cover.addMouseMotionListener(drag);
        tile.add(cover);
        var under=plain(new BorderLayout());var label=new JLabel(Cards.name(k));label.setForeground(Color.WHITE);label.setFont(font(Font.BOLD,13));
        label.addMouseListener(drag);label.addMouseMotionListener(drag);under.add(label);
        var row=plain(new FlowLayout(FlowLayout.RIGHT,4,0));
        row.add(button(board.stars.contains(k)?"★":"☆",()->host.favorite(k)));
        var plus=button("+",()->host.addCard(k,null));plus.setBackground(new Color(39,73,125));row.add(plus);
        under.add(row,BorderLayout.EAST);tile.add(under,BorderLayout.SOUTH);
        return tile;
    }
}
