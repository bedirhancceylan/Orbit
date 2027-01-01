package orbit;

import java.awt.*;
import java.awt.event.HierarchyEvent;
import java.util.List;
import java.util.*;
import java.util.concurrent.Callable;
import java.util.function.Consumer;
import javax.swing.*;
import javax.swing.event.*;
import javax.swing.text.JTextComponent;
import javax.swing.Timer;

/** Native-size cards. No disk, network or polling work is scheduled for previews. */
public final class Tools {
    private Tools() {}
    private record Info(String name,String category,WidgetSize size) {}
    private static final Map<String,Info> entries = new LinkedHashMap<>();
    private static void group(String category,String... pairs) {
        for(int i=0;i<pairs.length;i+=2){
            String id=pairs[i], title=pairs[i+1];
            entries.put(id,new Info(title.replace("*",""),category,title.startsWith("*")?WidgetSize.SQUARE:WidgetSize.WIDE));
        }
    }
    static {
        group("Saat ve sayaç","clock","Analog saat","digital","Dijital saat","flip","Kartlı saat",
            "word","Yazıyla saat","world","Dünya saati","countdown","Geri sayım","progress","Zamanın ilerleyişi");
        group("Günlük","calendar","*Takvim","weather","Hava durumu","tasks","*Görevler");
        group("Çalışma alanı","note","Not","reading","*Okuma listesi","files","*Dosya rafı","apps","*Uygulamalar","words","*Metin sayacı");
        group("Araçlar","calculator","*Hesap makinesi","units","Birim çevirici","color","Renk seçici");
        group("Sistem","system","Sistem özeti","cpu","İşlemci yükü","ram","Bellek","disks","Boş alan","heat","Sıcaklık");
        group("Sağlık","water","Su takibi","breathe","Nefes");
        group("Finans","budget","*Aylık harcama","rates","Euro kurları");
        group("Geliştirme","compare","*Metin karşılaştır","codec","*Metin kodlama","epoch","Unix zamanı","checksum","SHA-256 özeti");
        group("3B ve görsel","stars","Yıldızlar","moon","Ay evresi","cube","Dönen küp");
        group("Keyif","photo","*Fotoğraf");
        group("Ders","rhythm","*Çalışma ritmi");
    }
    private static Info info(String kind) {
        Info info=entries.get(kind);
        if(info==null) throw new IllegalArgumentException("Bilinmeyen araç: "+kind);
        return info;
    }
    public static List<String> kinds(){return List.copyOf(entries.keySet());}
    static String originalName(String kind){return info(kind).name;}
    public static String name(String kind){return Ui.t(originalName(kind));}
    public static String category(String kind){return info(kind).category;}
    public static Dimension size(String kind){return info(kind).size.size();}
    public static JComponent create(String kind,Properties data,Runnable changed,boolean preview){
        Card c=new Card(kind,preview?new Properties():data,changed,preview);
        switch(kind){
            case "clock","digital","flip","word","world","calendar","countdown","progress" -> ToolTime.build(c);
            case "water","breathe","stars","moon","cube","system","cpu","ram","disks" -> ToolVisual.build(c);
            case "heat" -> HeatCard.build(c);
            case "weather","rates" -> ToolOnline.build(c);
            case "rhythm" -> new RhythmCard(c);
            default -> ToolWork.build(c);
        }
        return c;
    }
    public static void dispose(JComponent card){if(card instanceof Card c)c.dispose();}

