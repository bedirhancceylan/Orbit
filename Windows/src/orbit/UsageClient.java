package orbit;

import java.awt.Desktop;
import java.io.BufferedInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.concurrent.TimeUnit;
import static orbit.UsageProtocol.*;

/** One bounded transaction. The signed client owns OAuth and Windows Credential Manager. */
class UsageClient {
    volatile boolean stopped;
    private volatile Process verifier;
    private volatile Process server;

    // No path is interpolated into command text. Keep the checked executable open
    // without write/delete sharing until Windows has loaded the verified image.
    private static final String VERIFY = """
        $ErrorActionPreference = 'Stop'
        $path = $env:ORBIT_SELECTED
        if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($path)).DriveType -ne 'Fixed') { exit 1 }
        $lock = [IO.File]::Open($path,'Open','Read','Read')
        try {
            $signature = Get-AuthenticodeSignature -LiteralPath $path
            if ($signature.Status -ne 'Valid' -or $signature.SignatureType -ne 'Authenticode') { exit 1 }
            $publisher = $signature.SignerCertificate.GetNameInfo('SimpleName', $false)
            if ($publisher -notin @(PUBLISHERS)) { exit 1 }
            FOLDER
            [Console]::WriteLine('OK')
            [Console]::Out.Flush()
            [void][Console]::ReadLine()
        } finally { $lock.Dispose() }
        """;
    private static final String FOLDER = """
            $user = [Security.Principal.WindowsIdentity]::GetCurrent().User
            $dir = $env:CODEX_HOME
            if (-not [IO.Directory]::Exists($dir)) {
                $acl = [Security.AccessControl.DirectorySecurity]::new()
                $acl.SetAccessRuleProtection($true, $false)
                $acl.SetOwner($user)
                $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($user,'FullControl','ContainerInherit, ObjectInherit','None','Allow'))
                [void][IO.Directory]::CreateDirectory($dir, $acl)
            }
            if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) { exit 1 }
            $access = [IO.Directory]::GetAccessControl($dir)
            if ($access.GetOwner([Security.Principal.SecurityIdentifier]) -ne $user) { exit 1 }
            foreach ($rule in $access.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])) {
                if ($rule.AccessControlType -eq 'Allow' -and $rule.IdentityReference -ne $user) { exit 1 }
            }
        """;
    static String verification(String publishers, boolean folder) {
        return VERIFY.replace("PUBLISHERS", publishers).replace("FOLDER", folder ? FOLDER : "");
    }
    private static final String CHECK = verification("'OpenAI, L.L.C.', 'OpenAI, LLC', 'OpenAI OpCo, LLC', 'OpenAI, Inc.'", true);

    static Path local(String key) throws Failure {
        String value = System.getenv(key);
        if (value == null || !value.matches("[A-Za-z]:[\\\\/].+")) throw new Failure(ErrorCode.UNSAFE);
        return Path.of(value);
    }
    static ProcessBuilder restricted(ProcessBuilder pb, Path root, Path home) {
        var env = pb.environment();
        env.clear();
        for (String key : List.of("SystemRoot", "WINDIR", "USERPROFILE", "APPDATA", "LOCALAPPDATA", "TEMP", "TMP")) {
            String value = System.getenv(key);
            if (value != null) env.put(key, value);
        }
        env.put("PATH", root.resolve("System32").toString());
        env.put("CODEX_HOME", home.toString());
        return pb.redirectError(ProcessBuilder.Redirect.DISCARD);
    }
    synchronized Process launch(ProcessBuilder process, boolean check) throws IOException {
        if (stopped) throw new Failure(ErrorCode.SERVICE);
        Process child = process.start();
        if (check) verifier = child;
        else server = child;
        return child;
    }

    synchronized void stop() {
        stopped = true;
        if (server != null && server.isAlive()) server.destroyForcibly();
        if (verifier != null && verifier.isAlive()) verifier.destroyForcibly();
    }

    List<Window> run(Path selected, Action action) throws IOException {
        if (!System.getProperty("os.name", "").startsWith("Windows") || selected == null
                || !selected.toString().matches("[A-Za-z]:[\\\\/].+")
                || !"codex.exe".equalsIgnoreCase(selected.getFileName().toString())) throw new Failure(ErrorCode.UNSAFE);
        Path exe = selected.toAbsolutePath().normalize();
        Path root = local("SystemRoot");
        Path home = local("LOCALAPPDATA").resolve("Orbit-Codex");
        Path shell = root.resolve("System32/WindowsPowerShell/v1.0/powershell.exe");
        var check = restricted(new ProcessBuilder(shell.toString(), "-NoLogo", "-NoProfile", "-NonInteractive",
                "-WindowStyle", "Hidden", "-Command", CHECK), root, home);
        check.environment().put("ORBIT_SELECTED", exe.toString());
        check.environment().put("PSModulePath", shell.resolveSibling("Modules").toString());
        check.directory(shell.getParent().toFile());
        try {
            if (!Files.isRegularFile(exe) || !exe.toRealPath().equals(exe)) throw new Failure(ErrorCode.UNSAFE);
            Process guard = launch(check, true);
            if (!"OK".equals(line(guard.getInputStream(), 16).strip())) throw new Failure(ErrorCode.UNSAFE);
            var command = restricted(new ProcessBuilder(exe.toString(), "app-server",
                    "-c", "cli_auth_credentials_store='keyring'", "-c", "analytics.enabled=false"), root, home);
            command.directory(home.toFile());
            Process cli = launch(command, false);
            guard.getOutputStream().close();
            try (var in = new BufferedInputStream(cli.getInputStream()); OutputStream out = cli.getOutputStream()) {
                return exchange(new Channel() {
                    public void send(String message) throws IOException {
                        out.write((message + "\n").getBytes(StandardCharsets.UTF_8));
                        out.flush();
                    }
                    public String read() throws IOException { return line(in, 1048576); }
                    public void browse(URI uri) throws IOException {
                        if (stopped || !Desktop.isDesktopSupported()) throw new Failure(ErrorCode.SERVICE);
                        Desktop.getDesktop().browse(uri);
                    }
                }, action);
            } finally {
                try { cli.waitFor(500, TimeUnit.MILLISECONDS); }
                catch (InterruptedException e) { Thread.currentThread().interrupt(); }
            }
        } catch (IOException e) {
            if (server == null) throw new Failure(ErrorCode.UNSAFE);
            if (e instanceof Failure failure) throw failure;
            throw new Failure(ErrorCode.SERVICE);
        } finally { stop(); }
    }

    static String line(java.io.InputStream in, int limit) throws IOException {
        var bytes = new ByteArrayOutputStream();
        while (bytes.size() <= limit) {
            int b = in.read();
            if (b < 0) break;
            if (b == '\n') return bytes.toString(StandardCharsets.UTF_8);
            bytes.write(b);
        }
        throw new Failure(ErrorCode.SERVICE);
    }
}
