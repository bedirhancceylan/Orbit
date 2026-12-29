package orbit;

import java.awt.BorderLayout;
import java.awt.Color;
import java.awt.Cursor;
import java.awt.Desktop;
import java.awt.Dimension;
import java.awt.Font;
import java.awt.Graphics;
import java.awt.Graphics2D;
import java.awt.GridLayout;
import java.awt.RenderingHints;
import java.awt.event.HierarchyEvent;
import java.net.URI;
import java.nio.file.Path;
import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Properties;
import java.util.Set;
import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JComponent;
import javax.swing.JFileChooser;
import javax.swing.JLabel;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.SwingUtilities;
import javax.swing.Timer;
import javax.swing.filechooser.FileNameExtensionFilter;
import static orbit.UsageProtocol.*;

/** One explicitly attached, in-memory Codex session shared by visible cards. */
public final class UsageCard extends JPanel {
    private static final long serialVersionUID = 1;
    private enum Provider {
        CODEX("Codex", "https://chatgpt.com/codex/settings/usage"),
        CLAUDE("Claude", "https://claude.ai/settings/usage"),
        CURSOR("Cursor", "https://cursor.com/dashboard/spending"),
        COPILOT("Copilot", "https://github.com/settings/copilot");
        final String title;
        final URI url;
        Provider(String title, String url) { this.title = title; this.url = URI.create(url); }
    }
    private static final Color WHITE = new Color(246,248,255), MUTED = new Color(193,205,231);
    private static final Color BLUE = new Color(107,197,255), GREEN = new Color(95,224,182);
    private static final DateTimeFormatter DATE = DateTimeFormatter.ofPattern("d MMM HH:mm", Locale.forLanguageTag("tr"))
            .withZone(ZoneId.systemDefault());
    private static final Session SESSION = new Session();
    private final Properties data;
    private final transient Runnable changed;
    private final boolean preview;
    private boolean closed;
    private Provider provider = Provider.CODEX;
    private boolean browserError;

    public static JComponent create(Properties data, Runnable changed, boolean preview) {
        return new UsageCard(data, changed, preview);
    }
    public static void dispose(JComponent view) {
        if (view instanceof UsageCard card) {
            card.closed = true;
            SESSION.visible(card, false);
        }
    }
    private UsageCard(Properties data, Runnable changed, boolean preview) {
        super(new BorderLayout(0, 8));
        this.data = data;
        addPropertyChangeListener(Ink.flag,e->drawCard());
        this.changed = changed;
        this.preview = preview;
        setPreferredSize(new Dimension(352,220));
        setOpaque(false);
        setBorder(BorderFactory.createEmptyBorder(14,14,14,14));
        if (!preview) {
            try { provider = Provider.valueOf(data.getProperty("limitsProvider", "CODEX")); }
            catch (IllegalArgumentException ignored) { }
            addHierarchyListener(e -> {
                if ((e.getChangeFlags() & HierarchyEvent.SHOWING_CHANGED) != 0) sync();
            });
        }
        drawCard();
    }

