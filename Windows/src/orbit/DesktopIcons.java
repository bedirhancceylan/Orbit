package orbit;

import java.awt.EventQueue;
import java.awt.GraphicsEnvironment;
import java.awt.Rectangle;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;

/** Read-only Explorer icon bounds. Invoke from a worker, never from drag events. */
public final class DesktopIcons {
    private DesktopIcons() {}

    // Search only Explorer desktop hosts, then only ListItem children of the
    // desktop list. Request bounds in one cached batch with no live item handles.
    private static final String QUERY = """
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName UIAutomationClient
        Add-Type -AssemblyName UIAutomationTypes
        Add-Type -AssemblyName System.Windows.Forms
        function MouseHeld {
            [System.Windows.Forms.Application]::DoEvents()
            return [System.Windows.Forms.Control]::MouseButtons -ne [System.Windows.Forms.MouseButtons]::None
        }
        $held = MouseHeld
        $ae = [System.Windows.Automation.AutomationElement]
        $child = [System.Windows.Automation.TreeScope]::Children
        $desc = [System.Windows.Automation.TreeScope]::Descendants
        $prog = [System.Windows.Automation.PropertyCondition]::new($ae::ClassNameProperty, 'Progman')
        $worker = [System.Windows.Automation.PropertyCondition]::new($ae::ClassNameProperty, 'WorkerW')
        $hosts = [System.Windows.Automation.OrCondition]::new($prog, $worker)
        $list = [System.Windows.Automation.PropertyCondition]::new($ae::ClassNameProperty, 'SysListView32')
        $item = [System.Windows.Automation.PropertyCondition]::new($ae::ControlTypeProperty, [System.Windows.Automation.ControlType]::ListItem)
        $request = [System.Windows.Automation.CacheRequest]::new()
        $request.AutomationElementMode = [System.Windows.Automation.AutomationElementMode]::None
        $request.Add($ae::BoundingRectangleProperty)
        $found = $false
        foreach ($window in $ae::RootElement.FindAll($child, $hosts)) {
            $folder = $window.FindFirst($desc, $list)
            if ($null -eq $folder) { continue }
            $found = $true
            $token = $request.Activate()
            try {
                foreach ($entry in $folder.FindAll($child, $item)) {
                    $r = $entry.Cached.BoundingRectangle
                    if ($r.IsEmpty -or $r.Width -le 0 -or $r.Height -le 0) { exit 3 }
                    $x = [int][Math]::Floor($r.Left)
                    $y = [int][Math]::Floor($r.Top)
                    $right = [int][Math]::Ceiling($r.Right)
                    $bottom = [int][Math]::Ceiling($r.Bottom)
                    [Console]::WriteLine(('{0} {1} {2} {3}' -f $x, $y, $right, $bottom))
                }
            } finally { $token.Dispose() }
        }
        if (-not $found) { exit 2 }
        if ($held -or (MouseHeld)) { [Console]::WriteLine('HELD') }
        [Console]::WriteLine('END')
        """;
    private static final int LIMIT = 1024 * 1024;

    record Sample(List<Rectangle> bounds,boolean mouseHeld) {
        Sample {
            bounds=bounds.stream().map(Rectangle::new).distinct().sorted(Comparator
                .comparingInt((Rectangle r)->r.x).thenComparingInt(r->r.y)
                .thenComparingInt(r->r.width).thenComparingInt(r->r.height)).toList();
        }
    }

    public static List<Rectangle> read() throws IOException { return protectedAreas(scan().bounds()); }

    static Sample scan() throws IOException {
        if (!System.getProperty("os.name", "").startsWith("Windows")) return new Sample(List.of(),false);
        if (EventQueue.isDispatchThread() || GraphicsEnvironment.isHeadless()) {
            throw new IOException("Desktop scan requires a background worker and an interactive session.");
        }
        String root = System.getenv("SystemRoot");
        if (root == null || !Path.of(root).isAbsolute()) throw new IOException("Windows directory unavailable.");
        Path shell = Path.of(root, "System32", "WindowsPowerShell", "v1.0", "powershell.exe");
        Process process = new ProcessBuilder(shell.toString(), "-NoLogo", "-NoProfile", "-NonInteractive",
                "-WindowStyle", "Hidden", "-Command", QUERY)
                .redirectError(ProcessBuilder.Redirect.DISCARD).start();
        // Drain the bounded pipe concurrently so a large desktop cannot deadlock
        // the worker. The timeout covers both UI Automation and the reader.
        FutureTask<byte[]> output = new FutureTask<>(() -> {
            try (var stream = process.getInputStream()) {
                return stream.readNBytes(LIMIT + 1);
            }
        });
        try {
            process.getOutputStream().close();
            Thread drain = new Thread(output, "Orbit icon bounds");
            drain.setDaemon(true);
            drain.start();
            byte[] bytes = output.get(6, TimeUnit.SECONDS);
            if (bytes.length > LIMIT || !process.waitFor(1, TimeUnit.SECONDS) || process.exitValue() != 0) {
                throw new IOException("Explorer icon bounds unavailable.");
            }
            var displays = new ArrayList<Display>();
            for (var device : GraphicsEnvironment.getLocalGraphicsEnvironment().getScreenDevices()) {
                var config = device.getDefaultConfiguration();
                var transform = config.getDefaultTransform();
                displays.add(new Display(config.getBounds(), transform.getScaleX(), transform.getScaleY()));
            }
            return decode(new String(bytes, StandardCharsets.US_ASCII),displays);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IOException("Desktop scan interrupted.", e);
        } catch (TimeoutException | ExecutionException e) {
            throw new IOException("Could not read Explorer bounds.", e);
        } finally {
            if (process.isAlive()) process.destroyForcibly();
            output.cancel(true);
        }
    }

