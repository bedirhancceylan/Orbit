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
    private record Info(String name,String category,int height) {}
    private static final Map<String,Info> entries = new LinkedHashMap<>();
    private static void group(String category,String... pairs) {
        for(int i=0;i<pairs.length;i+=2){
            String id=pairs[i], title=pairs[i+1];
            entries.put(id,new Info(title.replace("*",""),category,title.startsWith("*")?352:176));
        }
    }
    static {
        group("Saat ve sayaç","clock","Analog saat","digital","Sade saat","flip","Kartlı saat",
            "word","Kelime saati","world","Dünya saati","countdown","Geri sayım","progress","Dönem ilerlemesi");
        group("Günlük","calendar","*Takvim","weather","Hava durumu","tasks","*Görevler");
        group("Çalışma alanı","note","Not","reading","*Okuma listesi","files","*Dosya rafı","apps","*Uygulamalar","words","*Metin sayacı");
        group("Araçlar","calculator","*Hesap makinesi","units","Birim çevirici","color","Renk seçici");
        group("Sistem","system","Sistem","cpu","İşlemci yükü","ram","Bellek","disks","Diskler");
        group("Sağlık","water","Su","breathe","Nefes");
        group("Finans","budget","*Aylık bütçe","rates","Döviz");
        group("Geliştirme","compare","*Metin karşılaştır","codec","*Base64 ve URL","epoch","Unix zamanı","checksum","Dosya özeti");
        group("3B ve görsel","stars","Yıldızlar","moon","Ay evresi","cube","Dönen küp");
        group("Keyif","photo","*Fotoğraf");
    }
    private static Info info(String kind) {
        Info info=entries.get(kind);
        if(info==null) throw new IllegalArgumentException("Bilinmeyen araç: "+kind);
        return info;
    }
    public static List<String> kinds(){return List.copyOf(entries.keySet());}
    public static String name(String kind){return info(kind).name;}
    public static String category(String kind){return info(kind).category;}
    public static Dimension size(String kind){return new Dimension(352,info(kind).height);}
    public static JComponent create(String kind,Properties data,Runnable changed,boolean preview){
        Card c=new Card(kind,preview?new Properties():data,changed,preview);
        switch(kind){
            case "clock","digital","flip","word","world","calendar","countdown","progress" -> ToolTime.build(c);
            case "water","breathe","stars","moon","cube","system","cpu","ram","disks" -> ToolVisual.build(c);
            case "weather","rates" -> ToolOnline.build(c);
            default -> ToolWork.build(c);
        }
        return c;
    }
    public static void dispose(JComponent card){if(card instanceof Card c)c.dispose();}

    static final Color white=new Color(245,247,255), faint=new Color(193,205,230), blue=new Color(105,192,255),
        green=new Color(92,229,179), coral=new Color(255,145,129), violet=new Color(190,164,255), ink=new Color(31,35,49);
    static final Locale tr=Locale.forLanguageTag("tr-TR");
    static Font font(int size){return new Font("Dialog",size>=15?Font.BOLD:Font.PLAIN,size);}
    static JPanel panel(LayoutManager layout){JPanel p=new JPanel(layout);p.setOpaque(false);return p;}
    static JPanel grid(int rows,int cols,Component... parts){
        JPanel p=panel(new GridLayout(rows,cols,6,5));for(Component part:parts)p.add(part);return p;
    }
    static JPanel row(Component main, Component end){
        JPanel p=panel(new BorderLayout(8,0));p.add(main);p.add(end,BorderLayout.EAST);return p;
    }
    static JLabel text(String value,int size,Color color){
        JLabel l=new JLabel();l.putClientProperty("html.disable",true);l.setText(value);
        l.setFont(font(size));l.setForeground(color);return l;
    }
    static JLabel center(String value,int size,Color color){
        JLabel l=text(value,size,color);l.setHorizontalAlignment(SwingConstants.CENTER);return l;
    }
    static JButton button(String title,Runnable action){
        JButton b=new JButton(title){
            protected void paintComponent(Graphics context){
                Graphics2D g=(Graphics2D)context.create();smooth(g);
                boolean hot=getModel().isRollover()||isFocusOwner();
                g.setColor(new Color(150,180,255,getModel().isPressed()?105:hot?76:36));
                g.fillRoundRect(0,0,getWidth(),getHeight(),16,16);g.dispose();super.paintComponent(context);
            }
        };
        b.setUI(new javax.swing.plaf.basic.BasicButtonUI());
        b.setOpaque(false);b.setFocusPainted(false);b.setContentAreaFilled(false);b.setBorderPainted(false);
        b.setRolloverEnabled(true);b.setFont(font(12).deriveFont(Font.BOLD));b.setForeground(white);
        b.setBorder(BorderFactory.createEmptyBorder(6,10,6,10));b.setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
        b.addActionListener(e->action.run());return b;
    }
    static JTextField input(String value,String placeholder){
        var field=new JTextField(value){
            protected void paintComponent(Graphics context){
                var g=(Graphics2D)context.create();Cards.quality(g);
                g.setColor(ink);g.fillRoundRect(0,0,getWidth(),getHeight(),16,16);
                if(isFocusOwner()){g.setColor(blue);g.drawRoundRect(0,0,getWidth()-1,getHeight()-1,16,16);}
                super.paintComponent(g);
                if(getDocument().getLength()==0&&!isFocusOwner()&&!placeholder.isBlank()){
                    g.setFont(font(12));g.setColor(Cards.muted);g.drawString(placeholder,9,(getHeight()+8)/2);
                }
                g.dispose();
            }
        };
        edit(field);field.setOpaque(false);field.getAccessibleContext().setAccessibleName(placeholder);
        field.addFocusListener(new java.awt.event.FocusAdapter(){
            public void focusGained(java.awt.event.FocusEvent e){field.repaint();}
            public void focusLost(java.awt.event.FocusEvent e){field.repaint();}
        });
        return field;
    }
    static <T extends JTextComponent>T edit(T field) {
        field.setOpaque(true);field.setBackground(ink);field.setForeground(white);field.setCaretColor(blue);
        field.setSelectionColor(new Color(55,92,149));field.setSelectedTextColor(white);field.setFont(font(14));
        field.setBorder(BorderFactory.createEmptyBorder(6,8,6,8));return field;
    }
    static JTextArea area(String value){JTextArea a=edit(new JTextArea(value));a.setLineWrap(true);a.setWrapStyleWord(true);return a;}
    static JScrollPane scroll(Component body){
        JScrollPane p=new JScrollPane(body);p.setBorder(null);p.setOpaque(false);p.getViewport().setOpaque(false);
        p.getVerticalScrollBar().setUnitIncrement(22);p.getVerticalScrollBar().setPreferredSize(new Dimension(10,0));
        return p;
    }
    static void listen(JTextComponent input,Runnable action){
        input.getDocument().addDocumentListener(new DocumentListener(){
            public void insertUpdate(DocumentEvent e){action.run();}
            public void removeUpdate(DocumentEvent e){action.run();}
            public void changedUpdate(DocumentEvent e){action.run();}
        });
    }
    static void smooth(Graphics2D g){
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING,RenderingHints.VALUE_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING,RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
    }
    interface Paint {void draw(Graphics2D g,int w,int h);}
    static JComponent art(Paint draw){
        return new JComponent(){
            protected void paintComponent(Graphics context){
                Graphics2D g=(Graphics2D)context.create();smooth(g);draw.draw(g,getWidth(),getHeight());g.dispose();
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
        private boolean closed;
        Card(String kind,Properties data,Runnable changed,boolean preview){
            super(new BorderLayout(9,8));this.kind=kind;this.data=data;this.changed=changed;this.preview=preview;
            setOpaque(false);setBorder(BorderFactory.createEmptyBorder(14,14,14,14));setPreferredSize(Tools.size(kind));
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
                int interval=Ink.reduced?500:16;
                if(clock.getDelay()!=interval){clock.setDelay(interval);repaint();}
                if(!Ink.reduced||timeSensitive)repaint();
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
        boolean closed(){return closed;}
        boolean busy(){return job!=null;}
        void dispose(){closed=true;for(Timer t:pulses)t.stop();pulses.clear();paused.clear();if(job!=null)job.cancel(true);}
        String ask(String prompt,String initial){
            if(preview||closed)return null;
            return (String)JOptionPane.showInputDialog(this,prompt,Tools.name(kind),JOptionPane.PLAIN_MESSAGE,null,null,initial);
        }
        void error(String message){
            if(!preview&&!closed)JOptionPane.showMessageDialog(this,message,Tools.name(kind),JOptionPane.WARNING_MESSAGE);
        }
    }
}