    private void sync() {
        boolean showing = !closed && !preview && isShowing();
        SESSION.visible(this, showing && provider == Provider.CODEX);
        if (showing) drawCard();
    }
    private void select(Provider next) {
        if (preview || closed || next == provider) return;
        provider = next;
        browserError = false;
        data.setProperty("limitsProvider", next.name());
        changed.run();
        sync();
    }
    private static JPanel row(int rows, int columns) {
        var p = new JPanel(new GridLayout(rows, columns, 5, 4));
        p.setOpaque(false);
        return p;
    }
    private static JLabel label(String text, int size, Color color) {
        var l = new JLabel(text);
        l.setFont(new Font("Dialog", size >= 14 ? Font.BOLD : Font.PLAIN, size));
        l.setForeground(color);
        return l;
    }
    private JButton button(String title, boolean primary, Runnable runnable) {
        var b = new JButton(title) {
            @Override protected void paintComponent(Graphics graphics) {
                Graphics2D g = (Graphics2D)graphics.create();
                g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
                boolean hot = isFocusOwner() || getModel().isRollover();
                g.setColor(primary ? new Color(89,100,230,hot ? 245 : 190) : new Color(150,184,255, hot ? 80 : 38));
                g.fillRoundRect(0,0,getWidth(),getHeight(),16,16);
                g.dispose();
                super.paintComponent(graphics);
            }
        };
        b.setOpaque(false);
        b.setContentAreaFilled(false);
        b.setBorder(BorderFactory.createEmptyBorder(7,3,7,3));
        b.setFocusPainted(false);
        b.setForeground(WHITE);
        b.setFont(new Font("Dialog",Font.BOLD,12));
        if (!preview) {
            b.setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
            b.addActionListener(e -> { if (!closed) runnable.run(); });
        }
        return b;
    }
    private void drawCard() {
        if (closed) return;
        removeAll();
        JPanel tabs = row(1,4);
        for (var p : Provider.values()) tabs.add(button(p.title, provider == p, () -> select(p)));
        add(tabs, BorderLayout.NORTH);
        JPanel body = row(0,1);
        JPanel actions = row(1,0);
        String heading = provider.title + " limitlerin";
        String note = "Kullanım bilgilerini tarayıcıda görüntüle.";
        String info = "Bu sağlayıcı için kart içinde canlı veri yok.";
        if (browserError) {
            heading = "Tarayıcı açılamadı";
            note = "Varsayılan tarayıcını kontrol et.";
            info = "";
        } else if (provider == Provider.CODEX) {
            boolean busy = !preview && SESSION.job != null;
            boolean active = !preview && SESSION.exe != null;
            if (busy) {
                heading = "Codex’e bağlanıyor…";
                note = "Gerekirse girişini tarayıcıda tamamla.";
                info = "Orbit parola veya API anahtarı istemez.";
                actions.add(button("İptal",false,() -> SESSION.stop("İşlem iptal edildi.")));
            } else if (active) {
                heading = "Kalan kullanım";
                note = "Şu anda güncel veri yok.";
                info = "Bu oturumu tarayıcıda da kontrol edebilirsin.";
                actions.add(button("Yenile",true,() -> SESSION.begin(SESSION.exe,Action.REFRESH)));
                actions.add(button("Çıkış",false,() -> {
                    if (JOptionPane.showConfirmDialog(this, "Orbit’in Codex oturumu kapatılsın mı?",
                            "AI Limitleri", JOptionPane.YES_NO_OPTION) == JOptionPane.YES_OPTION)
                        SESSION.begin(SESSION.exe,Action.LOGOUT);
                }));
            } else {
                note = "Kalan hakkını bu kartta gör.";
                info = "Bağlanmak için Codex uygulamasını seç.";
                if(!preview)actions.add(button("Bağlan",true,this::choose));
            }
            if (!preview && SESSION.message != null) {
                note = SESSION.message;
                info = "Web’de aç ile sağlayıcının paneline geçebilirsin.";
            }
        }
        boolean gauges=Ink.active(this) && provider==Provider.CODEX && !browserError &&
            (preview || SESSION.job==null && !SESSION.windows.isEmpty());
        if(gauges) {
            body=row(1,0);
            var windows=preview?java.util.List.of(new Window(68,300,0),new Window(42,10080,0)):SESSION.windows;
            int i=0;
            for(Window w:windows) {
                String title=w.minutes()==10080?"7 gün":w.minutes()==0?"Limit":w.minutes()%60==0?w.minutes()/60+" saat":w.minutes()+" dk";
                boolean expired=w.resetSeconds()>0 && w.resetSeconds()<=Instant.now().getEpochSecond();
                String stamp=w.resetSeconds()==0?"":DATE.format(Instant.ofEpochSecond(w.resetSeconds()));
                body.add(Ink.quota(this,title,w.remaining(),stamp,expired,new Color(i++==0?0x60f0d1:0x59b9ff)));
            }
        }else{
        body.add(label(heading,16,WHITE));
        if(preview){
            body.add(meter(new Window(68,300,0)));body.add(meter(new Window(42,10080,0)));
        }else if (!browserError && provider == Provider.CODEX && SESSION.job == null && !SESSION.windows.isEmpty()) {
            for (Window w : SESSION.windows) body.add(meter(w));
            if (SESSION.windows.size() == 1) body.add(label("Görünürken dakikada bir yenilenir.",12,MUTED));
        } else {
            body.add(label(note,13,BLUE));
            body.add(label(info,12,MUTED));
        }
        }
        if(!preview)actions.add(button("Web’de aç", false, this::web));
        add(body,BorderLayout.CENTER);
        if(!preview)add(actions,BorderLayout.SOUTH);
        revalidate();
        repaint();
    }
    private static JPanel meter(Window w) {
        boolean expired = w.resetSeconds() > 0 && w.resetSeconds() <= Instant.now().getEpochSecond();
        String period = w.minutes() == 10080 ? "Haftalık" : w.minutes() == 0 ? "Limit"
                : w.minutes() % 60 == 0 ? w.minutes()/60 + " saat" : w.minutes() + " dk";
        String reset = w.resetSeconds() == 0 ? "" : DATE.format(Instant.ofEpochSecond(w.resetSeconds()));
        JPanel line = new JPanel(new BorderLayout());
        line.setOpaque(false);
        line.add(label(period + "   " + (expired ? "Yenileniyor" : "%" + (int)w.remaining()),14,WHITE));
        line.add(label(reset,12,MUTED),BorderLayout.EAST);
        JComponent bar = new JComponent() {
            @Override protected void paintComponent(Graphics g) {
                g.setColor(new Color(144,170,202,65));
                g.fillRoundRect(0,0,getWidth(),5,5,5);
                g.setColor(w.remaining() > 20 ? GREEN : BLUE);
                if (!expired) g.fillRoundRect(0,0,(int)Math.round(getWidth()*w.remaining()/100),5,5,5);
            }
        };
        bar.setPreferredSize(new Dimension(1,7));
        line.add(bar,BorderLayout.SOUTH);
        return line;
    }
    private void choose() {
        var pick = new JFileChooser();
        pick.setDialogTitle("OpenAI imzalı codex.exe seç");
        pick.setFileFilter(new FileNameExtensionFilter("Codex (.exe)", "exe"));
        if (pick.showOpenDialog(this) == JFileChooser.APPROVE_OPTION && !closed)
            SESSION.begin(pick.getSelectedFile().toPath(), Action.CONNECT);
    }
    private void web() {
        URI destination = provider.url;
        worker(() -> {
            boolean failed;
            try { Desktop.getDesktop().browse(destination); failed = false; }
            catch (Exception ignored) { failed = true; }
            boolean error = failed;
            SwingUtilities.invokeLater(() -> {
                if (provider.url.equals(destination) && !closed) { browserError = error; drawCard(); }
            });
        });
    }
    private static void worker(Runnable task) {
        Thread t = new Thread(task,"Orbit usage");
        t.setDaemon(true);
        t.start();
    }

