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
import java.awt.event.HierarchyEvent;
import java.net.URI;
import java.nio.file.Path;
import java.time.Instant;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Properties;
import java.util.Set;
import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JComponent;
import javax.swing.JLabel;
import javax.swing.JPanel;
import javax.swing.JPopupMenu;
import javax.swing.SwingUtilities;
import javax.swing.Timer;
import static orbit.UsageProtocol.*;

/** One explicitly attached session per provider, shared by visible cards. Quotas stay in memory. */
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
    private static final Color CLAUDE = new Color(0xf6a47d), CLAUDE_LIQUID = new Color(0xff9a5f);
    private static final Color WHITE = CardStyle.FG, MUTED = CardStyle.SUB;
    private static final Color BLUE = CardStyle.BLUE, GREEN = CardStyle.MINT;
    // A failure, a retry or a disconnect of one provider never touches the other.
    static final Session CODEX_SESSION = new Session(false), CLAUDE_SESSION = new Session(true);
    private Session session() {
        return provider == Provider.CODEX ? CODEX_SESSION : provider == Provider.CLAUDE ? CLAUDE_SESSION : null;
    }
    private final List<Runnable> ticks = new ArrayList<>();
    private final Timer clock = new Timer(1000, e -> ticks.forEach(Runnable::run));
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
            card.expiry.stop();card.clock.stop();
            CODEX_SESSION.visible(card, false);
            CLAUDE_SESSION.visible(card, false);
        }
    }
    private UsageCard(Properties data, Runnable changed, boolean preview) {
        super(new BorderLayout(0, 8));
        this.data = data;
        addPropertyChangeListener(Ink.flag,e->drawCard());
        this.changed = changed;
        this.preview = preview;
        expiry.setRepeats(false);
        setPreferredSize(WidgetSize.WIDE.size());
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
        CODEX_SESSION.visible(this, showing && provider == Provider.CODEX);
        CLAUDE_SESSION.visible(this, showing && provider == Provider.CLAUDE);
        if (showing) drawCard();
        else { expiry.stop(); clock.stop(); }
    }
    private void select(Provider next) {
        if (preview || closed || next == provider) return;
        provider = next;
        browserError = false;
        previous = List.of();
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
        var l = new CardStyle.Words(text);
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
        if(w.name().equals(Window.SESSION))return Ui.t("Oturum");
        if(!w.name().isEmpty())return w.minutes()==10080?w.name()+Ui.t(" · haftalık"):w.name();
        return w.minutes()==10080?Ui.t("7 gün"):w.minutes()==0?Ui.t("Limit"):w.minutes()%60==0?w.minutes()/60+Ui.t(" saat"):w.minutes()+Ui.t(" dk");
    }
    static String reset(Window w,long now){
        if(w.resetSeconds()==0||expired(w,now))return "";
        var moment=Instant.ofEpochSecond(w.resetSeconds()).atZone(ZoneId.systemDefault());
        return Ui.monthDay(moment)+" "+Ui.clock(moment);
    }
    static String countdown(Window w,long now){
        return w.resetSeconds()==0||expired(w,now)?"":ToolTime.countdownText((w.resetSeconds()*1000-now+999)/1000);
    }
    /** Three rows fit. Keep the session and the week, then the model limit closest to running out. */
    static List<Window> featured(List<Window> windows){
        if(windows.size()<=3)return windows;
        var plain=windows.stream().filter(w->w.name().isEmpty()||w.name().equals(Window.SESSION)).limit(3).toList();
        var named=windows.stream().filter(w->!plain.contains(w)).sorted(java.util.Comparator.comparingDouble(Window::remaining))
            .limit(3-plain.size()).toList();
        return windows.stream().filter(w->plain.contains(w)||named.contains(w)).toList();
    }
    private void drawCard() {
        if (closed) return;
        long now = System.currentTimeMillis();
        expiry.stop();clock.stop();ticks.clear();
        Session session = session();
        if (!preview && isShowing() && !browserError && session != null && session.job == null) {
            int remaining = resetDelay(session.windows, now);
            if (remaining > 0) {
                expiry.setInitialDelay(remaining);
                expiry.restart();
            }
        }
        removeAll();
        JPanel body = row(0,1);
        // One command for the state that the card is in. The rest waits in a menu.
        JButton first=null;
        var rare=new ArrayList<JButton>();
        boolean account=session!=null,claude=provider==Provider.CLAUDE;
        boolean busy=account&&!preview&&session.job!=null;
        boolean connected=account&&!preview&&session.exe!=null;
        List<Window> windows=preview?List.of(new Window(68,300,0),new Window(42,10080,0)):
            !account||browserError||busy&&(!claude||session.windows.isEmpty())?List.of():priority(featured(session.current(now)),now);
        JButton web=button(account?Ui.t("Web’de aç"):Ui.t("Kullanımı aç"),!account,this::web),leave=null;
        if(!account)first=web;
        else{
            rare.add(web);
            if(busy)first=button("İptal",false,()->session.stop("İşlem iptal edildi."));
            else if(!connected)first=button("Bağlan",true,this::choose);
            else{
                JButton again=button("Yenile",true,()->session.refresh());
                if(windows.isEmpty())first=again;else rare.add(0,again);
                leave=button(claude?"Bağlantıyı kes":"Çıkış",false,()->{
                    CardSheet.ask(CardSheet.surface(this),"Bağlantı kesilsin mi?",Ui.t(claude?"Orbit Claude limitlerini okumayı bırakır.":"Orbit’in Codex oturumu kapanır."),
                        claude?"Bağlantıyı kes":"Çıkış",()->{if(!closed&&session.exe!=null)session.begin(session.exe,Action.LOGOUT);});
                });
            }
        }
        // A reading takes the place of the command, which goes on in the menu. So a new one can still be stopped.
        if(!windows.isEmpty()&&first!=null)rare.add(0,first);
        options=menu(rare);if(leave!=null){options.addSeparator();for(var last:menu(List.of(leave)).getComponents())options.add(last);}
        if(windows.isEmpty()){
            String heading=browserError?Ui.t("Tarayıcı açılamadı"):busy?(connected?Ui.t("Yenileniyor"):Ui.t(claude?"Claude’a bağlanıyor…":"Codex’e bağlanıyor…")):
                account&&connected?Ui.t("Kalan kullanım"):"";
            if(!heading.isEmpty())body.add(label(heading,17,WHITE));
            if(!account&&!browserError)body.add(label(Ui.t("Kullanım sayfası tarayıcıda açılır."),13,MUTED));
            if(account&&!browserError){
                if(session.message!=null)body.add(label(Ui.t(session.message),13,claude?CLAUDE:BLUE));
                else if(!connected&&claude)body.add(label(busy?Ui.t("Claude Code denetleniyor."):Ui.t("Claude Code’da giriş yaptıysan bağlan."),13,MUTED));
                else if(!connected)body.add(label(busy?Ui.t("Girişi tarayıcıda tamamla."):Ui.t("OpenAI imzalı Codex uygulamasını seç."),13,MUTED));
            }
        }else if(Ink.active(this)){
            body=row(1,0);
            int i=0;
            for(Window w:windows){
                String[] left={countdown(w,now)};
                var ring=Ink.quota(this,period(w),w.remaining(),reset(w,now),expired(w,now),
                    claude?CLAUDE_LIQUID:new Color(i++==0?0x68efd1:0x72bcff),fill(w,now),()->left[0]);
                if(!preview)ticks.add(()->{left[0]=countdown(w,System.currentTimeMillis());ring.repaint();});
                body.add(ring);
            }
        }else{
            // The one that matters most is large. The others stand beside it.
            body=new JPanel(new BorderLayout(20,0));body.setOpaque(false);
            var others=row(0,1);
            for(Window w:windows){
                boolean lead=w==windows.get(0);
                var line=new Meter(w,now,fill(w,now),claude?CLAUDE:null,lead);
                String exact=reset(w,now);
                if(!preview&&!exact.isEmpty()){
                    line.left.setToolTipText(exact);
                    Runnable tick=()->line.left.setText(countdown(w,System.currentTimeMillis()));
                    tick.run();ticks.add(tick);
                }
                if(lead)body.add(line,windows.size()>1?BorderLayout.WEST:BorderLayout.CENTER);else others.add(line);
            }
            if(windows.size()>1)body.add(others);
        }
        if(claude&&!preview&&!windows.isEmpty())ticks.add(()->{
            if(session.current(System.currentTimeMillis()).isEmpty())SwingUtilities.invokeLater(this::drawCard);
        });
        if(!preview&&isShowing()&&!ticks.isEmpty())clock.start();
        if(!busy||!connected)previous=List.copyOf(windows);
        add(body,BorderLayout.CENTER);
        if(preview)add(label(Ui.t("Kalan kullanım"),16,WHITE),BorderLayout.NORTH);
        else{
            // The name of the provider is the way to another one, like the city on the weather card.
            var title=Tools.heading(()->{if(!closed)providers().show(this,18,44);});title.setText(provider.title);
            title.getAccessibleContext().setAccessibleName(provider.title+", "+Ui.t("Sağlayıcı seç"));title.setToolTipText(Ui.t("Sağlayıcı seç"));
            var head=new JPanel(new BorderLayout(5,0));head.setOpaque(false);head.add(title,BorderLayout.WEST);
            if(options.getComponentCount()>0)head.add(Tools.more("Kart işlemleri",()->options),BorderLayout.EAST);
            add(head,BorderLayout.NORTH);if(windows.isEmpty())add(first,BorderLayout.SOUTH);
        }
        revalidate();
        repaint();
    }
    private JPopupMenu options=new JPopupMenu();
    /** What is needed rarely in the state that the card is in. */
    JPopupMenu options(){return options;}
    JPopupMenu providers(){
        var menu=new JPopupMenu();
        for(var p:Provider.values()){
            var item=new javax.swing.JRadioButtonMenuItem(p.title,p==provider);
            item.addActionListener(e->select(p));menu.add(item);
        }
        return menu;
    }
    static JPopupMenu menu(List<JButton> actions){
        var menu=new JPopupMenu();
        for(var action:actions)menu.add(action.getText()).addActionListener(e->action.doClick(0));
        return menu;
    }
    /** One limit: its name, what is left of it, and when it starts again. */
    static final class Meter extends JPanel {
        final JLabel value,left;
        Meter(Window w,long now){this(w,now,w::remaining,null,false);}
        Meter(Window w,long now,java.util.function.DoubleSupplier fill,Color tint,boolean large){
            super(new BorderLayout());setOpaque(false);
            boolean expired=expired(w,now);
            value=label(expired?Ui.t("Yenileniyor"):percent(w.remaining()),expired?14:large?36:14,WHITE);
            left=label(reset(w,now),12,MUTED);
            JComponent bar=new JComponent(){
                @Override protected void paintComponent(Graphics g){
                    Cards.quality((Graphics2D)g);int y=(getHeight()-6)/2;g.setColor(CardStyle.TRACK);
                    g.fillRoundRect(0,y,getWidth(),6,6,6);
                    g.setColor(w.remaining()>20?GREEN:w.remaining()==0?CardStyle.ROSE:CardStyle.GOLD);
                    if(tint!=null&&w.remaining()>15)g.setColor(tint);
                    if(!expired)((Graphics2D)g).fill(new java.awt.geom.RoundRectangle2D.Double(0,y,getWidth()*fill.getAsDouble()/100,6,6,6));
                }
            };
            bar.setPreferredSize(new Dimension(1,10));
            var foot=new JPanel(new BorderLayout());foot.setOpaque(false);
            var name=label(period(w),large?14:13,WHITE);name.setFont(CardStyle.font(Font.BOLD,large?14:13));
            if(large){
                foot.add(bar,BorderLayout.NORTH);foot.add(left);add(name,BorderLayout.NORTH);add(value);setPreferredSize(new Dimension(118,0));
            }else{
                name.setText(CardStyle.fit(name.getFontMetrics(name.getFont()),name.getText(),140-value.getPreferredSize().width));
                var line=new JPanel(new BorderLayout());line.setOpaque(false);line.add(name);line.add(value,BorderLayout.EAST);foot.add(line,BorderLayout.NORTH);
                var rest=new JPanel(new BorderLayout());rest.setOpaque(false);rest.add(bar,BorderLayout.NORTH);rest.add(left);foot.add(rest);
            }
            // All of them stand on the same ground, so the bars beside each other are one line.
            add(foot,BorderLayout.SOUTH);
            getAccessibleContext().setAccessibleName(period(w)+" "+value.getText()+" "+reset(w,now));
        }
    }
    private void choose() {
        boolean claude = provider == Provider.CLAUDE;
        Session session = session();
        Path known = claude ? ClaudeUsage.known() : null;
        if (known != null) { session.begin(known, Action.CONNECT); return; }
        var picked = Tools.files(this, claude ? "Anthropic imzalı claude.exe seç" : "OpenAI imzalı codex.exe seç", false, "exe");
        if (picked.length > 0 && !closed) session.begin(picked[0].toPath(), Action.CONNECT);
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
        return delay(connected, busy, visible, now, last, 60000);
    }
    static long delay(boolean connected, boolean busy, int visible, long now, long last, long interval) {
        if (!connected || busy || visible == 0) return -1;
        return now < last || now - last >= interval ? 0 : interval - (now - last);
    }
    /** Claude Code repeats its own copy for a minute and does not name a rate limit. Read slowly, retry more slowly. */
    static long claudeInterval(int failures) {
        return failures == 0 ? 120000 : Math.min(1800000, 75000L << Math.min(failures - 1, 5));
    }
    /** Replaced only by a test. */
    static java.util.function.Function<Boolean,UsageClient> clients = claude -> claude ? new ClaudeUsage() : new UsageClient();
    static final class Session {
        private final boolean claude;
        private int failures;
        private long measured;
        private boolean restored;
        final Set<UsageCard> shown = new HashSet<>();
        /** A reading without a client, for a test of the picture. */
        void sample(List<Window> reading) { sample(reading, null); }
        void sample(List<Window> reading, UsageClient running) {
            windows = reading; job = running; exe = reading.isEmpty() ? null : Path.of("sample"); measured = System.currentTimeMillis();
        }
        private final Timer next = new Timer(60000, e -> schedule());
        private final Timer timeout = new Timer(20000, e -> stop("Bağlantı zaman aşımına uğradı."));
        private UsageClient job;
        private Path exe;
        private long last;
        private String message;
        private List<Window> windows = List.of();
        Session(boolean claude) { this.claude = claude; next.setRepeats(false); timeout.setRepeats(false); }
        void visible(UsageCard card, boolean show) {
            if (show && claude && !restored) { restored = true; exe = ClaudeTool.load(); }
            if (show ? shown.add(card) : shown.remove(card)) schedule();
        }
        /** Keep a Claude reading through short failures, but never past fifteen minutes. */
        List<Window> current(long now) {
            return claude && (now < measured || now - measured >= 900000) ? List.of() : windows;
        }
        /** A click never asks sooner than Claude Code can have a new answer. */
        void refresh() {
            long now = System.currentTimeMillis(), floor = failures == 0 ? 75000 : claudeInterval(failures);
            if (claude && now >= last && now - last < floor) return;
            begin(exe, Action.REFRESH);
        }
        private void schedule() {
            next.stop();
            long wait = delay(exe != null, job != null, shown.size(), System.currentTimeMillis(), last,
                    claude ? claudeInterval(failures) : 60000);
            if (wait == 0) begin(exe, Action.REFRESH);
            else if (wait > 0) { next.setInitialDelay((int)wait); next.restart(); }
        }
        void begin(Path path, Action action) {
            if (path == null || shown.isEmpty()) return;
            // A person who disconnects never waits for a reading that began a moment before.
            if (job != null) {
                if (action != Action.LOGOUT) return;
                worker(job::stop);
                job = null;
            }
            next.stop();
            UsageClient client = clients.apply(claude);
            job = client;
            if(action!=Action.REFRESH)windows=List.of();
            message = null;
            last = System.currentTimeMillis();
            timeout.setInitialDelay(claude ? 60000 : action == Action.CONNECT ? 180000 : 20000);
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
            boolean retained = claude && action == Action.REFRESH && problem == ErrorCode.SERVICE;
            if (!retained) windows = result;
            failures = problem == ErrorCode.SERVICE ? failures + 1 : 0;
            if (problem == null) {
                measured = System.currentTimeMillis();
                exe = action == Action.LOGOUT ? null : path;
                if (claude && action != Action.REFRESH) ClaudeTool.save(exe);
                if (action == Action.CONNECT) last = System.currentTimeMillis();
            } else {
                if (problem == ErrorCode.SIGNED_OUT || problem == ErrorCode.UNSAFE) exe = null;
                if (problem == ErrorCode.UNAVAILABLE) exe = path;
                if (claude && (problem == ErrorCode.OUTDATED || problem == ErrorCode.UNSUPPORTED)) exe = null;
                message = claude ? switch (problem) {
                    case SIGNED_OUT -> "Claude Code’da giriş yap, sonra bağlan.";
                    case UNAVAILABLE -> "Bu hesap için limit bildirilmedi.";
                    case UNSAFE -> "Claude Code imzası doğrulanamadı.";
                    case OUTDATED -> "Claude Code’u güncelle, sonra bağlan.";
                    case UNSUPPORTED -> "Bu oturumda Claude aboneliği yok.";
                    case SERVICE -> "Limitler alınamadı. Yeniden denenecek.";
                } : switch (problem) {
                    case SIGNED_OUT -> "Oturum kapalı veya giriş tamamlanamadı.";
                    case UNAVAILABLE -> "Bu hesap için limit bildirilmedi.";
                    case UNSAFE -> "İmza veya özel oturum alanı doğrulanamadı.";
                    default -> "Bağlantı kurulamadı. Tekrar dene.";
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
            if (claude) failures++;
            else windows = List.of();
            last = System.currentTimeMillis();
            worker(client::stop);
            shown.forEach(UsageCard::drawCard);
            schedule();
        }
    }
}
