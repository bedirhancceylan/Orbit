package orbit;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

/** Remember only where the user's Claude Code is, never an account or a percentage. */
final class ClaudeTool {
    private ClaudeTool() {}
    private static Path file() throws IOException { return UsageClient.local("LOCALAPPDATA").resolve("Orbit/claude-tool.txt"); }
    static Path load() {
        try { return parse(Files.size(file()) > 1024 ? "" : Files.readString(file())); }
        catch (IOException | RuntimeException ignored) { return null; }
    }
    static Path parse(String text) {
        String line = text.strip();
        return line.matches("[A-Za-z]:[\\\\/][^\\r\\n]+[\\\\/](?i:claude\\.exe)") ? Path.of(line) : null;
    }
    static void save(Path tool) {
        try {
            if (tool == null) Files.deleteIfExists(file());
            else Files.writeString(file(), tool.toString());
        } catch (IOException | RuntimeException ignored) { } // The next launch asks again.
    }
}
