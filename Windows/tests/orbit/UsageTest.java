package orbit;

import java.awt.Dimension;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.net.URI;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Properties;
import javax.swing.SwingUtilities;
import static orbit.UsageProtocol.*;

/** Fully synthetic. Never execute a helper, inspect accounts or open a browser. */
public final class UsageTest {
    private static final String READY = "{\"id\":0,\"result\":{}}";
    private static final String OUT = "{\"id\":1,\"result\":{\"account\":null}}";
    private static final String IN = "{\"id\":1,\"result\":{\"account\":{\"type\":\"chatgpt\"}}}";
    private static final String LOGIN = """
        {"id":2,"result":{"loginId":"synthetic","authUrl":"https://auth.openai.com/authorize"}}""";
    private static final String RESULT = """
        {"rateLimitsByLimitId":{"other":{"primary":{"usedPercent":99}},"codex":{
        "primary":{"usedPercent":23.5,"windowDurationMins":300,"resetsAt":2000000000},
        "secondary":{"usedPercent":103,"windowDurationMins":10080}}}}""";
    private static final class Fake implements Channel {
        final ArrayDeque<String> replies;
        final List<String> sent = new ArrayList<>();
        URI opened;
        Fake(String... data) { replies = new ArrayDeque<>(List.of(data)); }
        public void send(String json) { sent.add(json); }
        public String read() { return replies.poll(); }
        public void browse(URI url) { opened = url; }
    }
    private static void equal(Object expected, Object actual) {
        if (!Objects.equals(expected, actual)) throw new AssertionError("Unexpected test result");
    }
    private interface Attempt { void run() throws IOException; }
    private static void reject(Attempt task) throws IOException {
        try { task.run(); throw new AssertionError("Unsafe or invalid response accepted"); }
        catch (Failure expected) { equal(null, expected.getMessage()); }
    }

