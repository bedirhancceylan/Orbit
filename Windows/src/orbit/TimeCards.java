package orbit;

import javax.swing.*;
import javax.swing.Timer;
import javax.swing.table.DefaultTableModel;
import java.awt.*;
import java.awt.event.*;
import java.awt.geom.*;
import java.nio.file.Path;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.List;

/** One model and one independent alarm per card. All UI work runs on Swing's EDT. */
public final class TimeCards {
    private static final Color BLUE=new Color(57,161,255);
    private static final Color WHITE=new Color(250,251,255);
    private static final Color MUTED=new Color(227,233,249,204);
    private static final Color MINT=new Color(86,221,176);
    private static final int[] PRESETS={1,3,5,10,25};
    private static TimeHistory history=new TimeHistory(null);
    private static final Set<TimeModel> live=new HashSet<>();
    private TimeCards() {}

    public static void initialize(Path appDataDirectory) {history=new TimeHistory(appDataDirectory);}
    static boolean flushHistory() {return history.flush();}
    public static JComponent create(String kind,Properties data,Runnable changed,boolean preview) {
        return new Card(new TimeModel(kind,data,history),changed,preview);
    }
    public static void dispose(JComponent card) {
        if (card instanceof Card c) c.dispose();
    }
    static boolean silence(JComponent card) {
        if (!(card instanceof Card c) || !c.alarm.active()) return false;
        c.alarm.stop();
        c.refresh();
        return true;
    }

