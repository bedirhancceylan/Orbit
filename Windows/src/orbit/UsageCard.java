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
    private static final Color WHITE = CardStyle.FG, MUTED = CardStyle.SUB;
    private static final Color BLUE = CardStyle.BLUE, GREEN = CardStyle.MINT;
    private static final DateTimeFormatter DATE = DateTimeFormatter.ofPattern("d MMM HH:mm", Locale.forLanguageTag("tr"))
            .withZone(ZoneId.systemDefault());
    private static final Session SESSION = new Session();
    private final Properties data;
    private final transient Runnable changed;
    private final boolean preview;
    private boolean closed;
    private Provider provider = Provider.CODEX;
    private boolean browserError;
    private final ResultMotion transition=ResultMotion.of(this);
    private List<Window> previous=List.of();
    private java.util.function.DoubleSupplier fill(Window window,long now){
        for(var prior:previous){
            if(prior.minutes()==window.minutes()&&prior.resetSeconds()==window.resetSeconds()
                    &&!expired(window,now)&&prior.remaining()!=window.remaining()){
                transition.start();
                return ()->ResultMotion.between(prior.remaining(),window.remaining(),transition.fraction());
            }
        }
        return window::remaining;
    }
    // A reset may fall between two account reads. Redraw locally without starting another request.
    private final Timer expiry = new Timer(0, e -> {
        if (!closed && isShowing()) drawCard();
    });

    public static JComponent create(Properties data, Runnable changed, boolean preview) {
        return new UsageCard(data, changed, preview);
    }
    public static void dispose(JComponent view) {
        if (view instanceof UsageCard card) {
            card.closed = true;card.previous=List.of();card.transition.stop();
            card.expiry.stop();
            SESSION.visible(card, false);
        }
    }
    private UsageCard(Properties data, Runnable changed, boolean preview) {
        super(new BorderLayout(0, 8));
        this.data = data;
        addPropertyChangeListener(Ink.flag,e->drawCard());
        this.changed = changed;
        this.preview = preview;
        expiry.setRepeats(false);
        setPreferredSize(new Dimension(352,220));
        setOpaque(false);
        setBorder(BorderFactory.createEmptyBorder(14,18,14,18));
        if (!preview) {
            try { provider = Provider.valueOf(data.getProperty("limitsProvider", "CODEX")); }
            catch (IllegalArgumentException ignored) { }
            addHierarchyListener(e -> {
                if ((e.getChangeFlags() & HierarchyEvent.SHOWING_CHANGED) != 0) sync();
            });
        }
        Ui.on(this,()->{if(!closed)drawCard();});drawCard();
    }

    private void sync() {
        boolean showing = !closed && !preview && isShowing();
        SESSION.visible(this, showing && provider == Provider.CODEX);
        if (showing) drawCard();
        else expiry.stop();
    }
    private void select(Provider next) {
        if (preview || closed || next == provider) return;
        provider = next;
        browserError = false;
        data.setProperty("limitsProvider", next.name());
        changed.run();
        sync();
        if (!isShowing()) drawCard();
    }
    private static JPanel row(int rows, int columns) {
        var p = new JPanel(new GridLayout(rows, columns, 5, 4));
        p.setOpaque(false);
        return p;
    }
    private static JLabel label(String text, int size, Color color) {
        var l = new JLabel(text);
        l.setFont(CardStyle.font(size >= 14 ? Font.BOLD : Font.PLAIN, size));
        l.setForeground(color);
        return l;
    }
    private JButton button(String title, boolean primary, Runnable runnable) {
        var b = new CardStyle.Button(title);
        b.setBackground(primary?new Color(0x5752bd):CardStyle.FIELD);
        b.setForeground(WHITE);
        b.setBorder(BorderFactory.createEmptyBorder(6,3,6,3));
        b.setFont(CardStyle.font(Font.BOLD,12));
        if (!preview) {
            b.setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
            b.addActionListener(e -> { if (!closed) runnable.run(); });
        }
        return b;
    }
    static int resetDelay(List<Window> windows, long now) {
        long remaining = Long.MAX_VALUE;
        for (Window w : windows) {
            long reset = w.resetSeconds() * 1000;
            if (reset > now) remaining = Math.min(remaining, reset - now);
        }
        return remaining > Integer.MAX_VALUE ? -1 : (int)remaining;
    }
    static boolean expired(Window w, long now) {
        return w.resetSeconds() > 0 && w.resetSeconds() <= now / 1000;
    }
    static List<Window> priority(List<Window> source,long now){
        return source.stream().sorted(java.util.Comparator.comparingInt(w->!expired(w,now)&&w.remaining()==0?0:1)).toList();
    }
    static String percent(double amount){
        return amount>0&&amount<.5?"<"+Ui.percent(1):amount<100&&amount>=99.5?">"+Ui.percent(99):Ui.percent(Math.round(amount));
    }
    static String period(Window w){
        return w.minutes()==10080?Ui.t("7 gün"):w.minutes()==0?Ui.t("Limit"):w.minutes()%60==0?w.minutes()/60+Ui.t(" saat"):w.minutes()+Ui.t(" dk");
    }
    static String reset(Window w,long now){
        if(w.resetSeconds()==0||expired(w,now))return "";
        var moment=Instant.ofEpochSecond(w.resetSeconds()).atZone(ZoneId.systemDefault());
        return Ui.monthDay(moment)+" "+Ui.clock(moment);
    }
    private void drawCard() {
        if (closed) return;
        long now = System.currentTimeMillis();
        expiry.stop();
        if (!preview && isShowing() && !browserError && provider == Provider.CODEX && SESSION.job == null) {
            int remaining = resetDelay(SESSION.windows, now);
            if (remaining > 0) {
                expiry.setInitialDelay(remaining);
                expiry.restart();
            }
        }
        removeAll();
        JPanel tabs = row(1,4);
        for (var p : Provider.values()) tabs.add(button(p.title, provider == p, () -> select(p)));
        add(preview?label(Ui.t("Kalan kullanım"),16,WHITE):tabs, BorderLayout.NORTH);
        JPanel body = row(0,1);
        JPanel actions = row(1,0);
        boolean account=provider==Provider.CODEX;
        boolean busy=account&&!preview&&SESSION.job!=null;
        boolean connected=account&&!preview&&SESSION.exe!=null;
        List<Window> windows=preview?List.of(new Window(68,300,0),new Window(42,10080,0)):
            !account||browserError||busy?List.of():priority(SESSION.windows,now);
        if(account){
            if(busy)actions.add(button("İptal",false,()->SESSION.stop("İşlem iptal edildi.")));
            else if(connected){
                actions.add(button("Yenile",true,()->SESSION.begin(SESSION.exe,Action.REFRESH)));
                actions.add(button("Çıkış",false,()->{
                    if(JOptionPane.showConfirmDialog(this,Ui.t("Orbit’in Codex oturumu kapatılsın mı?"),
                            Ui.t("AI Limitleri"),JOptionPane.YES_NO_OPTION)==JOptionPane.YES_OPTION)
                        SESSION.begin(SESSION.exe,Action.LOGOUT);
                }));
            }else actions.add(button("Bağlan",true,this::choose));
        }
        actions.add(button(account?Ui.t("Web’de aç"):Ui.t("Kullanımı aç"),!account,this::web));
        if(windows.isEmpty()){
            String heading=browserError?Ui.t("Tarayıcı açılamadı"):busy?(connected?Ui.t("Yenileniyor"):Ui.t("Codex’e bağlanıyor…")):
                account&&connected?Ui.t("Kalan kullanım"):provider.title+Ui.t(" limitlerin");
            body.add(label(heading,17,WHITE));
            if(account&&!browserError){
                if(SESSION.message!=null)body.add(label(Ui.t(SESSION.message),13,BLUE));
                else if(!connected)body.add(label(busy?Ui.t("Girişi tarayıcıda tamamla."):Ui.t("OpenAI imzalı Codex uygulamasını seç."),13,MUTED));
            }
        }else if(Ink.active(this)){
            body=row(1,0);
            int i=0;
            for(Window w:windows)body.add(Ink.quota(this,period(w),w.remaining(),reset(w,now),expired(w,now),
                    new Color(i++==0?0x68efd1:0x72bcff),fill(w,now)));
        }else{
            for(Window w:windows)body.add(meter(w,now,fill(w,now)));
        }
        if(!busy||!connected)previous=List.copyOf(windows);
        add(body,BorderLayout.CENTER);
        if(!preview)add(actions,BorderLayout.SOUTH);
        revalidate();
        repaint();
    }
    static JPanel meter(Window w,long now){return meter(w,now,w::remaining);}
    private static JPanel meter(Window w,long now,java.util.function.DoubleSupplier fill){
        boolean expired = expired(w, now);
        String period = period(w);
        String reset = reset(w,now);
        JPanel line = new JPanel(new BorderLayout());
        line.setOpaque(false);
        line.add(label(period + "   " + (expired ? Ui.t("Yenileniyor") : percent(w.remaining())),14,WHITE));
        line.add(label(reset,12,MUTED),BorderLayout.EAST);
        JComponent bar = new JComponent() {
            @Override protected void paintComponent(Graphics g) {
                Cards.quality((Graphics2D)g);g.setColor(CardStyle.TRACK);
                g.fillRoundRect(0,0,getWidth(),5,5,5);
                g.setColor(w.remaining() > 20 ? GREEN : w.remaining()==0?CardStyle.ROSE:CardStyle.GOLD);
                if(!expired)((Graphics2D)g).fill(new java.awt.geom.RoundRectangle2D.Double(0,0,getWidth()*fill.getAsDouble()/100,5,5,5));
            }
        };
        bar.setPreferredSize(new Dimension(1,7));
        line.add(bar,BorderLayout.SOUTH);
        return line;
    }
    private void choose() {
        var pick = new JFileChooser();
        pick.setDialogTitle(Ui.t("OpenAI imzalı codex.exe seç"));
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
            if(action!=Action.REFRESH)windows=List.of();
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