    private static List<String> words(javax.swing.JPopupMenu menu){
        var all=new java.util.ArrayList<String>();
        for(var part:menu.getComponents())all.add(part instanceof javax.swing.JMenuItem item?item.getText():"-");
        return all;
    }
    private static void choose(UsageCard card,String provider){
        for(var part:card.providers().getComponents())if(((javax.swing.JMenuItem)part).getText().equals(provider))((javax.swing.JMenuItem)part).doClick(0);
    }
    public static void main(String[] args) throws Exception {
        var fake = new Fake(READY, OUT, LOGIN,
                "{\"method\":\"account/login/completed\",\"params\":{\"loginId\":\"other\",\"success\":false}}",
                "{\"method\":\"account/login/completed\",\"params\":{\"loginId\":\"synthetic\",\"success\":true}}",
                "{\"id\":3,\"result\":" + RESULT + "}");
        var windows = exchange(fake, Action.CONNECT);
        equal(List.of(new Window(76.5,300,2000000000L), new Window(0,10080,0)), windows);
        equal("auth.openai.com", fake.opened.getHost());
        equal(5, fake.sent.size());
        equal(true, fake.sent.get(2).contains("\"refreshToken\":false"));
        equal(true, fake.sent.get(4).contains("account/rateLimits/read"));
        var refresh = new Fake(READY, IN, "{\"id\":2,\"result\":" + RESULT + "}");
        equal(windows, exchange(refresh, Action.REFRESH));
        equal(null, refresh.opened);
        var out = new Fake(READY, OUT);
        reject(() -> exchange(out, Action.REFRESH));
        equal(null, out.opened);
        equal(3, out.sent.size());
        var logout = new Fake(READY, "{\"id\":1,\"result\":{}}");
        equal(List.of(), exchange(logout, Action.LOGOUT));
        equal(true, logout.sent.get(2).contains("account/logout"));
        reject(() -> exchange(new Fake(READY, OUT, LOGIN,
                "{\"method\":\"account/login/completed\",\"params\":{\"loginId\":\"synthetic\",\"success\":false}}"), Action.CONNECT));
        for (String url : List.of("http://chatgpt.com", "https://host@chatgpt.com", "https://chatgpt.com.evil.invalid",
                "https://chatgpt.com:1234", "file:///tmp", "https://127.0.0.1", "https://chatgpt.com@evil.invalid")) {
            reject(() -> loginURL(url));
        }
        for (Object invalid : List.of(false, "3", -1, Double.NaN, Double.POSITIVE_INFINITY)) {
            reject(() -> limits(Map.of("rateLimits", Map.of("primary", Map.of("usedPercent", invalid)))));
        }
        reject(() -> limits(Map.of("rateLimits", Map.of("limitId","other","primary",Map.of("usedPercent", 65)))));
        reject(() -> exchange(new Fake("{\"id\":0,\"id\":0,\"result\":{}}"), Action.REFRESH));
        reject(() -> exchange(new Fake("{\"id\":0,\"error\":{\"message\":\"redacted\"}}"), Action.CONNECT));
        reject(() -> exchange(new Fake(READY + "trailing"), Action.REFRESH));
        reject(() -> UsageClient.line(new ByteArrayInputStream("123456\n".getBytes()), 3));
        reject(() -> UsageClient.line(new ByteArrayInputStream("partial".getBytes()), 40));
        equal("OK", UsageClient.line(new ByteArrayInputStream("OK\r\n".getBytes()), 3).strip());
        equal(-1L, UsageCard.delay(false,false,1,99999,1));
        equal(-1L, UsageCard.delay(true,true,2,99999,1));
        equal(-1L, UsageCard.delay(true,false,0,99999,1));
        equal(1L, UsageCard.delay(true,false,3,60000,1));
        equal(0L, UsageCard.delay(true,false,1,60001,1));
        equal(0L, UsageCard.delay(true,false,1,0,1));
        // R8-06. Empty windows come first. A passed reset can never supply a numeric claim.
        var full=new Window(100,300,110);
        var zero=new Window(0,10080,120);
        var anotherZero=new Window(0,300,130);
        equal(List.of(zero,full),UsageCard.priority(List.of(full,zero),100000));
        equal(List.of(anotherZero,zero),UsageCard.priority(List.of(anotherZero,zero),100000));
        equal("7 gün",UsageCard.period(zero));
        equal("%100",UsageCard.percent(100));equal("%0",UsageCard.percent(0));equal("<%1",UsageCard.percent(.2));
        equal("",UsageCard.reset(full,110000));
        equal(true,!UsageCard.reset(zero,110000).isBlank());
        equal("",UsageCard.reset(new Window(0,300,0),110000));
        // W06. Reset an existing gauge without waiting for the next network refresh.
        var due = new Window(75.7,300,101);
        var schedule = List.of(due, new Window(5,10080,115), new Window(15,0,0));
        equal(1, UsageCard.resetDelay(schedule,100999));
        equal(false, UsageCard.expired(due,100999));
        equal(true, UsageCard.expired(due,101000));
        equal(14000, UsageCard.resetDelay(schedule,101000));
        equal(-1, UsageCard.resetDelay(schedule,115000));
        SwingUtilities.invokeAndWait(() -> {
            var before=new UsageCard.Meter(due,100999).value;
            var after=new UsageCard.Meter(due,101000).value;
            equal(true,before.getText().contains("%76"));equal(false,after.getText().contains("%"));
            var gauge=Ink.quota(new javax.swing.JPanel(),"5 saat",due.remaining(),"",UsageCard.expired(due,101000),java.awt.Color.GREEN);
            equal(false,gauge.getAccessibleContext().getAccessibleName().contains("%"));
            // W10. Another provider changes only the setting and removes the old Codex actions.
            var state=new Properties();
            var live=(UsageCard)UsageCard.create(state,()->{},false);
            equal(List.of("Codex","Claude","Cursor","Copilot"),words(live.providers()));
            choose(live,"Claude");
            equal("CLAUDE",state.getProperty("limitsProvider"));
            equal(true,ToolsTest.find(live,javax.swing.JButton.class,"Claude, Sağlayıcı seç")!=null);
            equal(true,((javax.swing.JRadioButtonMenuItem)live.providers().getComponent(1)).isSelected());
            equal(true,ToolsTest.find(live,javax.swing.JButton.class,"Bağlan")!=null);
            equal(List.of("Tarayıcıda aç"),words(live.options()));
            equal(true,ToolsTest.find(live,javax.swing.JButton.class,"Tarayıcıda aç")==null);
            choose(live,"Cursor");
            equal(true,ToolsTest.find(live,javax.swing.JButton.class,"Bağlan")==null);
            equal(true,ToolsTest.find(live,javax.swing.JButton.class,"Kullanımı aç")!=null);
            equal(List.of(),words(live.options()));
            equal(true,ToolsTest.find(live,javax.swing.JButton.class,"Kart işlemleri")==null);
            UsageCard.dispose(live);
            // A reading has one large number. The others and every time fit beside it, in both languages and looks.
            long soon=System.currentTimeMillis()/1000+7400,later=soon+590000;
            UsageCard.CLAUDE_SESSION.sample(List.of(new Window(100,0,soon,Window.SESSION),new Window(12,10080,later),new Window(99.2,10080,later,"Fable")));
            UsageCard.CODEX_SESSION.sample(List.of(new Window(68,300,soon),new Window(42,10080,later)));
            for(var mode:List.of(Ui.Mode.TR,Ui.Mode.EN))for(String key:List.of("limits","ink.limits"))for(String provider:List.of("CODEX","CLAUDE")){
                Ui.activate(mode);var data=new Properties();data.setProperty("limitsProvider",provider);
                var card=Cards.create(key,data,()->{},false);
                var look=CardWordsTest.look(key,"used",new Cards.Surface(card,0));
                if(!look.faults().isEmpty())throw new AssertionError(key+" "+provider+" "+mode+" "+look.faults());
                int large=look.words().stream().mapToInt(w->w.font().getSize()).max().orElse(0);
                if(key.equals("limits"))equal(List.of(Ui.percent(provider.equals("CODEX")?68:100)),look.words().stream().filter(w->w.font().getSize()==large).map(w->w.text()).toList());
                equal(mode==Ui.Mode.EN?List.of("Refresh","Open in browser","-",provider.equals("CODEX")?"Sign out":"Disconnect"):List.of("Yenile","Tarayıcıda aç","-",provider.equals("CODEX")?"Çıkış":"Bağlantıyı kes"),words(((UsageCard)card).options()));
                Cards.dispose(key,card);
            }
            // The last reading stays while the next one runs, and that one can still be stopped.
            Ui.activate(Ui.Mode.TR);UsageCard.CLAUDE_SESSION.sample(List.of(new Window(69,0,soon,Window.SESSION)),new UsageClient());
            var turn=new Properties();turn.setProperty("limitsProvider","CLAUDE");var running=(UsageCard)UsageCard.create(turn,()->{},false);
            equal(List.of("Vazgeç","Tarayıcıda aç"),words(running.options()));UsageCard.dispose(running);
            UsageCard.CLAUDE_SESSION.sample(List.of());UsageCard.CODEX_SESSION.sample(List.of());
            int[] clicked=new int[2];
            var first=new javax.swing.JButton("Yenile");first.addActionListener(e->clicked[0]++);
            var second=new javax.swing.JButton("Tarayıcıda aç");second.addActionListener(e->clicked[1]++);
            var commands=UsageCard.menu(List.of(first,second));
            equal(2,commands.getComponentCount());
            equal("Tarayıcıda aç",((javax.swing.JMenuItem)commands.getComponent(1)).getText());
            ((javax.swing.JMenuItem)commands.getComponent(1)).doClick(0);
            equal(0,clicked[0]);equal(1,clicked[1]);
            var settings = new Properties();
            for (boolean preview : List.of(true,false)) {
                var card = UsageCard.create(settings, () -> { throw new AssertionError("Unexpected save"); }, preview);
                equal(WidgetSize.WIDE.size(),card.getPreferredSize());
                equal(false, card.isOpaque());
                card.setSize(card.getPreferredSize());
                card.doLayout();
                UsageCard.dispose(card);
            }
            equal(true, settings.isEmpty());
        });
        // A disconnect goes before a reading that has just begun.
        var asked = java.util.Collections.synchronizedList(new java.util.ArrayList<Action>());
        var hold = new java.util.concurrent.CountDownLatch(1);
        var real = UsageCard.clients;
        UsageCard.clients = claude -> new UsageClient() {
            @Override List<Window> run(java.nio.file.Path selected, Action action) {
                asked.add(action);
                if (action == Action.REFRESH) try { hold.await(); } catch (InterruptedException stopped) { /* over */ }
                return List.of();
            }
        };
        SwingUtilities.invokeAndWait(() -> {
            var session = new UsageCard.Session(false);
            var card = (UsageCard)UsageCard.create(new Properties(), () -> {}, false);
            session.shown.add(card);
            var path = java.nio.file.Path.of("codex.exe");
            session.begin(path, Action.REFRESH);
            session.begin(path, Action.REFRESH);
            session.begin(path, Action.LOGOUT);
            session.shown.clear();
            UsageCard.dispose(card);
        });
        for (int i = 0; i < 200 && asked.size() < 2; i++) Thread.sleep(10);
        hold.countDown();
        UsageCard.clients = real;
        equal(true, asked.size() == 2 && asked.containsAll(List.of(Action.REFRESH, Action.LOGOUT)));
        System.out.println("Synthetic usage protocol, login allowlist, quota windows, visibility gate and card lifecycle passed.");
    }
}