    private static final class Card extends JComponent {
        final TimeModel m;
        final Runnable changed;
        final boolean preview;
        final Timer ticker;
        final TimeChime alarm=new TimeChime();
        boolean disposed;
        int hover=-1;
        static final int TOGGLE=0,EDIT=1,RESET=2,HISTORY=3,SKIP=4,LAP=5,LAPS=6,PRESET=10;
        Card(TimeModel model,Runnable changed,boolean preview) {
            m=model;this.changed=changed;this.preview=preview;
            setOpaque(false);
            setPreferredSize(new Dimension(352,176));
            ticker=new Timer(m.watch?40:100,e->pulse(System.currentTimeMillis()));
            ticker.setCoalesce(true);
            if (preview) return;
            if (m.focus) live.add(m);
            setFocusable(true);
            setToolTipText("");
            MouseAdapter pointer=new MouseAdapter(){
                public void mouseClicked(MouseEvent e) {
                    if (SwingUtilities.isLeftMouseButton(e) && e.getClickCount()==1 && !e.isConsumed()
                            && !e.isControlDown() && !e.isShiftDown()) {
                        requestFocusInWindow();
                        action(hit(e));
                    }
                }
                public void mouseMoved(MouseEvent e) {highlight(hit(e));}
                public void mouseExited(MouseEvent e) {highlight(-1);}
            };
            addMouseListener(pointer);addMouseMotionListener(pointer);
            getInputMap().put(KeyStroke.getKeyStroke("SPACE"),"toggle");
            getActionMap().put("toggle",new AbstractAction() {
                public void actionPerformed(ActionEvent e) {action(TOGGLE);}
            });
            // The host needs to finish registering the card before a recovered
            // deadline is allowed to trigger the first persistence callback.
            SwingUtilities.invokeLater(()->pulse(System.currentTimeMillis()));
        }
        void dispose() {
            if (disposed) return;
            disposed=true;ticker.stop();alarm.stop();
            if (!preview) {
                live.remove(m);
                if (m.focus) {
                    var entry=m.activeEntry(System.currentTimeMillis());
                    if (entry!=null) m.history.save(entry);
                }
            }
        }
        int option(String key,int count) {
            try {
                int n=Integer.parseInt(m.data.getProperty("time."+key,"0"));
                return n>=0 && n<count ? n:0;
            } catch (NumberFormatException ex) {return 0;}
        }
        void pulse(long now) {
            if (disposed || preview) return;
            OptionalLong end=m.expire(now);
            if (end.isPresent()) {
                changed.run();
                if (m.audible(end.getAsLong(),now)) alarm.play(option("sound",TimeChime.NAMES.length),option("repeat",TimeChime.DURATIONS.length));
            }
            refresh();
        }
        void refresh() {
            if (!disposed && (m.running() || alarm.active())) {
                if (!ticker.isRunning()) ticker.start();
            } else ticker.stop();
            if (isShowing()) repaint();
        }
        void highlight(int hit) {
            if (hover==hit) return;
            hover=hit;
            setCursor(Cursor.getPredefinedCursor(hit<0 ? Cursor.DEFAULT_CURSOR:Cursor.HAND_CURSOR));
            repaint();
        }
        boolean compact() {return !m.watch && !m.focus && getWidth()<getHeight()*1.5;}
        int hit(MouseEvent e) {
            if (alarm.active()) return TOGGLE;
            int x=e.getX()*(compact()?176:352)/Math.max(1,getWidth());
            int y=e.getY()*176/Math.max(1,getHeight());
            if (compact()) {
                if (x>131 && y<46) return EDIT;
                if (x>131 && y>130) return RESET;
                return y>=47 && y<=91 ? EDIT:TOGGLE;
            }
            if (Ink.active(this) && !m.watch) {
                if(y<110)return x>=147?EDIT:TOGGLE;
                if(x<110)return TOGGLE;
                if(x<150)return RESET;
                if(x<185)return EDIT;
                if(m.focus)return x<225?PRESET:x<264?PRESET+1:x<313?HISTORY:SKIP;
                return PRESET+Math.min(4,(x-185)/32);
            }
            if (y>=117) {
                if (m.watch) return x<123 ? LAP:x<229 ? LAPS:RESET;
                if (m.focus) return x<91 ? PRESET:x<169 ? PRESET+1:x<274 ? HISTORY:SKIP;
                return PRESET+Math.max(0,Math.min(4,(x-16)/65));
            }
            if (x<110) return TOGGLE;
            if (x>=296) return y<56 && !m.watch ? EDIT:RESET;
            return m.watch ? TOGGLE:EDIT;
        }
        @Override public String getToolTipText(MouseEvent e) {
            if (alarm.active()) return "Alarmı sustur";
            return switch (hit(e)) {
                case TOGGLE->m.running()?"Duraklat":"Başlat / devam et";
                case EDIT->"Süre, etiket ve alarm sesi";
                case RESET->"Sıfırla";
                case LAP->"Tur kaydet";
                case LAPS->"Tur sürelerini gör";
                case HISTORY->"Konuya göre günlük çalışma";
                case SKIP->"Sonraki aşamaya geç";
                default->"Hazır süreyi seç";
            };
        }
        void action(int cmd) {
            if (disposed || preview || cmd<0) return;
            long now=System.currentTimeMillis();
            pulse(now);
            if (alarm.active()) {alarm.stop();refresh();return;}
            if (cmd==EDIT) {settings();return;}
            if (cmd==HISTORY) {showHistory();return;}
            if (cmd==LAPS) {showLaps();return;}
            if (cmd==RESET || cmd>=PRESET) {
                if (m.active() && JOptionPane.showConfirmDialog(this,
                        m.focus ? "Geçen çalışma süresi kaydedilecek. Turu sıfırla?" : "Geçerli süreyi sıfırla?",
                        "Orbit",JOptionPane.OK_CANCEL_OPTION)!=JOptionPane.OK_OPTION) return;
                if (disposed) return;
                m.reset(System.currentTimeMillis());
                if (cmd>=PRESET) {
                    int min=m.focus ? (cmd==PRESET?25:50):PRESETS[cmd-PRESET];
                    m.data.setProperty("time.duration0",Long.toString(min*60000L));
                    if (m.focus) m.data.setProperty("time.duration1",min==25?"300000":"600000");
                }
            } else if (cmd==LAP) {
                if (!m.split(now)) return;
            } else if (cmd==SKIP) m.skip(now);
            else m.toggle(now);
            alarm.stop();changed.run();refresh();
        }