    static Sample decode(String raw,List<Display> displays)throws IOException{
        String output=raw.replace("\r\n","\n");
        boolean held=output.endsWith("HELD\nEND\n");
        return new Sample(parse(held?output.replace("HELD\nEND\n","END\n"):output,displays),held);
    }

    /** A stale, failed or in-drag sample cannot validate an earlier observation.
     * A shrinking list (including a reported empty desktop) needs an extra read. */
    static final class Stability {
        enum Result { IGNORE, CONFIRM, CHANGED, SAME }
        static final long MAX_AGE=TimeUnit.SECONDS.toNanos(5);
        private List<Rectangle> stable,candidate;
        private int count;
        private long last;
        private Long lastGesture;

        void reset(){stable=candidate=null;lastGesture=null;}
        void gestureEnded(long now){candidate=null;lastGesture=now;}
        Result observe(Sample sample,long start,long now){
            if(sample==null||sample.mouseHeld()||now-start>MAX_AGE||(lastGesture!=null&&start-lastGesture<0)){
                candidate=null;
                return Result.IGNORE;
            }
            List<Rectangle> bounds=sample.bounds();
            if(bounds.equals(stable)){candidate=null;return Result.SAME;}
            if(!bounds.equals(candidate)||start-last>MAX_AGE){
                candidate=bounds;count=1;last=now;
            }else if(start-last>=TimeUnit.MILLISECONDS.toNanos(400)){
                count++;last=now;
            }
            int required=bounds.isEmpty()||stable!=null&&bounds.size()<stable.size()?3:2;
            if(count<required)return Result.CONFIRM;
            stable=bounds;candidate=null;
            return Result.CHANGED;
        }
    }

    // Grow each item independently after conversion to AWT units. The solver
    // adds 6 more units for both card/card and card/icon separation.
    static List<Rectangle> protectedAreas(List<Rectangle> icons) {
        var areas = new ArrayList<Rectangle>(icons.size());
        for (Rectangle icon : icons) {
            if (icon.isEmpty()) continue;
            Rectangle area = new Rectangle(icon);
            area.grow(10, 10);
            areas.add(area);
        }
        return List.copyOf(areas);
    }

    // UI Automation reports physical pixels. Windows AWT keeps each monitor's
    // virtual origin and scales local offsets. Round outward to protect labels.
    record Display(Rectangle bounds, double scaleX, double scaleY) {
        Rectangle convert(int x, int y, int right, int bottom) {
            int left = (int) Math.floor(((double) x - bounds.x) / scaleX);
            int top = (int) Math.floor(((double) y - bounds.y) / scaleY);
            int endX = (int) Math.ceil(((double) right - bounds.x) / scaleX);
            int endY = (int) Math.ceil(((double) bottom - bounds.y) / scaleY);
            left = Math.max(0, left);
            top = Math.max(0, top);
            endX = Math.min(bounds.width, endX);
            endY = Math.min(bounds.height, endY);
            if (endX <= left || endY <= top) return null;
            return new Rectangle(bounds.x + left, bounds.y + top, endX - left, endY - top);
        }
    }

    static List<Rectangle> parse(String output, List<Display> displays) throws IOException {
        String[] lines = output.lines().toArray(String[]::new);
        if (lines.length == 0 || !lines[lines.length - 1].equals("END") || displays.isEmpty()) {
            throw new IOException("Incomplete desktop scan.");
        }
        var result = new ArrayList<Rectangle>();
        for (int i = 0; i + 1 < lines.length; i++) {
            String[] parts = lines[i].split(" ");
            if (parts.length != 4) throw new IOException("Invalid icon bounds.");
            try {
                int x = Integer.parseInt(parts[0]), y = Integer.parseInt(parts[1]);
                int right = Integer.parseInt(parts[2]), bottom = Integer.parseInt(parts[3]);
                if (x >= right || y >= bottom) throw new IOException("Invalid icon bounds.");
                int count = result.size();
                for (Display screen : displays) {
                    Rectangle part = screen.convert(x, y, right, bottom);
                    if (part != null) result.add(part);
                }
                // Explorer can still report the previous monitor layout after
                // a disconnect. It is not evidence of an empty desktop.
                if (result.size() == count) throw new IOException("Icon outside current displays.");
            } catch (NumberFormatException exception) {
                throw new IOException("Invalid icon bounds.");
            }
        }
        return List.copyOf(result);
    }
}