    static long delay(boolean connected, boolean busy, int visible, long now, long last) {
        if (!connected || busy || visible == 0) return -1;
        return now < last || now - last >= 60000 ? 0 : 60000 - (now - last);
    }
    private static final class Session {
        private final Set<UsageCard> shown = new HashSet<>();
        private final Timer next = new Timer(60000, e -> schedule());
        private final Timer timeout = new Timer(20000, e -> stop("Bağlantı zaman aşımına uğradı."));
        private UsageClient job;
        private Path exe;
        private long last;
        private String message;
        private List<Window> windows = List.of();
        Session() { next.setRepeats(false); timeout.setRepeats(false); }
        void visible(UsageCard card, boolean show) {
            if (show ? shown.add(card) : shown.remove(card)) schedule();
        }
        private void schedule() {
            next.stop();
            long wait = delay(exe != null, job != null, shown.size(), System.currentTimeMillis(), last);
            if (wait == 0) begin(exe, Action.REFRESH);
            else if (wait > 0) { next.setInitialDelay((int)wait); next.restart(); }
        }
        void begin(Path path, Action action) {
            if (path == null || job != null || shown.isEmpty()) return;
            next.stop();
            UsageClient client = new UsageClient();
            job = client;
            message = null;
            last = System.currentTimeMillis();
            timeout.setInitialDelay(action == Action.CONNECT ? 180000 : 20000);
            timeout.restart();
            shown.forEach(UsageCard::drawCard);
            worker(() -> {
                try {
                    var result = client.run(path,action);
                    SwingUtilities.invokeLater(() -> finish(client,path,action,result,null));
                } catch (Exception e) {
                    ErrorCode problem = e instanceof Failure f ? f.kind : ErrorCode.SERVICE;
                    SwingUtilities.invokeLater(() -> finish(client,path,action,List.of(),problem));
                }
            });
        }
        private void finish(UsageClient client, Path path, Action action, List<Window> result, ErrorCode problem) {
            if (client != job) return;
            timeout.stop();
            job = null;
            windows = result;
            if (problem == null) {
                exe = action == Action.LOGOUT ? null : path;
                if (action == Action.CONNECT) last = System.currentTimeMillis();
            } else {
                if (problem == ErrorCode.SIGNED_OUT || problem == ErrorCode.UNSAFE) exe = null;
                if (problem == ErrorCode.UNAVAILABLE) exe = path;
                message = switch (problem) {
                    case SIGNED_OUT -> "Oturum kapalı veya giriş tamamlanamadı.";
                    case UNAVAILABLE -> "Bu hesap için limit bildirilmedi.";
                    case UNSAFE -> "İmza veya özel oturum alanı doğrulanamadı.";
                    case SERVICE -> "Bağlantı kurulamadı. Tekrar dene.";
                };
            }
            shown.forEach(UsageCard::drawCard);
            schedule();
        }
        void stop(String detail) {
            UsageClient client = job;
            if (client == null) return;
            timeout.stop();
            job = null;
            message = detail;
            windows = List.of();
            last = System.currentTimeMillis();
            worker(client::stop);
            shown.forEach(UsageCard::drawCard);
            schedule();
        }
    }
}
