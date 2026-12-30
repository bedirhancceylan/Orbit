package orbit;

import java.awt.Component;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import javax.swing.JLabel;
import javax.swing.SwingUtilities;
import static orbit.UsageProtocol.*;

/** Synthetic reports only. Never starts Claude Code or reads an account. */
public final class ClaudeUsageTest {
    private static final long RESET = 1800259200L;
    private static void equal(Object expected, Object actual) {
        if (!Objects.equals(expected, actual)) throw new AssertionError(expected + " != " + actual);
    }
    private static String row(String kind, String group, String percent, String reset, String model) {
        return "{\"kind\":\"" + kind + "\",\"group\":\"" + group + "\",\"percent\":" + percent + ",\"resets_at\":" + reset
            + (model == null ? "" : ",\"scope\":{\"model\":{\"display_name\":\"" + model + "\"}}") + ",\"is_active\":false}";
    }
    private static String report(String limits) {
        return "{\"type\":\"system\",\"tools\":[]}\n{\"type\":\"assistant\",\"message\":{\"content\":[{\"text\":\"Current week: 77% used\"}]},"
            + "\"usage_report\":{\"session\":{},\"rate_limits\":" + limits + "}}\n{\"type\":\"result\"}\n";
    }
    private static final String GOOD = report("{\"limits\":["
        + row("weekly_scoped", "weekly", "12", "\"2027-01-18T08:00:00Z\"", "Fable") + ","
        + row("weekly_all", "weekly", "6", "\"2027-01-18T08:00:00.123456+00:00\"", null) + ","
        + row("session", "session", "31", "null", null) + "]}");
    private static final class Fake implements ClaudeUsage.Call {
        final Map<List<String>, String> replies = new HashMap<>();
        final List<List<String>> calls = new ArrayList<>();
        Fake(String usage, String status) {
            replies.put(List.of("--version"), "2.1.358 (Claude Code)\n");
            replies.put(ClaudeUsage.USAGE, usage);
            replies.put(ClaudeUsage.STATUS, status);
        }
        public String run(List<String> arguments) { calls.add(arguments); return replies.get(arguments); }
    }
    private static ErrorCode failure(ClaudeUsage.Call call) throws IOException {
        try { ClaudeUsage.read(call); } catch (Failure expected) { return expected.kind; }
        throw new AssertionError("Accepted");
    }
    private static void protocol() throws IOException {
        var fake = new Fake(GOOD, null);
        var windows = ClaudeUsage.read(fake);
        equal(List.of(new Window(69, 0, 0, Window.SESSION), new Window(94, 10080, RESET), new Window(88, 10080, RESET, "Fable")), windows);
        equal(List.of(List.of("--version"), ClaudeUsage.USAGE), fake.calls);
        // A missing or malformed value never becomes a percentage. The text still says 77%.
        for (String bad : List.of("\"6\"", "true", "-1", "null"))
            equal(List.of(), ClaudeUsage.parse(report("{\"limits\":[" + row("weekly_all", "weekly", bad, "null", null) + "]}")));
        equal(null, ClaudeUsage.parse(report("null")));
        equal(null, ClaudeUsage.parse(report("{\"limits\":null}")));
        equal(null, ClaudeUsage.parse("not json"));
        equal(List.of(), ClaudeUsage.parse(report("{\"limits\":[null,3,\"x\"]}")));
        String in = "{\n  \"loggedIn\": true,\n  \"authMethod\": \"claude.ai\"\n}", out = "{\"loggedIn\":false}";
        equal(ErrorCode.SERVICE, failure(new Fake(report("null"), in)));
        equal(ErrorCode.SIGNED_OUT, failure(new Fake("{}", out)));
        equal(ErrorCode.UNSUPPORTED, failure(new Fake("{}", in.replace("claude.ai", "api_key"))));
        equal(ErrorCode.UNAVAILABLE, failure(new Fake(report("{\"limits\":[]}"), in)));
        var old = new Fake(GOOD, in);
        old.replies.put(List.of("--version"), "2.1.272 (Claude Code)");
        equal(ErrorCode.OUTDATED, failure(old));
        equal(1, old.calls.size());
        equal(true, ClaudeUsage.supported("3.0.0"));
        for (String text : List.of("", "2.1", "latest", "1.9.999", "2.1.x")) equal(false, ClaudeUsage.supported(text));
        equal(0L, ClaudeUsage.seconds("soon"));
        equal("ok", ClaudeUsage.collect(new ByteArrayInputStream("ok".getBytes())));
        try {
            ClaudeUsage.collect(new InputStream() { public int read() { return 1; } });
            throw new AssertionError("Unbounded");
        } catch (Failure expected) { equal(ErrorCode.SERVICE, expected.kind); }
    }
    private static void tool() {
        equal(true, UsageClient.verification("'Anthropic, PBC'", false).contains("-notin @('Anthropic, PBC')"));
        equal(false, UsageClient.verification("'Anthropic, PBC'", false).contains("CODEX_HOME"));
        for (String bad : List.of("", "claude.exe", "\\\\server\\share\\claude.exe", "C:\\x\\other.exe", "C:\\a\nC:\\claude.exe"))
            equal(null, ClaudeTool.parse(bad));
        equal(true, ClaudeTool.parse("C:\\Users\\Example\\.local\\bin\\claude.exe\n") != null);
    }
    private static void cadence() {
        equal(120000L, ClaudeUsageTest.interval(0));
        equal(List.of(75000L, 150000L, 300000L, 600000L, 1200000L, 1800000L, 1800000L),
            List.of(1, 2, 3, 4, 5, 6, 40).stream().map(ClaudeUsageTest::interval).toList());
        equal(1L, UsageCard.delay(true, false, 1, 120000, 1, 120000));
        equal(0L, UsageCard.delay(true, false, 1, 120001, 1, 120000));
    }
    private static long interval(int failures) { return UsageCard.claudeInterval(failures); }
    private static void presentation() {
        long now = (RESET - 90061) * 1000;
        var session = new Window(69, 0, RESET, Window.SESSION);
        var named = new Window(30, 10080, RESET, "Fable");
        for (var mode : List.of(Ui.Mode.TR, Ui.Mode.EN)) {
            boolean english = mode == Ui.Mode.EN;
            Ui.activate(mode);
            equal(english ? "Session" : "Oturum", UsageCard.period(session));
            equal(english ? "Fable · weekly" : "Fable · haftalık", UsageCard.period(named));
            equal(english ? "1 day  01:01:01" : "1 gün  01:01:01", UsageCard.countdown(session, now));
            equal(english ? "1 day  01:01:01" : "1 gün  01:01:01", UsageCard.countdown(session, now + 1));
            equal(english ? "1 day  01:01:00" : "1 gün  01:01:00", UsageCard.countdown(session, now + 1000));
            equal("", UsageCard.countdown(session, RESET * 1000));
            Component text = UsageCard.meter(session, now).getComponent(0);
            equal(true, ((JLabel) text).getText().contains(Ui.percent(69)));
        }
        Ui.activate(Ui.Mode.TR);
        var week = new Window(80, 10080, 0);
        var other = new Window(95, 10080, 0, "Opus");
        equal(List.of(session, week, named), UsageCard.featured(List.of(session, week, other, named)));
        equal(List.of(week, other), UsageCard.featured(List.of(week, other)));
    }
    public static void main(String[] args) throws Exception {
        protocol();
        tool();
        cadence();
        SwingUtilities.invokeAndWait(ClaudeUsageTest::presentation);
        System.out.println("Claude usage · 6% used is 94% left, no invented value, causes, bounds, cadence, tool path, TR/EN passed");
    }
}
