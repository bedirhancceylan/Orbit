package orbit;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import static orbit.UsageProtocol.*;

/**
 * Read the plan limits through the user's own, unmodified Claude Code. On Windows
 * it keeps its login in its own profile folder instead of Credential Manager, so
 * Orbit never signs in, copies or opens that login. The usage command is answered
 * locally, without a prompt to a model.
 * https://code.claude.com/docs/en/agent-sdk/typescript#sdkusagereport
 */
final class ClaudeUsage extends UsageClient {
    static final List<String> USAGE = List.of("-p", "/usage", "--output-format", "stream-json", "--verbose", "--safe-mode",
            "--no-session-persistence", "--strict-mcp-config", "--tools", "");
    static final List<String> STATUS = List.of("auth", "status", "--json");
    private static final int LIMIT = 1048576;
    private static final int[] MINIMUM = {2, 1, 273};
    private static volatile String verified;
    interface Call { String run(List<String> arguments) throws IOException; }

    @Override List<Window> run(Path selected, Action action) throws IOException {
        if (action == Action.LOGOUT) return List.of(); // Only Orbit forgets the tool.
        if (!System.getProperty("os.name", "").startsWith("Windows") || selected == null
                || !selected.toString().matches("[A-Za-z]:[\\\\/].+")
                || !"claude.exe".equalsIgnoreCase(selected.getFileName().toString())) throw new Failure(ErrorCode.UNSAFE);
        Path exe = selected.toAbsolutePath().normalize(), root = local("SystemRoot");
        try {
            verify(exe, root);
            return read(arguments -> output(exe, root, arguments));
        } finally { stop(); }
    }

    static List<Window> read(Call call) throws IOException {
        if (!supported(call.run(List.of("--version")))) throw new Failure(ErrorCode.OUTDATED);
        List<Window> windows = parse(call.run(USAGE));
        if (windows != null) {
            if (windows.isEmpty()) throw new Failure(ErrorCode.UNAVAILABLE);
            return windows;
        }
        // Tell an ended session from a rate limit or a lost connection.
        Map<?, ?> account = Json.object(call.run(STATUS).replaceAll("[\\r\\n]", " ").strip());
        if (!Boolean.TRUE.equals(account.get("loggedIn"))) throw new Failure(ErrorCode.SIGNED_OUT);
        throw new Failure("claude.ai".equals(account.get("authMethod")) ? ErrorCode.SERVICE : ErrorCode.UNSUPPORTED);
    }

    /** Null means that no current rows were returned. The text twin can be an old snapshot. */
    static List<Window> parse(String output) {
        for (String line : output.split("\\R")) {
            Map<?, ?> packet;
            try { packet = Json.object(line.strip()); } catch (Failure ignored) { continue; }
            if (!"assistant".equals(packet.get("type")) || !(packet.get("usage_report") instanceof Map<?, ?> report)) continue;
            if (!(report.get("rate_limits") instanceof Map<?, ?> plan) || !(plan.get("limits") instanceof List<?> rows)) return null;
            var windows = new ArrayList<Window>();
            for (Object row : rows) if (row instanceof Map<?, ?> entry) {
                Window window = window(entry);
                if (window != null) windows.add(window);
            }
            windows.sort(Comparator.comparingInt(w -> w.name().equals(Window.SESSION) ? 0 : w.name().isEmpty() ? 1 : 2));
            return List.copyOf(windows);
        }
        return null;
    }
    private static Window window(Map<?, ?> row) {
        if (!(row.get("kind") instanceof String kind) || !(row.get("percent") instanceof Number percent)) return null;
        double used = percent.doubleValue();
        if (!Double.isFinite(used) || used < 0) return null;
        double left = Math.max(0, 100 - used);
        long reset = seconds(row.get("resets_at"));
        if (kind.equals("session")) return new Window(left, 0, reset, Window.SESSION);
        if (kind.equals("weekly_all")) return new Window(left, 10080, reset);
        String name = row.get("scope") instanceof Map<?, ?> scope ? label(scope) : "";
        return name.isEmpty() ? null : new Window(left, "weekly".equals(row.get("group")) ? 10080 : 0, reset, name);
    }
    private static String label(Map<?, ?> scope) {
        for (String key : List.of("model", "surface"))
            if (scope.get(key) instanceof Map<?, ?> part && part.get("display_name") instanceof String text) {
                String clean = text.replaceAll("\\p{C}", "").strip();
                int length = clean.codePointCount(0, clean.length());
                return length <= 24 ? clean : clean.substring(0, clean.offsetByCodePoints(0, 24));
            }
        return "";
    }
    static long seconds(Object value) {
        if (!(value instanceof String text) || text.length() > 40) return 0;
        try {
            long time = OffsetDateTime.parse(text).toEpochSecond();
            return time > 0 && time < 253402300800L ? time : 0;
        } catch (java.time.DateTimeException ignored) { return 0; }
    }
    static boolean supported(String version) {
        String[] parts = version.strip().split("\\s")[0].split("[.]", -1);
        if (parts.length != 3) return false;
        for (int i = 0; i < 3; i++) {
            if (!parts[i].matches("[0-9]{1,6}")) return false;
            int difference = Integer.parseInt(parts[i]) - MINIMUM[i];
            if (difference != 0) return difference > 0;
        }
        return true;
    }

