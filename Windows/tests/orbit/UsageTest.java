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
        SwingUtilities.invokeAndWait(() -> {
            var settings = new Properties();
            for (boolean preview : List.of(true,false)) {
                var card = UsageCard.create(settings, () -> { throw new AssertionError("Unexpected save"); }, preview);
                equal(new Dimension(352,220),card.getPreferredSize());
                equal(false, card.isOpaque());
                card.setSize(card.getPreferredSize());
                card.doLayout();
                UsageCard.dispose(card);
            }
            equal(true, settings.isEmpty());
        });
        System.out.println("Synthetic usage protocol, login allowlist, quota windows, visibility gate and card lifecycle passed.");
    }
}