        @Override protected void paintComponent(Graphics original) {
            Graphics2D g=(Graphics2D)original.create();
            try {
                g.setRenderingHint(RenderingHints.KEY_ANTIALIASING,RenderingHints.VALUE_ANTIALIAS_ON);
                g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING,RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
                g.setRenderingHint(RenderingHints.KEY_FRACTIONALMETRICS,RenderingHints.VALUE_FRACTIONALMETRICS_ON);
                boolean small=compact();
                g.scale(getWidth()/(small?176.0:352.0),getHeight()/176.0);
                long now=System.currentTimeMillis();
                long value=m.value(now);
                if(preview && Ink.active(this))value=Math.max(0,value-Ink.demoTime(this)%m.length());
                String time=TimeModel.clock(value,m.watch);
                Color accent=alarm.active()?new Color(255,191,76):m.focus && !m.studying()?MINT:BLUE;
                double fraction=m.watch ? (m.elapsed(now)%60000)/60000.0:(double)value/m.length();
                if (!small && !m.watch && Ink.active(this)) {
                    ink(g,time,value,fraction);return;
                }
                int diameter=small?132:82;
                int x=small?22:18,y=small?22:18;
                g.setStroke(new BasicStroke(small?5f:4.2f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                g.setColor(new Color(255,255,255,38));g.drawOval(x,y,diameter,diameter);
                g.setPaint(new GradientPaint(x,y,accent.brighter(),x+diameter,y+diameter,accent));
                g.draw(new Arc2D.Double(x,y,diameter,diameter,90,-360*fraction,Arc2D.OPEN));
                if (small) {
                    text(g,time,33,82,110,28,true,WHITE);
                    play(g,88,111,true);
                    icon(g,154,22,true);
                    icon(g,154,154,false);
                    if (alarm.active()) text(g,"Sustur",52,48,72,12,true,accent);
                    return;
                }
                play(g,59,59,false);
                text(g,time,117,63,181,39,false,WHITE);
                String label;
                if (alarm.active()) label="Alarmı sustur";
                else if (alarm.unavailable()) label="Ses aygıtı kullanılamıyor";
                else if (m.focus) label=(m.running()?"":m.active()?"Durdu · ":"")+m.stage()+" · "+(m.phase()/2+1)+"/4";
                else if (m.watch) label=m.running()?"Kronometre":m.active()?"Duraklatıldı":"Başlatmaya hazır";
                else label=m.done()?"Süre doldu":m.active()&&!m.running()?"Duraklatıldı":TimeModel.editable(m.length())+(m.length()%60000==0?" dk":" süre");
                if (!m.watch) {
                    String title=m.topic();
                    if (title.isEmpty()) title="Zamanlayıcı";
                    text(g,title,118,25,182,13,false,MUTED);
                    icon(g,321,29,true);icon(g,321,85,false);
                } else icon(g,318,57,false);
                text(g,label,118,88,180,14,false,alarm.active()?accent:MUTED);
                if (m.focus) {
                    for(int i=0;i<4;i++) {
                        g.setColor(i<=m.phase()/2 ? accent : new Color(255,255,255,48));
                        g.fillRoundRect(119+i*40,99,35,4,4,4);
                    }
                    pill(g,15,73,"25/5",PRESET,m.duration(0)==1500000 && m.duration(1)==300000);
                    pill(g,92,73,"50/10",PRESET+1,m.duration(0)==3000000 && m.duration(1)==600000);
                    pill(g,169,101,"Günlük",HISTORY,false);pill(g,274,64,"Atla",SKIP,false);
                } else if (m.watch) {
                    pill(g,15,102,"Tur",LAP,m.running());
                    pill(g,123,102,"Turlar · "+m.laps().size(),LAPS,false);
                    pill(g,231,106,"Sıfırla",RESET,false);
                } else {
                    for (int i=0;i<5;i++) pill(g,15+i*65,61,Integer.toString(PRESETS[i]),PRESET+i,m.length()==PRESETS[i]*60000L);
                }
            } finally {g.dispose();}
        }
        void ink(Graphics2D g,String time,long value,double fraction) {
            Color tint=m.focus?Ink.lime:Ink.orange;
            String label=m.focus?(m.studying()?m.topic():m.stage()):TimeModel.editable(m.length())+(m.length()%60000==0?" dk":"");
            if(!m.running() && m.active())label="Duraklatıldı";
            if(m.done())label="Süre doldu";
            if(alarm.unavailable())label="Ses aygıtı yok";
            text(g,label,22,35,156,17,false,tint);
            text(g,time,19,88,157,47,false,WHITE);
            if(m.focus)Ink.flower(g,258,65,m.studying()?1-fraction:1);
            else Ink.dial(g,258,64,fraction,value);
            g.setColor(tint);g.fillRoundRect(17,119,92,36,36,36);
            text(g,alarm.active()?"Sustur":m.running() || preview && Ink.demoTime(this)>0?"Duraklat":m.active()?"Devam et":"Başlat",20,142,86,14,true,Ink.black);
            icon(g,130,137,false);icon(g,166,137,true);
            if(m.focus) {
                text(g,"25",184,142,40,14,true,m.duration(0)==1500000?tint:WHITE);
                text(g,"50",225,142,39,14,true,m.duration(0)==3000000?tint:WHITE);
                text(g,"Geçmiş",264,142,49,11,true,WHITE);
                text(g,"Atla",314,142,28,11,true,WHITE);
            } else for(int i=0;i<5;i++)text(g,""+PRESETS[i],185+i*32,142,32,14,true,m.length()==PRESETS[i]*60000L?tint:WHITE);
        }
        void play(Graphics2D g,int x,int y,boolean small) {
            if (small || hover==TOGGLE) {
                g.setColor(new Color(255,255,255,hover==TOGGLE?50:25));
                g.fillOval(x-17,y-17,34,34);
            }
            g.setColor(WHITE);
            if (alarm.active()) g.fillRoundRect(x-7,y-7,14,14,4,4);
            else if (m.running()) {
                g.fillRoundRect(x-8,y-10,6,20,4,4);g.fillRoundRect(x+2,y-10,6,20,4,4);
            } else {
                int size=small?7:11;
                g.fillPolygon(new int[]{x-size+3,x-size+3,x+size+3},new int[]{y-size-1,y+size+1,y},3);
            }
        }
        void icon(Graphics2D g,int x,int y,boolean edit) {
            g.setColor(new Color(255,255,255,hover==(edit?EDIT:RESET)?54:18));
            g.fillOval(x-14,y-14,28,28);
            g.setColor(WHITE);g.setStroke(new BasicStroke(1.4f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
            if (edit) {
                for(int j=-1;j<=1;j++) {
                    int k=j==0 ? 3:-3;
                    g.drawLine(x-7,y+j*5,x+7,y+j*5);g.fillOval(x+k-2,y+j*5-2,4,4);
                }
            } else {
                g.drawArc(x-6,y-6,12,12,85,-300);
                g.drawPolyline(new int[]{x+2,x-1,x+2},new int[]{y-9,y-6,y-3},3);
            }
        }
        void pill(Graphics2D g,int x,int w,String title,int cmd,boolean selected) {
            g.setColor(new Color(255,255,255,hover==cmd?54:22));
            g.fillRoundRect(x,121,w,37,35,35);
            if (selected) {
                g.setColor(BLUE);g.setStroke(new BasicStroke(1.6f));
                g.drawRoundRect(x,121,w,37,35,35);
            }
            text(g,title,x+6,145,w-12,15,true,selected||hover==cmd?WHITE:MUTED);
        }
        static void text(Graphics2D g,String s,int x,int baseline,int w,int size,boolean center,Color color) {
            Font f=new Font(Font.SANS_SERIF,Font.BOLD,size);
            FontMetrics metrics=g.getFontMetrics(f);
            while (metrics.stringWidth(s)>w && size>12) metrics=g.getFontMetrics(f=f.deriveFont((float)--size));
            if (metrics.stringWidth(s)>w) {
                int n=s.length();
                while (n>0 && metrics.stringWidth(s.substring(0,n)+"…")>w) n--;
                s=s.substring(0,n)+"…";
            }
            g.setFont(f);g.setColor(color);
            g.drawString(s,x+(center?(w-metrics.stringWidth(s))/2:0),baseline);
        }

        static void row(JPanel panel,String name,JComponent field) {
            panel.add(new JLabel(name));panel.add(field);
        }
        void settings() {
            JPanel form=new JPanel(new GridLayout(0,2,14,9));
            JComboBox<String> title=new JComboBox<>(m.focus?m.history.recent().toArray(String[]::new):new String[0]);
            title.setEditable(true);title.getEditor().setItem(m.data.getProperty("time.label",""));
            row(form,m.focus?"Çalışma konusu":"Etiket",title);
            JTextField[] fields=new JTextField[m.focus?3:1];
            for (int i=0;i<fields.length;i++) {
                fields[i]=new JTextField(TimeModel.editable(m.duration(i)),12);
                row(form,m.focus?new String[]{"Odak","Mola","Uzun mola"}[i]:"Süre",fields[i]);
            }
            JCheckBox auto=new JCheckBox("Otomatik geçiş",Boolean.parseBoolean(m.data.getProperty("time.auto","true")));
            if (m.focus) row(form,"Tur bittiğinde",auto);
            JComboBox<String> voice=new JComboBox<>(TimeChime.NAMES);
            voice.setSelectedIndex(option("sound",TimeChime.NAMES.length));
            JComboBox<String> repeat=new JComboBox<>(TimeChime.DURATIONS);
            repeat.setSelectedIndex(option("repeat",TimeChime.DURATIONS.length));
            TimeChime sample=new TimeChime();
            JButton listen=new JButton("Dinle");
            listen.addActionListener(e->sample.play(voice.getSelectedIndex(),0));
            JPanel sound=new JPanel(new BorderLayout(6,0));sound.add(voice);sound.add(listen,BorderLayout.EAST);
            row(form,"Alarm sesi",sound);row(form,"Çalma",repeat);
            JLabel hint=new JLabel("Dakika, dk:sn veya sa:dk:sn • 90 = 90 dakika");
            JPanel body=new JPanel(new BorderLayout(0,14));
            body.add(form);body.add(hint,BorderLayout.SOUTH);
            String caption=m.focus?"Odak ve mola":"Zamanlayıcı";
            try {
                while (!disposed) {
                    SwingUtilities.invokeLater(()->{fields[0].requestFocusInWindow();fields[0].selectAll();});
                    if (JOptionPane.showConfirmDialog(this,body,caption,JOptionPane.OK_CANCEL_OPTION,
                            JOptionPane.PLAIN_MESSAGE)!=JOptionPane.OK_OPTION || disposed) return;
                    long[] durations=new long[fields.length];
                    boolean different=false;
                    try {
                        for (int i=0;i<fields.length;i++) {
                            durations[i]=TimeModel.parse(fields[i].getText());
                            different|=durations[i]!=m.duration(i);
                        }
                    } catch (IllegalArgumentException invalid) {
                        hint.setText("1 saniye ile 24 saat arasında bir süre yaz. Ör. 26:20");
                        hint.setForeground(new Color(214,80,53));continue;
                    }
                    String subject=Objects.toString(title.getEditor().getItem(),"").strip();
                    if (subject.length()>80) {
                        hint.setText("Etiket en fazla 80 karakter olabilir.");continue;
                    }
                    if (different && m.active() && JOptionPane.showConfirmDialog(this,
                            "Süre değişikliği mevcut turu sıfırlayacak. Devam edilsin mi?",
                            caption,JOptionPane.OK_CANCEL_OPTION)!=JOptionPane.OK_OPTION) continue;
                    if (disposed) return;
                    long now=System.currentTimeMillis();
                    pulse(now);
                    boolean relabel=!different && m.studying() && m.running() && !subject.equals(m.topic());
                    if (different) m.reset(now);
                    else if (relabel) m.toggle(now);
                    m.data.setProperty("time.label",subject);
                    for (int i=0;i<fields.length;i++) m.data.setProperty("time.duration"+i,Long.toString(durations[i]));
                    if (m.focus) m.data.setProperty("time.auto",Boolean.toString(auto.isSelected()));
                    m.data.setProperty("time.sound",Integer.toString(voice.getSelectedIndex()));
                    m.data.setProperty("time.repeat",Integer.toString(repeat.getSelectedIndex()));
                    if (relabel) m.toggle(now);
                    changed.run();refresh();return;
                }
            } finally {sample.stop();}
        }
        static JTable table(String... columns) {
            JTable table=new JTable(new DefaultTableModel(columns,0){
                public boolean isCellEditable(int row,int col) {return false;}
            });
            table.setRowHeight(30);table.setShowGrid(false);
            table.getTableHeader().setReorderingAllowed(false);
            table.setPreferredScrollableViewportSize(new Dimension(416,208));
            return table;
        }
        void showLaps() {
            JTable table=table("Tur","Süre","Toplam");
            DefaultTableModel rows=(DefaultTableModel)table.getModel();
            List<Long> times=m.laps();
            for (int i=times.size()-1;i>=0;i--) {
                long ms=times.get(i);
                rows.addRow(new Object[]{i+1,TimeModel.clock(ms-(i==0?0:times.get(i-1)),true),TimeModel.clock(ms,true)});
            }
            JOptionPane.showMessageDialog(this,times.isEmpty()?"Kronometre çalışırken Tur düğmesine bas.":new JScrollPane(table),
                    "Tur süreleri",JOptionPane.PLAIN_MESSAGE);
        }
        void showHistory() {
            m.history.flush();
            ZoneId zone=ZoneId.systemDefault();
            DateTimeFormatter format=DateTimeFormatter.ofPattern("d MMMM yyyy · EEEE",Locale.forLanguageTag("tr"));
            LocalDate[] day={LocalDate.now(zone)};
            JButton before=new JButton("‹"),today=new JButton("Bugün"),after=new JButton("›");
            JLabel title=new JLabel(),summary=new JLabel();
            JTable table=table("Çalışma konusu","Toplam süre");
            table.getColumnModel().getColumn(0).setPreferredWidth(277);
            var rows=(DefaultTableModel)table.getModel();
            Runnable show=()->{
                title.setText(format.format(day[0]));
                after.setEnabled(day[0].isBefore(LocalDate.now(zone)));
                var totals=m.history.totals(day[0],zone,live,System.currentTimeMillis());
                long sum=totals.values().stream().mapToLong(Long::longValue).sum();
                rows.setRowCount(0);
                totals.entrySet().stream().sorted(Map.Entry.<String,Long>comparingByValue().reversed()).forEach(pair->
                        rows.addRow(new Object[]{pair.getKey(),TimeModel.clock(pair.getValue(),false)}));
                summary.setText(sum==0?"Bu gün için kayıt yok":totals.size()+" konu  •  "+TimeModel.clock(sum,false)+" toplam");
            };
            before.addActionListener(e->{day[0]=day[0].minusDays(1);show.run();});
            after.addActionListener(e->{day[0]=day[0].plusDays(1);show.run();});
            today.addActionListener(e->{day[0]=LocalDate.now(zone);show.run();});
            show.run();
            JPanel navigation=new JPanel(new BorderLayout());
            JPanel step=new JPanel(new FlowLayout(FlowLayout.RIGHT,5,0));
            step.add(before);step.add(today);step.add(after);
            navigation.add(title);navigation.add(step,BorderLayout.EAST);
            JPanel body=new JPanel(new BorderLayout(0,13));
            body.add(navigation,BorderLayout.NORTH);body.add(new JScrollPane(table));body.add(summary,BorderLayout.SOUTH);
            if (m.history.warning()) {
                JPanel footer=new JPanel(new GridLayout(0,1,0,5));
                footer.add(summary);footer.add(new JLabel("Bazı kayıtlar diske yazılamadı veya okunamadı."));
                body.add(footer,BorderLayout.SOUTH);
            }
            JOptionPane.showMessageDialog(this,body,"Günlük çalışma",JOptionPane.PLAIN_MESSAGE);
        }
    }
}