    // MARK: Windows

    /** The documented native location, without a search of PATH or an account folder. */
    static Path known() {
        try {
            Path path = local("USERPROFILE").resolve(".local/bin/claude.exe");
            return Files.isRegularFile(path) ? path : null;
        } catch (IOException | RuntimeException ignored) { return null; }
    }
    /** The binary is large. Check an unchanged file once per launch of Orbit. */
    private void verify(Path exe, Path root) throws IOException {
        try {
            if (!Files.isRegularFile(exe)) throw new Failure(ErrorCode.UNSAFE);
            String stamp = exe + "|" + Files.size(exe) + "|" + Files.getLastModifiedTime(exe).toMillis();
            if (stamp.equals(verified)) return;
            Path shell = root.resolve("System32/WindowsPowerShell/v1.0/powershell.exe");
            var check = environment(new ProcessBuilder(shell.toString(), "-NoLogo", "-NoProfile", "-NonInteractive",
                    "-WindowStyle", "Hidden", "-Command", verification("'Anthropic, PBC'", false)), root);
            check.environment().put("ORBIT_SELECTED", exe.toString());
            check.environment().put("PSModulePath", shell.resolveSibling("Modules").toString());
            check.directory(shell.getParent().toFile());
            Process guard = launch(check, true);
            if (!"OK".equals(line(guard.getInputStream(), 16).strip())) throw new Failure(ErrorCode.UNSAFE);
            guard.getOutputStream().close();
            verified = stamp;
        } catch (IOException e) { throw new Failure(ErrorCode.UNSAFE); }
    }
    private static ProcessBuilder environment(ProcessBuilder process, Path root) {
        restricted(process, root, root);
        var values = process.environment();
        values.remove("CODEX_HOME");
        Path system = root.resolve("System32");
        values.put("PATH", system + ";" + system.resolve("WindowsPowerShell/v1.0"));
        for (String key : List.of("DISABLE_AUTOUPDATER", "DISABLE_TELEMETRY", "DISABLE_ERROR_REPORTING")) values.put(key, "1");
        return process;
    }
    private String output(Path exe, Path root, List<String> arguments) throws IOException {
        var command = new ArrayList<String>();
        command.add(exe.toString());
        command.addAll(arguments);
        var process = environment(new ProcessBuilder(command), root);
        // A neutral folder, so that no project of the user is opened.
        process.directory(local("TEMP").toFile());
        Process child = launch(process, false);
        child.getOutputStream().close();
        try (InputStream in = child.getInputStream()) { return collect(in); }
    }
    static String collect(InputStream in) throws IOException {
        var bytes = new ByteArrayOutputStream();
        byte[] part = new byte[16384];
        for (int n; (n = in.read(part)) >= 0; ) {
            if (bytes.size() + n > LIMIT) throw new Failure(ErrorCode.SERVICE);
            bytes.write(part, 0, n);
        }
        return bytes.toString(StandardCharsets.UTF_8);
    }
}