    static final Color white=CardStyle.FG, faint=CardStyle.SUB, blue=CardStyle.BLUE,
        green=CardStyle.MINT, coral=CardStyle.ROSE, ink=CardStyle.FIELD;
    /** What the cards call now. Replaced only by a test that needs the same day every time. */
    static java.time.Clock time=java.time.Clock.systemDefaultZone();
    static final Locale tr=Locale.forLanguageTag("tr-TR");
    static Font font(int size){return CardStyle.font(size>=15?Font.BOLD:Font.PLAIN,size);}
    static JPanel panel(LayoutManager layout){JPanel p=new JPanel(layout);p.setOpaque(false);return p;}
    static JPanel grid(int rows,int cols,Component... parts){
        JPanel p=panel(new GridLayout(rows,cols,6,5));for(Component part:parts)p.add(part);return p;
    }
    static JPanel row(Component main, Component end){
        JPanel p=panel(new BorderLayout(8,0));p.add(main);p.add(end,BorderLayout.EAST);return p;
    }
    static JLabel text(String value,int size,Color color){
        return setup(new CardStyle.Words(),value,size,color);
    }
    static JLabel result(String value,int size,Color color){
        return setup(new ResultMotion.Value(),value,size,color);
    }
    private static JLabel setup(JLabel l,String value,int size,Color color){
        l.putClientProperty("html.disable",true);l.setText(value);Ui.bind(l,value);
        l.setFont(font(size));l.setForeground(color);return l;
    }
    static JLabel center(String value,int size,Color color){
        JLabel l=text(value,size,color);l.setHorizontalAlignment(SwingConstants.CENTER);return l;
    }
    static JButton button(String title,Runnable action){
        JButton b=new CardStyle.Button(title);
        b.addActionListener(e->action.run());return b;
    }
    /** A quiet sign without a plate, for what is needed rarely. */
    static JButton small(String glyph,String tip,Runnable action){
        var b=button("",action);b.setIcon(new Glyph(glyph,15));b.setBackground(new Color(0,0,0,0));b.setForeground(faint);
        b.setBorder(null);b.setIconTextGap(0);b.setPreferredSize(new Dimension(30,30));Ui.tip(b,tip);return b;
    }
    /** A title that is the way to another choice. It has no plate, only a small arrow behind the words. */
    static JButton heading(Runnable action){
        var b=button("",action);b.putClientProperty("html.disable",true);
        b.setIcon(new Glyph("Aşağı",13));b.setHorizontalTextPosition(SwingConstants.LEADING);b.setIconTextGap(5);
        b.setHorizontalAlignment(SwingConstants.LEFT);b.setBorder(null);b.setFont(font(15));b.setBackground(new Color(0,0,0,0));return b;
    }
    /** The way back to the present day. It is only there while another day is chosen. */
    static CardStyle.Button today(Runnable action){return today("Bugün","Bugüne dön",action);}
    static CardStyle.Button today(String words,String tip,Runnable action){
        var b=new CardStyle.Button(words);b.setIcon(new Glyph("Geri al",11));b.setIconTextGap(4);b.setFont(font(12).deriveFont(Font.BOLD));
        b.setBorder(BorderFactory.createEmptyBorder(0,9,0,9));b.setForeground(green);b.setBackground(new Color(green.getRed(),green.getGreen(),green.getBlue(),34));
        b.inset=4;Ui.accessible(b,tip);b.addActionListener(e->action.run());return b;
    }
    /** The one place for what is needed rarely. The menu opens below and ends at the edge of its button. */
    static CardStyle.Button more(String tip,java.util.function.Supplier<JPopupMenu> menu){
        var b=new CardStyle.Button("");b.setIcon(new Glyph("…",15));b.setIconTextGap(0);b.setBorder(null);b.inset=1;
        b.setPreferredSize(new Dimension(28,28));Ui.tip(b,tip);
        b.addActionListener(e->{var open=menu.get();open.show(b,b.getWidth()-open.getPreferredSize().width,b.getHeight()+2);});return b;
    }
    /** A sign instead of a word on the plate of a button. */
    static <B extends AbstractButton> B sign(B button,String glyph,int size){button.setText("");button.setIcon(new Glyph(glyph,size));button.setIconTextGap(0);return button;}
    /** The picker of Windows itself. Kinds are endings like "png". */
    static java.io.File[] files(Component owner,String title,boolean many,String... kinds){
        var window=SwingUtilities.getWindowAncestor(owner);
        var picker=window instanceof Dialog d?new FileDialog(d,Ui.t(title),FileDialog.LOAD):new FileDialog((Frame)window,Ui.t(title),FileDialog.LOAD);
        picker.setMultipleMode(many);
        if(kinds.length>0)picker.setFile("*."+String.join(";*.",kinds));
        try{picker.setVisible(true);return picker.getFiles();}finally{picker.dispose();}
    }
    /** For a field that opens with the caret in it and has no title beside it. */
    static final String HINT="orbit.hint";
    private static final String WRONG="orbit.error";
    /** The red frame of a field that has to be corrected. */
    static void wrong(JComponent field,boolean on){field.putClientProperty(WRONG,on);field.repaint();}
    static boolean wrong(JComponent field){return Boolean.TRUE.equals(field.getClientProperty(WRONG));}
    /** Folders have a picker of their own, the one of Windows only steps into them. */
    static java.io.File[] folders(Component owner,String title){
        // It paints itself with the colors of the system, not with those of the cards.
        CardStyle.plain();
        try{
            // Java itself has no Turkish words for it.
            String[] words={"lookInLabelText","Konum:","folderNameLabelText","Klasör adı:","filesOfTypeLabelText","Tür:","acceptAllFileFilterText","Klasörler","cancelButtonText","Vazgeç","cancelButtonToolTipText","Vazgeç",
                "upFolderToolTipText","Üst klasör","homeFolderToolTipText","Masaüstü","newFolderToolTipText","Yeni klasör","listViewButtonToolTipText","Liste","detailsViewButtonToolTipText","Ayrıntılar"};
            for(int i=0;i<words.length;i+=2)UIManager.put("FileChooser."+words[i],Ui.t(words[i+1]));
            var picker=new JFileChooser();picker.setDialogTitle(Ui.t(title));picker.setMultiSelectionEnabled(true);
            picker.setFileSelectionMode(JFileChooser.DIRECTORIES_ONLY);picker.setApproveButtonToolTipText(Ui.t("Klasör seç"));
            return picker.showDialog(owner,Ui.t("Seç"))==JFileChooser.APPROVE_OPTION?picker.getSelectedFiles():new java.io.File[0];
        }finally{CardStyle.tips();}
    }
    interface Start {void open(Object what,boolean folder) throws Exception;}
    /** Hands an address or a file to Windows, or shows the folder of the file. Replaced only by a test. */
    static Start start=(what,folder)->{
        Desktop desk=Desktop.getDesktop();
        if(what instanceof java.net.URI address)desk.browse(address);
        else if(what instanceof java.io.File file){
            if(!folder)desk.open(file);
            else if(desk.isSupported(Desktop.Action.BROWSE_FILE_DIR))desk.browseFileDirectory(file);
            else desk.open(file.getParentFile()==null?file:file.getParentFile());
        }
    };
    static JTextField input(String value,String placeholder){
        var field=new CardStyle.Field(value){
            protected void paintComponent(Graphics context){
                var g=(Graphics2D)context.create();Cards.quality(g);
                g.setColor(getBackground());int arc=CardStyle.arc(getHeight());g.fillRoundRect(0,0,getWidth(),getHeight(),arc,arc);
                if(isFocusOwner()){g.setColor(green);g.setStroke(new BasicStroke(2));g.drawRoundRect(1,1,getWidth()-2,getHeight()-2,arc-2,arc-2);}
                if(wrong(this)){
                    g.setColor(coral);g.setStroke(new BasicStroke(2));
                    g.drawRoundRect(1,1,getWidth()-2,getHeight()-2,arc-2,arc-2);
                }
                super.paintComponent(g);
                if(getDocument().getLength()==0&&(!isFocusOwner()||getClientProperty(HINT)!=null)&&!placeholder.isBlank()){
                    g.setFont(font(12));g.setColor(Cards.muted);g.drawString(Ui.t(placeholder),Math.max(9,getInsets().left+1),(getHeight()+8)/2);
                }
                g.dispose();
            }
        };
        edit(field);field.setOpaque(false);field.getAccessibleContext().setAccessibleName(Ui.t(placeholder));
        Ui.on(field,()->field.getAccessibleContext().setAccessibleName(Ui.t(placeholder)));
        field.addFocusListener(new java.awt.event.FocusAdapter(){
            public void focusGained(java.awt.event.FocusEvent e){field.repaint();}
            public void focusLost(java.awt.event.FocusEvent e){field.repaint();}
        });
        return field;
    }
    static <T extends JTextComponent>T edit(T field) {
        field.setOpaque(true);field.setBackground(ink);field.setForeground(white);field.setCaretColor(green);
        field.setSelectionColor(CardLook.mix(CardLook.GROUND,CardLook.ACCENT,.35));field.setSelectedTextColor(white);field.setFont(font(14));
        field.setBorder(BorderFactory.createEmptyBorder(6,8,6,8));return field;
    }
    static JTextArea area(String value,String hint){
        var a=edit(new CardStyle.Area(value){
            @Override protected void paintComponent(Graphics original){
                Graphics2D g=(Graphics2D)original.create();Cards.quality(g);
                g.setColor(getBackground());g.fillRoundRect(0,0,getWidth(),getHeight(),24,24);
                double changed=ResultMotion.of(this).rest();
                if(changed>0||isFocusOwner()){
                    g.setColor(green);
                    g.setStroke(new BasicStroke(1.4f));g.drawRoundRect(1,1,getWidth()-3,getHeight()-3,22,22);
                }
                if(getDocument().getLength()==0&&!isFocusOwner()){
                    g.setFont(font(13));g.setColor(faint);g.drawString(Ui.t(hint),10,23);
                }
                if(changed>0&&!isEditable())g.translate(0,2.5*changed);
                super.paintComponent(g);g.dispose();
            }
        });
        a.setOpaque(false);a.setLineWrap(true);a.setWrapStyleWord(true);
        a.addFocusListener(new java.awt.event.FocusAdapter(){
            public void focusGained(java.awt.event.FocusEvent e){a.repaint();}
            public void focusLost(java.awt.event.FocusEvent e){a.repaint();}
        });
        return a;
    }
    static JScrollPane scroll(Component body){
        JScrollPane p=new JScrollPane(body);p.setBorder(null);p.setOpaque(false);p.getViewport().setOpaque(false);
        p.getVerticalScrollBar().setUnitIncrement(22);p.getVerticalScrollBar().setPreferredSize(new Dimension(10,0));CardStyle.scrollbar(p);
        return p;
    }
    static void listen(JTextComponent input,Runnable action){
        input.getDocument().addDocumentListener(new DocumentListener(){
            public void insertUpdate(DocumentEvent e){action.run();}
            public void removeUpdate(DocumentEvent e){action.run();}
            public void changedUpdate(DocumentEvent e){action.run();}
        });
    }
    interface Paint {void draw(Graphics2D g,int w,int h);}
    /** A card that is one picture. It gets the room inside the insets, and the dot of an İ or a light may still reach over it. */
    static JComponent face(Card c,Paint draw){
        c.setBorder(null);var face=art((g,w,h)->{g.translate(CardLook.INSET,CardLook.INSET);draw.draw(g,w-2*CardLook.INSET,h-2*CardLook.INSET);});
        c.add(face);return face;
    }
    static JComponent art(Paint draw){
        return new JComponent(){
            protected void paintComponent(Graphics context){
                Graphics2D g=(Graphics2D)context.create();Cards.quality(g);draw.draw(g,getWidth(),getHeight());g.dispose();
            }
        };
    }
    static void label(Graphics2D g,String s,int x,int y,int size,Color color){
        g.setColor(color);g.setFont(font(size));FontMetrics m=g.getFontMetrics();
        g.drawString(s,x-m.stringWidth(s)/2,y+(m.getAscent()-m.getDescent())/2);
    }
    static final class Card extends JPanel {
        final String kind;
        final Properties data;
        final Runnable changed;
        final boolean preview;
        private final List<Timer> pulses=new ArrayList<>();
        private SwingWorker<?,?> job;
        private final Set<Timer> paused=new HashSet<>();
        private volatile boolean closed;
        private java.util.function.Supplier<String> spoken;
        /** What a painted card shows, in words for whoever cannot see it. */
        void speak(java.util.function.Supplier<String> words){spoken=words;}
        @Override public javax.accessibility.AccessibleContext getAccessibleContext(){
            if(accessibleContext==null)accessibleContext=new AccessibleJPanel(){
                @Override public String getAccessibleName(){return spoken==null?super.getAccessibleName():spoken.get();}
            };
            return accessibleContext;
        }
        private Consumer<Boolean> receipt;
        void onWrite(Consumer<Boolean> result){receipt=result;}
        // Do not acknowledge a stale snapshot or retain another widget's data.
        void written(Properties snapshot,UUID id,boolean ok){
            if(closed||preview||receipt==null)return;
            String prefix=id+".d.";
            for(String key:data.stringPropertyNames())
                if(!Objects.equals(snapshot.getProperty(prefix+key),data.getProperty(key)))return;
            var done=receipt;receipt=null;done.accept(ok);
        }
        Card(String kind,Properties data,Runnable changed,boolean preview){
            super(new BorderLayout(9,8));this.kind=kind;this.data=data;this.changed=changed;this.preview=preview;
            setOpaque(false);setBorder(BorderFactory.createEmptyBorder(CardLook.INSET,CardLook.INSET,CardLook.INSET,CardLook.INSET));setPreferredSize(Tools.size(kind));
            if(!preview)addHierarchyListener(e->{
                if((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)!=0)
                    for(Timer t:pulses){if(isShowing()&&!closed&&!paused.contains(t))t.restart();else t.stop();}
            });
        }
        String get(String key,String fallback){return data.getProperty(key,fallback);}
        int number(String key,int fallback){try{return Integer.parseInt(get(key,""));}catch(NumberFormatException ex){return fallback;}}
        void put(String key,String value){
            if(closed||preview||value.equals(data.getProperty(key)))return;
            data.setProperty(key,value);changed.run();
        }
        void head(String title,Component actions){JLabel l=text(title,15,white);top(actions==null?l:row(l,actions));}
        void top(Component x){add(x,BorderLayout.NORTH);}
        void foot(Component x){add(x,BorderLayout.SOUTH);}
        Timer tick(int delay,Runnable action){
            if(preview||closed)return null;
            Timer t=new Timer(delay,e->{if(!closed&&isShowing())action.run();});t.setInitialDelay(0);
            pulses.add(t);if(isShowing())t.start();return t;
        }
        Timer frames(boolean timeSensitive){
            if(preview||closed)return null;
            Timer t=new Timer(16,e->{
                if(closed || !isShowing())return;
                Timer clock=(Timer)e.getSource();
                int interval=Ink.reduced||TimeCards.locked()?500:16;
                if(clock.getDelay()!=interval){clock.setDelay(interval);repaint();}
                if(!TimeCards.locked()&&(!Ink.reduced||timeSensitive))repaint();
            });
            t.setCoalesce(true);t.setInitialDelay(0);pulses.add(t);if(isShowing())t.start();return t;
        }
        void running(Timer t,boolean on){
            if(t==null||closed)return;
            if(on){paused.remove(t);if(isShowing())t.restart();}else{paused.add(t);t.stop();}
        }
        <T> void async(Callable<T> work,Consumer<T> done,Runnable failed){
            if(closed||preview||job!=null)return;
            job=new SwingWorker<T,Void>(){
                protected T doInBackground() throws Exception{return work.call();}
                protected void done(){
                    job=null;if(closed||isCancelled())return;
                    try{done.accept(get());}catch(Exception ex){failed.run();}
                }
            };
            job.execute();
        }
        /** Says that the card works, but only when it takes longer than 0.3 s. Short work ends before, so nothing flashes. */
        void late(Runnable sign){
            var work=job;if(work==null)return;
            Timer t=new Timer(300,e->{if(!closed&&job==work)sign.run();});t.setRepeats(false);t.start();
        }
        private String opened;
        private long openedAt;
        /** Icons are opened with a double click in Windows. The second half never starts the same thing again. */
        boolean twice(String what){
            long now=System.nanoTime();
            if(what.equals(opened)&&now-openedAt<600_000_000L)return true;
            opened=what;openedAt=now;return false;
        }
        boolean closed(){return closed;}
        boolean busy(){return job!=null;}
        void dispose(){closed=true;receipt=null;ResultMotion.dispose(this);CardMotion.dispose(this);TaskFocus.dispose(this);MetricHub.shared.leave(this);HeatHub.shared.leave(this);for(Timer t:pulses)t.stop();pulses.clear();paused.clear();if(job!=null)job.cancel(true);}
        void error(String message){CardSheet.tell(this,message);}
    }
}
