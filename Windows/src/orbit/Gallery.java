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
        default void updates(JPopupMenu menu) {}
        default void privacy(JPopupMenu menu) {}
        void favorite(String kind);
        void arrange();
        void undo();
        void silence();
        void icons(boolean on);
        void autoShift(boolean on);
        default void reduceMotion(boolean on) {}
        default void friends() {}
        default void language(Ui.Mode mode) {}
        default void showCard(UUID id) {}
        void hideCatalog();
        void exit();
    }
    private static final Color text=CardLook.TEXT,mint=CardLook.ACCENT,control=CardLook.ACTIVE,line=CardLook.ACTIVE;
    final Host host;
    final Board board;
    final JLabel status=new CardStyle.Words(" ");
    final JLabel title=new CardStyle.Words();
    final JTextField query=new CardStyle.Field("");
    final Shelf grid=new Shelf();
    final JPanel rail=new JPanel();
    final Map<String,JButton> filters=new LinkedHashMap<>();
    final JScrollPane catalog=scroll(grid);
    private final JLabel hint=new CardStyle.Words();
    private final javax.swing.Timer motion=new javax.swing.Timer(16,e->animate());
    private final List<Cover> covers=new ArrayList<>();
    private static final Set<Gallery> galleries=Collections.newSetFromMap(new WeakHashMap<>());
    static void privacy(){for(Gallery g:List.copyOf(galleries))g.syncMotion();}
    private final DeckPulse sequence=new DeckPulse();
    private boolean foreground=true;
    private Cover detail;
    private Point returning;
    private Cover origin;
    private Point previousScroll=new Point();
    private long transitionStart,transitionLength;
    private String priorSection="";
    private final Map<String,Point> positions=new HashMap<>();
    private final Map<String,Long> flashes=new HashMap<>();
    record Target(String key,UUID item){}
    private static long now(){return System.nanoTime()/1_000_000L;}
    private MouseAdapter pointer;
    private String previous="";
    String active="Seçki";
    boolean hasPointer(){return pointer!=null;}
    void cancelPointer(){pointer=null;syncMotion();}
    private static Font font(int weight,int size){return CardStyle.font(weight,size);}
    private static void pad(JComponent c,int v,int h){c.setBorder(BorderFactory.createEmptyBorder(v,h,v,h));}
    static JButton button(String name,Runnable task){
        // The same button as on the cards, so a pointer and a press feel the same everywhere.
        JButton b=new CardStyle.Button(name){
            @Override protected void paintComponent(Graphics g0){
                super.paintComponent(g0);
                if(!(this.getClientProperty("count") instanceof Integer count))return;
                Graphics2D g=(Graphics2D)g0.create();Cards.quality(g);
                g.setColor(getForeground());g.setFont(font(Font.PLAIN,12));
                String s=Integer.toString(count);
                g.drawString(s,getWidth()-11-g.getFontMetrics().stringWidth(s),(getHeight()+9)/2);g.dispose();
            }
        };
        b.setForeground(text);b.setBackground(control);b.setFont(font(Font.BOLD,12));
        pad(b,8,11);b.addActionListener(e->task.run());return b;
    }
    static JButton glyph(String icon,String label,Runnable task){
        JButton b=button("",task);b.setIcon(new Glyph(icon,18));pad(b,0,0);
        b.setPreferredSize(new Dimension(32,32));Ui.tip(b,label);return b;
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
        Runnable fit=()->{
            int size=13;
            while(size>11&&b.getFontMetrics(font(Font.PLAIN,size)).stringWidth(Ui.t(name))>108)size--;
            b.setFont(font(Font.PLAIN,size));
        };
        fit.run();Ui.on(b,fit);b.setForeground(Cards.muted);b.setBackground(Cards.side);return b;
    }
    // Keep the focused control and its label together. On very short screens
    // the control itself takes priority. Never move a button under a mouse press.
    private static void revealFocus(JComponent control,JComponent group){
        control.addFocusListener(new FocusAdapter(){
            @Override public void focusGained(FocusEvent event){
                if(event.getCause()==FocusEvent.Cause.MOUSE_EVENT)return;
                var viewport=(JViewport)SwingUtilities.getAncestorOfClass(JViewport.class,control);
                if(viewport==null)return;
                JComponent target=group.getHeight()<=viewport.getExtentSize().height?group:control;
                target.scrollRectToVisible(new Rectangle(0,0,target.getWidth(),target.getHeight()));
            }
        });
    }
    private JPanel sidebar(){
        JPanel left=new JPanel(new BorderLayout(0,11));left.setBackground(Cards.side);
        left.setBorder(BorderFactory.createCompoundBorder(BorderFactory.createMatteBorder(0,0,0,1,line),
            BorderFactory.createEmptyBorder(16,13,8,11)));
        JLabel logo=new CardStyle.Words("Orbit");
        logo.setIcon(new ImageIcon(new java.awt.image.BaseMultiResolutionImage(Cards.icon(36),Cards.icon(54),Cards.icon(72),Cards.icon(108))));
        logo.setIconTextGap(10);pad(logo,4,8);
        logo.setForeground(text);logo.setFont(font(Font.BOLD,24));left.add(logo,BorderLayout.NORTH);
        rail.setLayout(new BoxLayout(rail,BoxLayout.Y_AXIS));rail.setOpaque(false);
        var choices=new LinkedHashSet<>(List.of("Seçki","Tümü","Favoriler","Masaüstünde","Ders","Günlük","Saat ve sayaç","Çalışma alanı"));
        for(String k:Cards.list)choices.add(Cards.category(k));
        for(String f:choices){
            if(f.equals("Ders")){
                var head=new CardStyle.Words("Kategoriler");Ui.bind(head,"Kategoriler");head.setFont(font(Font.BOLD,11));head.setForeground(Cards.muted);
                head.setBorder(BorderFactory.createEmptyBorder(17,11,9,0));rail.add(head);
            }
            JButton b=nav(f,()->choose(f));revealFocus(b,b);
            for(int dir:new int[]{-1,1})b.registerKeyboardAction(e->{
                var keys=List.copyOf(filters.keySet());int index=Math.floorMod(keys.indexOf(f)+dir,keys.size());
                String key=keys.get(index);choose(key);var next=filters.get(key);next.requestFocusInWindow();
                next.scrollRectToVisible(new Rectangle(0,0,next.getWidth(),next.getHeight()));
            },KeyStroke.getKeyStroke(dir<0?"UP":"DOWN"),WHEN_FOCUSED);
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
        var language=new JMenu("Dil");settings.add(language);
        var choicesGroup=new ButtonGroup();
        for(Ui.Mode mode:Ui.Mode.values()){
            var choice=new JRadioButtonMenuItem(Ui.option(mode),board.language==mode);
            language.add(choice);choicesGroup.add(choice);
            choice.addActionListener(e->host.language(mode));
            Ui.on(choice,()->{choice.setText(Ui.option(mode));choice.setSelected(board.language==mode);});
        }
        host.privacy(settings);
        settings.addSeparator();
        settings.add("Kataloğu gizle").addActionListener(e->host.hideCatalog());
        settings.add("Orbit’ten çık").addActionListener(e->host.exit());
        for(var menu:new JPopupMenu[]{settings,placement.getPopupMenu()}){
            for(Component c:menu.getComponents())if(c instanceof JMenuItem item){
                Ui.bind(item,item.getText());
                if(item.getToolTipText()!=null){
                    String key=item.getToolTipText();item.setToolTipText(Ui.t(key));
                    Ui.on(item,()->item.setToolTipText(Ui.t(key)));
                }
            }
        }
        host.updates(settings);
        preferences.setComponentPopupMenu(settings);
        preferences.addActionListener(e->settings.show(preferences,0,-settings.getPreferredSize().height));
        commands.add(preferences);
        left.add(commands,BorderLayout.SOUTH);left.setPreferredSize(new Dimension(216,650));return left;
    }
    private void choose(String section){
        active=section;
        if(query.getText().isEmpty())refresh();else query.setText("");
    }
    private JPanel header(){
        var header=plain(new BorderLayout(0,16));
        var bar=plain(new BorderLayout(12,0));
        query.setOpaque(false);query.setForeground(text);query.setCaretColor(text);query.setSelectionColor(CardLook.mix(Cards.bg,mint,.35));query.setSelectedTextColor(text);
        query.setFont(font(Font.PLAIN,14));pad(query,7,0);query.setToolTipText(Ui.t("Widget ara  ·  Ctrl+F"));
        query.getAccessibleContext().setAccessibleName("Widget ara");
        JPanel search=new JPanel(new BorderLayout(9,0)){
            protected void paintComponent(Graphics graphics){
                var g=(Graphics2D)graphics.create();Cards.quality(g);g.setColor(control);g.fillRoundRect(0,0,getWidth(),getHeight(),24,24);
                if(query.isFocusOwner()){g.setColor(mint);g.drawRoundRect(0,0,getWidth()-1,getHeight()-1,24,24);}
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
        query.registerKeyboardAction(e->{if(detail!=null)back();else query.setText("");},KeyStroke.getKeyStroke("ESCAPE"),WHEN_FOCUSED);
        JPanel actions=plain(new FlowLayout(FlowLayout.RIGHT,7,0));
        var undo=glyph("Geri al","Son hareketi geri al  ·  Ctrl+Z",host::undo);undo.setPreferredSize(new Dimension(38,38));actions.add(undo);
        JButton select=button("Toplu seç",host::arrange);select.setIcon(new Glyph("Toplu seç",17));select.setIconTextGap(8);
        select.setPreferredSize(new Dimension(148,38));actions.add(select);
        bar.add(actions,BorderLayout.EAST);header.add(bar,BorderLayout.NORTH);
        var heading=plain(new BorderLayout(0,4));
        title.setFont(font(Font.BOLD,24));title.setForeground(text);heading.add(title);
        hint.setFont(font(Font.PLAIN,12));hint.setForeground(Cards.muted);pad(hint,0,1);heading.add(hint,BorderLayout.SOUTH);
        header.add(heading);return header;
    }
    Gallery(Board board,Host host) {
        super(new BorderLayout());this.host=host;this.board=board;Ink.reduced=board.reduceMotion||Ui.reduced();setBackground(Cards.bg);
        galleries.add(this);add(sidebar(),BorderLayout.WEST);
        JPanel content=plain(new BorderLayout(0,13));content.setBorder(BorderFactory.createEmptyBorder(20,26,2,16));
        content.add(header(),BorderLayout.NORTH);content.add(catalog);
        status.setFont(font(Font.PLAIN,12));status.setForeground(Cards.muted);content.add(status,BorderLayout.SOUTH);
        add(content);motion.setCoalesce(true);motion.setRepeats(false);
        registerKeyboardAction(e->{if(detail!=null)back();else if(!query.getText().isEmpty())query.setText("");},
            KeyStroke.getKeyStroke("ESCAPE"),WHEN_ANCESTOR_OF_FOCUSED_COMPONENT);
        addHierarchyListener(e->{if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)!=0)syncMotion();});
        catalog.getViewport().addChangeListener(e->syncMotion());
        registerKeyboardAction(e->{query.requestFocusInWindow();query.selectAll();},KeyStroke.getKeyStroke(KeyEvent.VK_F,InputEvent.CTRL_DOWN_MASK),WHEN_IN_FOCUSED_WINDOW);
        Ui.on(this,this::relabel);
        refresh();
    }
    private void relabel(){
        query.setToolTipText(Ui.t("Widget ara  ·  Ctrl+F"));
        var inspected=detail==null?null:detail.entry;
        Point offset=catalog.getViewport().getViewPosition();
        if(detail!=null)back();
        refresh();
        if(inspected!=null)for(Cover cover:covers)if(cover.entry.equals(inspected)){inspect(cover,false);break;}
        catalog.getViewport().setViewPosition(offset);
        status.setText(" ");status.setToolTipText(null);
        revalidate();repaint();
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
            case "Ders"->List.of("nearby","rhythm","pomodoro","timer","stopwatch","tasks","note","reading","calendar","calculator","countdown").contains(Ink.base(k));
            default->Cards.category(k).equals(section);
        };
    }
    private static String aliases(String key){
        return switch(Ink.base(key)){
            case "pomodoro"->"ders odak mola study focus";
            case "nearby"->"arkadaş arkadaşlar odak peer friends study friends";
            case "timer"->"timer süre sayaç";
            case "music"->"now playing";
            case "cpu"->key.equals("ink.cpu")?"ram":"";
            case "limits"->"ai limits";
            case "word"->"word clock kelime saati";
            case "world"->"world clock";
            case "clock"->"analog clock";
            case "digital"->"digital clock sade saat";
            case "flip"->"flip clock";
            case "progress"->"time progress dönem ilerlemesi";
            case "reading"->"reading list";
            case "files"->"file shelf";
            case "words"->"word counter text counter";
            case "units"->"unit converter";
            case "color"->"color picker";
            case "system"->"system overview";
            case "ram"->"memory bellek";
            case "disks"->"disk usage diskler disk kullanımı free space drive";
            case "heat"->"gpu temperature heat fan ısı derece ekran kartı";
            case "water"->"water tracker";
            case "breathe"->"breathing";
            case "budget"->"monthly spending aylık bütçe";
            case "rates"->"euro rates döviz";
            case "compare"->"compare text";
            case "codec"->"base64 and url encoding";
            case "epoch"->"unix time";
            case "checksum"->"file checksum";
            case "moon"->"moon phase";
            case "cube"->"spinning cube";
            case "rhythm"->"study rhythm";
            default->"";
        };
    }
    private static boolean matches(String key,String term){
        String title=Ink.originalTitle(key),category=Cards.category(key);
        return term.isEmpty()||normalized(title+" "+Ui.english(title)+" "+key+" "+category+" "+aliases(key)).contains(term)||
            normalized(Ui.english(category)).equals(term);
    }
    List<Target> targets(String section,String term){
        if(section.equals("Masaüstünde"))
            return board.items.stream().filter(i->Cards.list.contains(i.kind)).map(i->new Target(Ink.id(i),i.id))
                .filter(item->matches(item.key,term)).toList();
        var all=Ink.catalog.stream();
        if(term.isEmpty())all=all.filter(k->belongs(k,section));
        else{
            // Each step keeps the order of the catalogue.
            var steps=new ArrayList<List<String>>();for(int i=0;i<5;i++)steps.add(new ArrayList<>());
            for(String k:Ink.catalog)if(matches(k,term))steps.get(fit(k,words(term))).add(k);
            all=steps.stream().flatMap(List::stream);
        }
        return all.map(k->new Target(k,null)).toList();
    }
    /** How well the card fits in either language, as on the Mac: its whole name, another name of it, the beginning
     * of its name, the beginning of a word in it, or only something else about the card. */
    private static int fit(String key,String term){
        String title=Ink.originalTitle(key);var names=List.of(words(title),words(Ui.english(title)));
        if(names.contains(term))return 0;
        if(words(aliases(key)).equals(term)||Ink.base(key).equals(term))return 1;
        if(names.stream().anyMatch(name->name.startsWith(term)))return 2;
        return names.stream().anyMatch(name->name.contains(" "+term))?3:4;
    }
    /** Only letters and digits, with one space between the words. */
    private static String words(String text){return normalized(text).replaceAll("[’']","").replaceAll("[^\\p{L}\\p{N}]+"," ").strip();}
    List<String> results(String section,String term){
        return targets(section,term).stream().map(Target::key).toList();
    }
    List<Target> displayed(){return covers.stream().map(c->c.entry).toList();}
    boolean inDetail(){return detail!=null;}
    int moving(){return sequence.count();}
    boolean sleeping(){return !motion.isRunning();}
    void foreground(boolean value){foreground=value;syncMotion();}
    void added(String key){flash("add."+key);}
    void starred(String key){flash("star."+key);}
    private void flash(String key){
        if(!Ink.reduced&&isShowing()){flashes.put(key,now());syncMotion();}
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
        motion.stop();sequence.stop();
        // A search and a changed favorite move the cards that stay. Another section is another page.
        var seen=detail==null&&previous.startsWith(active+"\n")&&canAnimate()?grid.seen():null;
        if(detail!=null){detail.release();detail=null;origin=null;catalog.setViewportView(grid);}
        if(!previous.isBlank())positions.put(previous,catalog.getViewport().getViewPosition());
        for(var entry:filters.entrySet()){
            String f=entry.getKey();JButton b=entry.getValue();boolean chosen=active.equals(f);
            b.setBackground(chosen?control:Cards.side);b.setForeground(chosen?text:Cards.muted);
            int count=results(f,"").size();b.putClientProperty("count",count);b.repaint();
            b.getAccessibleContext().setAccessibleName(Ui.t(f)+", "+count+" widget"+(Ui.en()&&count!=1?"s":"")+(chosen?Ui.t(", seçili"):""));
        }
        for(Cover cover:covers)cover.release();
        covers.clear();grid.removeAll();
        String key=normalized(query.getText());
        query.getAccessibleContext().setAccessibleName(Ui.t(active.equals("Masaüstünde")?"Ekli kartlarda ara":"Widget ara"));
        List<Target> matches=targets(active,key);
        grid.grouped=active.equals("Tümü")&&key.isEmpty();
        if(grid.grouped)matches=matches.stream().sorted(Comparator
                .comparingInt((Target k)->groups.indexOf(group(k.key)))).toList();
        for(Target target:matches)grid.add(tile(target));
        title.setText(!active.equals("Masaüstünde")&&!key.isEmpty()?Ui.t("Arama sonuçları"):Ui.t(active));
        hint.setText(matches.isEmpty()?"":Ui.t("Önizleme"));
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
        if(!position.equals(previous)){
            transitionStart=now();transitionLength=180;
            priorSection=previous.isEmpty()?"":previous.split("\n",-1)[0];
            catalog.getViewport().setViewPosition(positions.getOrDefault(position,new Point()));
        }
        if(!position.equals(previous))status.setText(" ");
        grid.pass(seen);
        previous=position;grid.revalidate();grid.repaint();syncMotion();
    }

    // Every catalogue record keeps the proportions of its card on the desktop.
    final class Shelf extends JPanel implements Scrollable {
        boolean grouped;
        int inset;
        final Map<String,Integer> sections=new LinkedHashMap<>();
        /** How far a card that stays still is from its new place. The others are new. */
        private final Map<Target,Point> away=new HashMap<>();
        private record Picture(BufferedImage image,AffineTransform toTile){}
        private final Map<Component,Picture> pictures=new HashMap<>();
        private boolean passing;
        private double passed;
        Shelf(){super(null);setOpaque(false);}
        boolean passing(){return passing;}
        /** Where the cards in sight are painted right now, measured from the window and not from the page. */
        Map<Target,Point> seen(){
            var found=new HashMap<Target,Point>();if(covers.size()!=getComponentCount())return found;
            Rectangle view=catalog.getViewport().getViewRect();
            for(int i=0;i<covers.size();i++){
                var target=covers.get(i).entry;var place=getComponent(i).getBounds();var from=passing?away.get(target):null;
                if(from!=null)place.translate((int)Math.round(from.x*(1-passed)),(int)Math.round(from.y*(1-passed)));
                if(view.intersects(place))found.put(target,new Point(place.x-view.x,place.y-view.y));
            }
            return found;
        }
        /** The cards have their new places at once and take a press there. Only their pictures are still on the way. */
        void pass(Map<Target,Point> seen){
            settle();if(seen==null||covers.isEmpty())return;
            arrange(true);Point view=catalog.getViewport().getViewPosition();boolean moves=false;
            for(int i=0;i<covers.size();i++){
                var target=covers.get(i).entry;var old=seen.get(target);var tile=getComponent(i);
                if(old==null){moves|=catalog.getViewport().getViewRect().intersects(tile.getBounds());continue;}
                var from=new Point(old.x+view.x-tile.getX(),old.y+view.y-tile.getY());away.put(target,from);moves|=from.x!=0||from.y!=0;
            }
            if(!moves){away.clear();return;}
            passing=true;passed=0;transitionStart=now();transitionLength=CardLook.CHANGE/1_000_000;
        }
        void passed(double share){if(passing){passed=CardLook.ease(share);if(share>=1)settle();repaint();}}
        void settle(){away.clear();pictures.clear();passing=false;passed=1;}
        /** Keep the same fractional device-pixel origin as Swing will use when the card arrives. */
        private Picture picture(Component tile,AffineTransform device){
            double sx=device.getScaleX(),sy=device.getScaleY();
            double x=device.getTranslateX()+tile.getX()*sx,y=device.getTranslateY()+tile.getY()*sy;
            double dx=x-Math.floor(x),dy=y-Math.floor(y);
            int w=(int)Math.ceil(dx+tile.getWidth()*sx),h=(int)Math.ceil(dy+tile.getHeight()*sy);
            var toTile=new AffineTransform(1/sx,0,0,1/sy,-dx/sx,-dy/sy);
            var saved=pictures.get(tile);
            if(saved!=null&&saved.toTile.equals(toTile)&&saved.image.getWidth()==w&&saved.image.getHeight()==h)return saved;
            var image=new BufferedImage(w,h,BufferedImage.TYPE_INT_ARGB);
            var g=image.createGraphics();
            try{Cards.quality(g);g.translate(dx,dy);g.scale(sx,sy);tile.print(g);}
            finally{g.dispose();}
            var picture=new Picture(image,toTile);pictures.put(tile,picture);return picture;
        }
        @Override protected void paintChildren(Graphics context){
            if(!passing||covers.size()!=getComponentCount()){super.paintChildren(context);return;}
            var device=((Graphics2D)context).getTransform();var clip=context.getClipBounds();
            if(pictures.isEmpty()){
                var view=catalog.getViewport().getViewRect();
                for(int i=0;i<covers.size();i++){
                    var tile=getComponent(i);var place=tile.getBounds();var from=away.get(covers.get(i).entry);
                    if(from!=null)place.add(new Rectangle(place.x+from.x,place.y+from.y,place.width,place.height));
                    if(view.intersects(place))picture(tile,device);
                }
                // The way begins when the pictures are there, or nobody would see its first half.
                transitionStart=now();passed=0;
            }
            for(boolean stays:new boolean[]{false,true})for(int i=0;i<covers.size();i++){
                var tile=getComponent(i);var from=away.get(covers.get(i).entry);if(stays!=(from!=null))continue;
                double dx=stays?from.x*(1-passed):0,dy=stays?from.y*(1-passed):0;
                double x=tile.getX()+dx,y=tile.getY()+dy;
                if(clip!=null&&!clip.intersects(x,y,tile.getWidth(),tile.getHeight()))continue;
                // Use Swing's final rendering below half a device pixel, once the card is fully opaque.
                if((stays||Math.round(255*passed)==255)&&Math.hypot(dx*device.getScaleX(),dy*device.getScaleY())<.5){
                    var live=context.create(tile.getX(),tile.getY(),tile.getWidth(),tile.getHeight());
                    try{tile.paint(live);}finally{live.dispose();}
                    continue;
                }
                var g=(Graphics2D)context.create();
                // What is new appears in its place, from nothing to its light and from 96 to 100 percent of its size.
                if(!stays){
                    double size=.96+.04*passed;g.setComposite(AlphaComposite.SrcOver.derive((float)passed));
                    g.translate(x+tile.getWidth()/2.,y+tile.getHeight()/2.);g.scale(size,size);g.translate(-tile.getWidth()/2.,-tile.getHeight()/2.);
                }else g.translate(x,y);
                var picture=picture(tile,device);g.drawImage(picture.image,picture.toTile,null);g.dispose();
            }
        }
        @Override protected void paintComponent(Graphics context){
            if(!grouped)return;
            Graphics2D g=(Graphics2D)context.create();Cards.quality(g);g.setFont(font(Font.BOLD,14));
            for(var section:sections.entrySet()){
                int y=section.getValue()+17;String name=Ui.t(section.getKey());
                g.setColor(Cards.muted);g.drawString(name,inset+2,y);
                g.setColor(line);g.drawLine(inset+g.getFontMetrics().stringWidth(name)+17,y-5,getWidth()-inset-12,y-5);
            }
            g.dispose();
        }
        private static double footprint(String key){var size=Cards.size(key);return (double)size.height/size.width;}
        private Dimension arrange(boolean place){
            int width=Math.max(1,getParent()==null?800:getParent().getWidth());
            // A square card stays whole, with its label, in the shortest window.
            int view=catalog.getViewport().getExtentSize().height;
            int limit=view<=0?400:Math.max(238,Math.min(400,view-70));
            int gap=22,cols=Math.max(1,Math.min(5,(width+gap)/(Math.min(278,limit)+gap)));
            int slot=Math.min(limit,(width-9+gap)/cols-gap);
            slot=Math.max(1,slot);
            int margin=Math.max(0,(width-9-cols*slot-(cols-1)*gap)/2);
            if(place)inset=margin;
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
                // Larger system fonts leave less room. The cover then scales
                // the whole card down instead of cutting it off.
                int height=Math.min((int)Math.round(slot*footprint(covers.get(i).key)),view<=0?400:Math.max(119,view-69))+39;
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
        Window window=SwingUtilities.getWindowAncestor(this);
        return foreground&&!Ink.reduced&&!TimeCards.locked()&&isShowing()&&!hasPointer()
            &&(!(window instanceof Frame f)||(f.getExtendedState()&Frame.ICONIFIED)==0);
    }
    private void halt(){
        motion.stop();sequence.stop();flashes.clear();if(grid.passing()){grid.settle();grid.repaint();}
        for(Cover c:covers){
            c.reset();
            if(c.acknowledged&&c.plus!=null){c.acknowledged=false;c.plus.setText("");c.plus.setIcon(new Glyph("Ekle",18));}
        }
        if(detail!=null)detail.reset();
        for(var entry:filters.entrySet())entry.getValue().setBackground(active.equals(entry.getKey())?control:Cards.side);
    }
    void syncMotion(){
        if(!canAnimate()){halt();return;}
        animate();
    }
    private void animate(){
        if(!canAnimate()){halt();return;}
        schedule(step(now()));
    }
    private void schedule(int delay){
        if(delay<=0){motion.stop();return;}
        motion.setInitialDelay(delay);motion.restart();
    }
    int step(long stamp){
        Rectangle area=catalog.getViewport().getViewRect();
        Point position=area.getLocation();boolean scrolling=!position.equals(previousScroll);
        previousScroll=position;
        List<Integer> eligible=new ArrayList<>();int hot=-1;
        var visible=detail==null?covers:List.of(detail);
        for(int i=0;i<visible.size();i++){
            Cover c=visible.get(i);
            Rectangle box=detail==null?c.getParent().getBounds():SwingUtilities.convertRectangle(
                c.getParent(),c.getBounds(),catalog.getViewport().getView());
            if(detail==null)box.height=Math.max(0,box.height-39);
            Rectangle overlap=area.intersection(box);
            if(overlap.isEmpty()){c.release();continue;}
            if(2L*overlap.width*overlap.height<(long)box.width*box.height)continue;
            eligible.add(i);
            if(c.hover||c.isFocusOwner())hot=i;
        }
        sequence.visible(eligible,scrolling?-1:hot,stamp,scrolling);
        int delay=sequence.update(stamp);
        double fraction=transitionLength==0?1:Math.max(0,Math.min(1,(stamp-transitionStart)/(double)transitionLength));
        if(fraction<1||transitionLength>0){
            double nav=Math.max(0,Math.min(1,(stamp-transitionStart)/160.));
            for(var e:filters.entrySet()){
                boolean chosen=e.getKey().equals(active),prior=e.getKey().equals(priorSection);
                if(chosen||prior)e.getValue().setBackground(CardLook.mix(Cards.side,control,chosen?nav:1-nav));
            }
            grid.passed(fraction);
            if(fraction<1)delay=16;else transitionLength=0;
        }
        flashes.entrySet().removeIf(e->stamp-e.getValue()>=650);
        for(int i=0;i<visible.size();i++){
            Cover c=visible.get(i);
            double glow=sequence.value(i,stamp);
            double lift=(c.hover||c.isFocusOwner())?1:0;
            double fade=c.expanded?CardLook.ease(fraction):grid.passing()?1:.95+.05*fraction;
            boolean lifting=c.lift!=lift;
            if(lifting){
                // The keyboard is there at once, a pointer has a little way.
                double most=c.hover||lift==0?.14:1;
                c.lift=Math.max(0,Math.min(1,c.lift+Math.copySign(Math.min(Math.abs(lift-c.lift),most),lift-c.lift)));
                delay=16;
            }
            if(c.glow!=glow||c.fade!=fade||lifting){
                c.glow=glow;c.fade=fade;c.repaint();
            }
            if(c.plus!=null&&c.entry.item==null){
                boolean success=flashes.containsKey("add."+c.key);
                if(success!=c.acknowledged){
                    c.acknowledged=success;c.plus.setIcon(success?null:new Glyph("Ekle",18));c.plus.setText(success?"✓":"");
                }
                Long star=flashes.get("star."+c.key);
                if(star!=null)c.star.setForeground(CardLook.mix(Cards.muted,CardLook.CAUTION,Math.min(1,(stamp-star)/120.)));
            }
        }
        if(!flashes.isEmpty())delay=16;
        return delay;
    }
    private void inspect(Cover cover,boolean moves){
        if(detail!=null||cover.entry.item!=null)return;
        motion.stop();sequence.stop();returning=catalog.getViewport().getViewPosition();origin=cover;
        for(Cover c:covers)c.release();
        detail=new Cover(cover.entry,true);
        var body=plain(new GridBagLayout());var stack=plain(new BorderLayout(0,14));
        var back=button("‹ Geri",this::back);
        var add=button("+ Masaüstüne ekle",()->host.addCard(cover.key,null));CardStyle.accent(add,mint);
        var actions=plain(new BorderLayout(18,0));actions.add(back,BorderLayout.WEST);actions.add(add,BorderLayout.EAST);
        var size=Cards.size(cover.key);double scale=Math.min(1.5,Math.max(.5,(catalog.getViewport().getHeight()-82.)/size.height));
        detail.setPreferredSize(new Dimension((int)Math.round(size.width*scale),(int)Math.round(size.height*scale)));
        stack.add(detail);stack.add(actions,BorderLayout.SOUTH);body.add(stack);
        title.setText(Ink.title(cover.key));hint.setText(Ui.t("Önizleme"));
        transitionStart=now();transitionLength=moves?CardLook.CHANGE/1_000_000:0;
        catalog.setViewportView(body);catalog.getViewport().setViewPosition(new Point());back.requestFocusInWindow();syncMotion();
    }
    void back(){
        if(detail==null)return;
        detail.release();detail=null;sequence.stop();motion.stop();
        catalog.setViewportView(grid);catalog.getViewport().setViewPosition(returning);
        title.setText(!active.equals("Masaüstünde")&&!query.getText().isBlank()?Ui.t("Arama sonuçları"):Ui.t(active));
        origin.requestFocusInWindow();origin=null;transitionStart=now();transitionLength=200;syncMotion();
    }
    private final class Cover extends JComponent {
        final String key;
        final Target entry;
        final boolean expanded;
        boolean hover,down,acknowledged;
        double lift,glow,fade=1;
        JButton plus,star;
        Cards.Surface demo;
        Cover(Target target,boolean expanded){
            this.entry=target;this.expanded=expanded;key=target.key;
            setFocusable(!expanded);setCursor(Cursor.getPredefinedCursor(expanded?Cursor.DEFAULT_CURSOR:Cursor.HAND_CURSOR));
            String help=Ui.t(entry.item!=null?"Karta git":"Önizleme");
            getAccessibleContext().setAccessibleName(Ink.title(key)+" · "+help);
            if(expanded)return;
            setToolTipText(help);
            addFocusListener(new FocusAdapter(){
                public void focusGained(FocusEvent e){syncMotion();repaint();}
                public void focusLost(FocusEvent e){syncMotion();repaint();}
            });
            addMouseListener(new MouseAdapter(){
                public void mouseEntered(MouseEvent e){hover=true;syncMotion();repaint();}
                public void mouseExited(MouseEvent e){hover=false;syncMotion();repaint();}
            });
            registerKeyboardAction(e->activate(false),KeyStroke.getKeyStroke("ENTER"),WHEN_FOCUSED);
        }
        @Override public javax.accessibility.AccessibleContext getAccessibleContext(){
            if(accessibleContext==null)accessibleContext=new AccessibleJComponent(){
                public javax.accessibility.AccessibleRole getAccessibleRole(){return expanded?javax.accessibility.AccessibleRole.ICON:javax.accessibility.AccessibleRole.PUSH_BUTTON;}
            };
            return accessibleContext;
        }
        void activate(boolean touch){if(entry.item==null)inspect(this,touch);else host.showCard(entry.item);}
        void press(boolean on){if(down!=on){down=on;repaint();}}
        void reset(){if(glow!=0||lift!=0||fade!=1){glow=lift=0;fade=1;repaint();}}
        void release(){
            if(demo!=null){Cards.dispose(key,(JComponent)demo.getComponent(0));demo=null;}
            reset();
        }
        @Override protected void paintComponent(Graphics context){
            if(demo==null)demo=Example.surface(key);
            JComponent sample=(JComponent)demo.getComponent(0);
            Example.motion(sample,key,glow);
            Graphics2D g=(Graphics2D)context.create();Cards.quality(g);
            int w=getWidth(),h=getHeight();
            double ratio=Math.min((double)w/demo.getWidth(),(double)h/demo.getHeight());
            // At rest a card lies a little lower. Under the pointer it rises by one step and gets a little lighter,
            // a press gives way at once.
            double up=Ink.reduced?hover||isFocusOwner()?1:0:lift*lift*(3-2*lift);
            ratio*=expanded?.96+.04*fade:down?.97:Ink.reduced?1:.985+.015*up;
            if(fade<1)g.setComposite(AlphaComposite.SrcOver.derive((float)fade));
            g.translate((w-ratio*demo.getWidth())/2,(h-ratio*demo.getHeight())/2);
            g.scale(ratio,ratio);demo.printAll(g);
            if(!expanded&&up>0){g.setColor(CardLook.alpha(text,.07*up));g.fill(demo.outline(0));}
            if(isFocusOwner()||up>0){
                g.setColor(isFocusOwner()?mint:CardLook.alpha(text,.3*up));
                g.setStroke(new BasicStroke(isFocusOwner()?2.5f:1.5f));g.draw(demo.outline(1.6));
            }
            g.dispose();
        }
    }
    private JPanel tile(Target entry){
        String k=entry.key;
        JPanel tile=plain(new BorderLayout(0,7));
        Cover cover=new Cover(entry,false);covers.add(cover);
        var drag=new MouseAdapter(){
            Point start;boolean dragging;BufferedImage ghost;
            public void mousePressed(MouseEvent e){if(SwingUtilities.isLeftMouseButton(e)){pointer=this;syncMotion();start=e.getLocationOnScreen();dragging=false;ghost=null;cover.press(true);}}
            public void mouseDragged(MouseEvent e){
                if(entry.item==null && pointer==this && start!=null && (dragging || start.distance(e.getLocationOnScreen())>=5)){
                    dragging=true;cover.press(false);if(ghost==null)ghost=Cards.preview(k,2);
                    host.ghost(k,e.getLocationOnScreen(),ghost);
                }
            }
            public void mouseReleased(MouseEvent e){
                cover.press(false);
                if(pointer!=this || start==null || !SwingUtilities.isLeftMouseButton(e))return;
                cancelPointer();ghost=null;
                start=null;if(dragging)host.addCard(k,e.getLocationOnScreen());
                else if(e.getClickCount()==1)cover.activate(true);
                dragging=false;
            }
        };
        cover.addMouseListener(drag);cover.addMouseMotionListener(drag);tile.add(cover);
        var under=plain(new BorderLayout(5,0));pad(under,0,4);
        String name=Ink.title(k);
        var label=new CardStyle.Words(name){
            @Override public void doLayout(){
                int size=14;
                while(size>11&&getFontMetrics(font(Font.BOLD,size)).stringWidth(getText())>getWidth())size--;
                if(getFont().getSize()!=size)setFont(font(Font.BOLD,size));
            }
        };label.setForeground(text);label.setFont(font(Font.BOLD,14));
        label.addMouseListener(drag);label.addMouseMotionListener(drag);
        var names=plain(new BorderLayout(8,0));names.add(label);
        under.add(names);var row=plain(new FlowLayout(FlowLayout.RIGHT,5,0));
        boolean favorite=board.stars.contains(k);
        var star=cover.star=glyph(favorite?"Yıldız":"Favoriler",name+Ui.t(favorite?" · Favorilerden çıkar":" · Favorilere ekle"),()->host.favorite(k));
        star.setBackground(Cards.bg);star.setForeground(favorite?CardLook.CAUTION:Cards.muted);row.add(star);
        var plus=cover.plus=entry.item==null?glyph("Ekle",name+Ui.t(" · Masaüstüne ekle"),()->host.addCard(k,null))
            :button("Karta git",()->host.showCard(entry.item));
        plus.setForeground(mint);row.add(plus);
        revealFocus(cover,tile);revealFocus(star,tile);revealFocus(plus,tile);
        under.add(row,BorderLayout.EAST);tile.add(under,BorderLayout.SOUTH);return tile;
    }
}
