package orbit;

import javax.imageio.*;
import javax.imageio.stream.MemoryCacheImageInputStream;
import javax.swing.*;
import javax.swing.Timer;
import java.awt.*;
import java.awt.event.*;
import java.awt.geom.*;
import java.awt.image.BufferedImage;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.*;
import java.util.concurrent.*;

/** Explicitly connected Windows 10 1809+ System Media Transport Controls.
 * Only a numeric command travels to the fixed worker, never media metadata.
 * One local process per connected card. No executable, URL or file supplied by a track. */
public final class MediaCard extends JComponent implements CardGestures.DragRegion, CardGestures.PressRegion {
    private static final long serialVersionUID=1L;
    private static final String WORKER="""
        $ErrorActionPreference='Stop'
        $ProgressPreference='SilentlyContinue'
        Add-Type -AssemblyName System.Runtime.WindowsRuntime
        $M=[Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager,Windows.Media.Control,ContentType=WindowsRuntime]
        $P=[Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties,Windows.Media.Control,ContentType=WindowsRuntime]
        $S=[Windows.Storage.Streams.IRandomAccessStreamWithContentType,Windows.Storage.Streams,ContentType=WindowsRuntime]
        $asTask=[System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
          $_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
        } | Select-Object -First 1
        function Complete($op,[Type]$type) {
          $task=$asTask.MakeGenericMethod($type).Invoke($null,@($op))
          if (-not $task.Wait(2000)) { throw 'timeout' }
          return $task.Result
        }
        function Text64([string]$value) {
          [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($value.Substring(0,[Math]::Min(256,$value.Length))))
        }
        function Artwork($thumb) {
          if ($null -eq $thumb) {return ''}
          $raw=$null
          $stream=$null
          try {
            $raw=Complete ($thumb.OpenReadAsync()) $S
            if ($raw.Size -le 0 -or $raw.Size -gt 1048576) {return ''}
            $stream=[System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($raw)
            $bytes=New-Object byte[] ([int]$raw.Size)
            $n=0
            while ($n -lt $bytes.Length) {
              $part=$stream.Read($bytes,$n,$bytes.Length-$n)
              if ($part -le 0) {return ''}
              $n+=$part
            }
            return [Convert]::ToBase64String($bytes)
          } catch {return ''} finally {
            if ($stream) {$stream.Dispose()} elseif ($raw) {$raw.Dispose()}
          }
        }
        $manager=Complete ($M::RequestAsync()) $M
        $last=$null
        $bound=$null
        $generation=0
        $hasImage=$false
        while ($null -ne ($request=[Console]::ReadLine())) {
          try {
            $session=$manager.GetCurrentSession()
            if ($null -eq $session) { $last=$null; [Console]::WriteLine('idle'); continue }
            if ($null -eq $bound) { $bound=$session }
            if (-not [object]::ReferenceEquals($session,$bound)) { [Console]::WriteLine('changed'); break }
            $meta=Complete ($session.TryGetMediaPropertiesAsync()) $P
            $timeline=$session.GetTimelineProperties()
            $key=@($session.SourceAppUserModelId,$meta.Title,$meta.Artist,$meta.AlbumTitle,$meta.TrackNumber,$timeline.StartTime.Ticks,$timeline.EndTime.Ticks) -join [char]0
            $ok=$true
            if ($request -ne '0') {
              if ($last -cne $key -or -not [object]::ReferenceEquals($session,$manager.GetCurrentSession())) { $ok=$false }
              elseif ($request -eq '1') { $ok=Complete ($session.TrySkipPreviousAsync()) ([bool]) }
              elseif ($request -eq '2') {
                $state=$session.GetPlaybackInfo()
                if ($state.Controls.IsPlayPauseToggleEnabled) { $ok=Complete ($session.TryTogglePlayPauseAsync()) ([bool]) }
                elseif ([string]$state.PlaybackStatus -eq 'Playing' -and $state.Controls.IsPauseEnabled) { $ok=Complete ($session.TryPauseAsync()) ([bool]) }
                elseif ([string]$state.PlaybackStatus -ne 'Playing' -and $state.Controls.IsPlayEnabled) { $ok=Complete ($session.TryPlayAsync()) ([bool]) }
                else { $ok=$false }
              }
              elseif ($request -eq '3') { $ok=Complete ($session.TrySkipNextAsync()) ([bool]) }
              elseif ($request -match '^4 ([0-9]{1,7})$') {
                $timeline=$session.GetTimelineProperties()
                $ticks=$timeline.StartTime.Ticks+[long](($timeline.EndTime.Ticks-$timeline.StartTime.Ticks)*([long]$Matches[1]/1000000.0))
                if ($session.GetPlaybackInfo().Controls.IsPlaybackPositionEnabled -and $ticks -ge $timeline.StartTime.Ticks -and $ticks -le $timeline.EndTime.Ticks) {
                  $ok=Complete ($session.TryChangePlaybackPositionAsync($ticks)) ([bool])
                } else { $ok=$false }
              } else { $ok=$false }
            }
            $info=$session.GetPlaybackInfo()
            $controls=$info.Controls
            $t=$session.GetTimelineProperties()
            $time=[long](($t.Position-$t.StartTime).TotalMilliseconds)
            $length=[long](($t.EndTime-$t.StartTime).TotalMilliseconds)
            $playing=([string]$info.PlaybackStatus -eq 'Playing')
            $canToggle=$controls.IsPlayPauseToggleEnabled -or ($playing -and $controls.IsPauseEnabled) -or (-not $playing -and $controls.IsPlayEnabled)
            if ($playing -and $time -ge 0 -and $length -gt 0) {
              $age=[DateTimeOffset]::Now-$t.LastUpdatedTime
              if ($age.TotalMilliseconds -gt 0 -and $age.TotalMilliseconds -lt $length) {
                $rate=1.0
                if ($null -ne $info.PlaybackRate) {$rate=$info.PlaybackRate}
                $time+=[long]($age.TotalMilliseconds*$rate)
              }
            }
            if ($last -cne $key) { $generation++ }
            $art='-'
            if ($last -cne $key -or -not $hasImage) {
              $art=Artwork $meta.Thumbnail
              $hasImage=($art.Length -gt 0)
            }
            $last=$key
            $parts=@('ok',(Text64 $meta.Title),(Text64 $meta.Artist),$time,$length,[int]$playing,[int]$controls.IsPreviousEnabled,[int]$canToggle,[int]$controls.IsNextEnabled,[int]$controls.IsPlaybackPositionEnabled,[int]$ok,$art,$generation)
            [Console]::WriteLine(($parts -join '|'))
          } catch { $last=$null; [Console]::WriteLine('error') }
        }
        """;

    static final int MAX_LINE=1_410_000;
    static String readLine(InputStream input) throws IOException {
        ByteArrayOutputStream bytes=new ByteArrayOutputStream(256);
        for (int i=0;i<=MAX_LINE;i++) {
            int next=input.read();
            if (next<0) throw new EOFException();
            if (next==10) return bytes.toString(StandardCharsets.US_ASCII);
            if (next!=13) bytes.write(next);
        }
        throw new IOException();
    }
    private static String decode(String s) throws IOException {
        if (s.length()>1700) throw new IOException();
        return new String(Base64.getDecoder().decode(s),StandardCharsets.UTF_8).replaceAll("\\p{Cntrl}"," ").strip();
    }
    /** A cover is drawn with every turn of the record. One int for each pixel is the quickest to draw, so it is
     * turned into that once, when it arrives. */
    private static BufferedImage plain(BufferedImage art) {
        int type=art.getColorModel().hasAlpha()?BufferedImage.TYPE_INT_ARGB:BufferedImage.TYPE_INT_RGB;
        if (art.getType()==type) return art;
        var copy=new BufferedImage(art.getWidth(),art.getHeight(),type);
        var g=copy.createGraphics();g.drawImage(art,0,0,null);g.dispose();return copy;
    }
    static BufferedImage artwork(String encoded) {
        if (encoded.isEmpty()) return null;
        try (var stream=new MemoryCacheImageInputStream(new ByteArrayInputStream(Base64.getDecoder().decode(encoded)))) {
            var readers=ImageIO.getImageReaders(stream);
            if (!readers.hasNext()) return null;
            var reader=readers.next();
            try {
                reader.setInput(stream,true,true);
                int w=reader.getWidth(0),h=reader.getHeight(0);
                if (w<1 || h<1 || w>4096 || h>4096 || (long)w*h>12_000_000) return null;
                var params=reader.getDefaultReadParam();
                int step=Math.max(1,Math.max(w,h)/256);
                params.setSourceSubsampling(step,step,0,0);
                return plain(reader.read(0,params));
            } finally {reader.dispose();}
        } catch (IOException | RuntimeException ex) {return null;}
    }
    record Snapshot(String title,String artist,long position,long length,boolean playing,boolean previous,
            boolean toggle,boolean next,boolean seek,boolean accepted,BufferedImage art,long generation) {
        boolean enabled(int action) {
            return switch(action) {case 1->previous;case 2->toggle;case 3->next;case 4->seek&&length>0;default->false;};
        }
    }
    static Snapshot parse(String line,Snapshot previous) throws IOException {
        if (line.equals("idle")) return null;
        String[] parts=line.split("\\|",-1);
        if ((parts.length!=12&&parts.length!=13) || !parts[0].equals("ok") || line.length()>MAX_LINE) throw new IOException();
        try {
            String title=decode(parts[1]),artist=decode(parts[2]);
            long length=Math.max(0,Long.parseLong(parts[4]));
            long pos=Math.max(0,Math.min(length,Long.parseLong(parts[3])));
            boolean[] flags=new boolean[6];
            for(int i=0;i<6;i++) {
                if (!parts[5+i].equals("1") && !parts[5+i].equals("0")) throw new IOException();
                flags[i]=parts[5+i].equals("1");
            }
            long generation=parts.length==13?Long.parseLong(parts[12]):0;
            if(generation<0)throw new IOException();
            BufferedImage image=parts[11].equals("-") ?
                    (previous!=null && previous.generation==generation && previous.title.equals(title) && previous.artist.equals(artist)?previous.art:null)
                    :artwork(parts[11]);
            return new Snapshot(title,artist,pos,length,flags[0],flags[1],flags[2],flags[3],flags[4],flags[5],image,generation);
        } catch (IllegalArgumentException invalid) {throw new IOException();}
    }

    private static final ScheduledExecutorService TIMEOUT=Executors.newSingleThreadScheduledExecutor(r->{
        Thread t=new Thread(r,"Orbit media timeout");t.setDaemon(true);return t;
    });
    interface Channel {
        Snapshot query(String command,Snapshot previous) throws IOException;
        void close();
    }
    private static final class Worker implements Channel {
        private volatile boolean closed;
        private volatile Process process;
        private InputStream input;
        public void close() {
            closed=true;
            Process p=process;
            if (p!=null) p.destroyForcibly();
        }
        public Snapshot query(String cmd,Snapshot previous) throws IOException {
            if (closed) throw new IOException();
            if (process==null) {
                String root=System.getenv("SystemRoot");
                if (!System.getProperty("os.name","").startsWith("Windows") || root==null || !Path.of(root).isAbsolute()) throw new IOException();
                Path shell=Path.of(root,"System32","WindowsPowerShell","v1.0","powershell.exe");
                process=new ProcessBuilder(shell.toString(),"-NoLogo","-NoProfile","-NonInteractive",
                        "-WindowStyle","Hidden","-Command",WORKER).redirectError(ProcessBuilder.Redirect.DISCARD).start();
                if (closed) {close();throw new IOException();}
                input=new BufferedInputStream(process.getInputStream());
            }
            var timeout=TIMEOUT.schedule(this::close,8,TimeUnit.SECONDS);
            try {
                OutputStream pipe=process.getOutputStream();
                pipe.write((cmd+"\n").getBytes(StandardCharsets.US_ASCII));pipe.flush();
                return parse(readLine(input),previous);
            } finally {timeout.cancel(false);}
        }
    }

    private final Timer ticker;
    private Snapshot current;
    private Channel worker;
    private boolean busy,disposed,failed;
    private final java.util.function.Supplier<Channel> connector;
    private int pressed=-1;
    private void perform(int cmd){
        if(catalogPreview||disposed||protectedSession)return;
        if(cmd==5&&worker==null){
            worker=connector.get();failed=false;
            if(isShowing())ticker.start();request("0");
        }else if(cmd==6&&worker!=null)disconnect();
        else if(!busy&&current!=null&&cmd>0&&cmd<4&&current.enabled(cmd))request(Integer.toString(cmd));
    }
    private int command(int x,int y){
        if(worker==null)return x>=138&&x<=310&&y>=85&&y<=139?5:0;
        if(x>=278&&y<=42)return 6;
        return current==null?0:action(x,y);
    }
    private final class MediaAccess extends AccessibleJComponent implements javax.accessibility.AccessibleAction{
        @Override public javax.accessibility.AccessibleAction getAccessibleAction(){return this;}
        private int[] actions(){
            if(catalogPreview||disposed||protectedSession)return new int[0];
            if(worker==null)return new int[]{5};
            if(busy||current==null)return new int[]{6};
            return java.util.stream.IntStream.of(2,1,3,6).filter(v->v==6||current.enabled(v)).toArray();
        }
        public int getAccessibleActionCount(){return actions().length;}
        public String getAccessibleActionDescription(int index){
            int[] available=actions();if(index<0||index>=available.length)return null;
            return Ui.t(switch(available[index]){
                case 1->"Önceki";case 2->"Oynat / duraklat";case 3->"Sonraki";case 5->"Bağlan";default->"Bağlantıyı kes";
            });
        }
        public boolean doAccessibleAction(int index){
            int[] available=actions();if(index<0||index>=available.length)return false;
            int cmd=available[index];
            if(SwingUtilities.isEventDispatchThread())perform(cmd);else SwingUtilities.invokeLater(()->perform(cmd));
            return true;
        }
    }
    private boolean scrubbing,queuedSeek,barPress;
    private int thumb=-1;
    private static final Set<MediaCard> live=Collections.newSetFromMap(new WeakHashMap<>());
    private static boolean protectedSession;
    private long updated,nextPoll;
    private boolean pendingRefresh;
    @Override public javax.accessibility.AccessibleContext getAccessibleContext(){
        if(accessibleContext==null)accessibleContext=new MediaAccess();
        return accessibleContext;
    }
    static void privacy(boolean locked){
        protectedSession=locked;
        for(MediaCard card:java.util.List.copyOf(live)){
            card.resetThumb();card.current=null;card.pendingRefresh=card.busy;
            card.getAccessibleContext().setAccessibleName(Ui.t("Müzik"));
            card.nextPoll=0;card.ticker.stop();
            if(!locked&&card.worker!=null&&card.isShowing()){card.request("0");card.ticker.start();}
            card.repaint();
        }
    }
    private final boolean catalogPreview;
    public static JComponent create(Properties data,Runnable changed,boolean preview) {
        return new MediaCard(preview,Worker::new);
    }
    public static void dispose(JComponent card) {
        if (card instanceof MediaCard m) {live.remove(m);m.disposed=true;m.disconnect();}
    }
    MediaCard(boolean preview,java.util.function.Supplier<Channel> connect) {
        catalogPreview=preview;connector=connect;
        setOpaque(false);setPreferredSize(WidgetSize.WIDE.size());
        ticker=new Timer(500,e->{
            if (!busy && !scrubbing && System.nanoTime()>=nextPoll) request("0");
            boolean rolling=current!=null && current.playing();
            // Display cadence is independent of the media service poll deadline.
            int interval=rolling&&!Ink.reduced?(Ink.active(this)?16:50):500;
            if(((Timer)e.getSource()).getDelay()!=interval)((Timer)e.getSource()).setDelay(interval);
            if(rolling)repaint();
        });
        if (preview) return;
        setFocusable(true);
        for(String key:new String[]{"SPACE","ENTER"})
            registerKeyboardAction(e->perform(worker==null?5:2),KeyStroke.getKeyStroke(key),WHEN_FOCUSED);
        Runnable caption=()->{
            if(!disposed&&current==null)getAccessibleContext().setAccessibleName(Ui.t("Müzik"));
        };
        Ui.on(this,caption);caption.run();live.add(this);
        // A monitor fallback or the file-access action can hide a connected
        // card. Keep its channel but suspend polling until the window returns.
        addHierarchyListener(e->{
            if ((e.getChangeFlags()&HierarchyEvent.SHOWING_CHANGED)==0) return;
            if (!disposed && !protectedSession && worker!=null && isShowing()) ticker.start();
            else {
                ticker.stop();
                if (scrubbing) resetThumb();
            }
        });
        setToolTipText("");
        MouseAdapter mouse=new MouseAdapter(){
            @Override public void mousePressed(MouseEvent e) {
                if (!SwingUtilities.isLeftMouseButton(e) || disposed) return;
                pressed=command(e.getX(),e.getY());barPress=pressed==4;repaint();
                if (!barPress || !current.enabled(4)) return;
                scrubbing=true;
                queuedSeek=false;
                thumb=fraction(e.getX());
                repaint();
            }
            @Override public void mouseDragged(MouseEvent e) {
                if (!scrubbing) return;
                thumb=fraction(e.getX());
                repaint();
            }
            @Override public void mouseReleased(MouseEvent e) {
                if(pressed!=-1){pressed=-1;repaint();}
                if (!scrubbing || !SwingUtilities.isLeftMouseButton(e)) return;
                scrubbing=false;
                thumb=fraction(e.getX());
                // Send one seek on release, even if a poll was already running.
                if (busy) queuedSeek=true;
                else request("4 "+thumb);
                repaint();
            }
            @Override public void mouseMoved(MouseEvent e) {
                int k=command(e.getX(),e.getY());
                boolean available=k>=5||current!=null&&current.enabled(k);
                setCursor(Cursor.getPredefinedCursor(available?Cursor.HAND_CURSOR:Cursor.DEFAULT_CURSOR));
            }
            @Override public void mouseClicked(MouseEvent e) {
                if (!SwingUtilities.isLeftMouseButton(e) || e.getClickCount()!=1 || e.isConsumed() || disposed
                        || e.isControlDown() || e.isShiftDown() || barPress) return;
                requestFocusInWindow();perform(command(e.getX(),e.getY()));
            }
        };
        addMouseListener(mouse);
        addMouseMotionListener(mouse);
    }
    @Override public boolean tracksDrag(Point local) {
        return current!=null&&action(local.x,local.y)==4;
    }
    @Override public boolean tracksPress(Point local){
        return command(local.x,local.y)!=0;
    }
    boolean cancelScrub() {
        if (!scrubbing && !queuedSeek) return false;
        resetThumb();
        repaint();
        return true;
    }
    private void resetThumb() {
        scrubbing=false;
        queuedSeek=false;
        thumb=-1;
    }
    private static boolean sameTimeline(Snapshot earlier, Snapshot updated) {
        return earlier!=null && updated!=null && updated.enabled(4) && earlier.length()==updated.length()
                && earlier.generation()==updated.generation() && earlier.title().equals(updated.title()) && earlier.artist().equals(updated.artist());
    }
    static int action(int x,int y) {
        if (x<LEFT-5 || x>LEFT+SPAN+7) return 0;
        if (y>=70 && y<=99) return 4;
        if (y<104 || y>149) return 0;
        int middle=LEFT+SPAN/2;
        return x<middle-26 ? 1:x<=middle+26 ? 2:3;
    }
    /** The column of the title, the timeline and the buttons. */
    static final int LEFT=150,SPAN=152;
    static int fraction(int x) {return (int)Math.round(Math.max(0,Math.min(1,(x-LEFT)/(double)SPAN))*1_000_000);}
    @Override public String getToolTipText(MouseEvent e) {
        if (worker==null) return Ui.t("Windows medya oturumuna bağlan");
        if (e.getX()>=278 && e.getY()<=42) return Ui.t("Bağlantıyı kes");
        int a=action(e.getX(),e.getY());
        if (a==0 || current==null) return Ui.t("Windows medya oturumu");
        if (!current.enabled(a)) return Ui.t("Oynatıcı bu işlemi desteklemiyor");
        return switch(a) {case 1->Ui.t("Önceki");case 2->Ui.t("Oynat / duraklat");case 3->Ui.t("Sonraki");default->Ui.t("Tıkla veya sürükleyerek konumu seç");};
    }
    private void disconnect() {
        ticker.stop();
        resetThumb();
        setCursor(Cursor.getDefaultCursor());
        if (worker!=null) worker.close();
        worker=null;busy=false;pendingRefresh=false;current=null;getAccessibleContext().setAccessibleName(Ui.t("Müzik"));repaint();
    }
    static Snapshot checked(Channel channel,String command,Snapshot expected)throws IOException{
        if(command.equals("0"))return channel.query(command,expected);
        // A player or track may change during a drag or during a queued seek.
        // Match the worker's opaque playback generation, not just the text.
        Snapshot latest=channel.query("0",expected);
        int action=command.charAt(0)-'0';
        if(expected==null||latest==null||!latest.enabled(action)||latest.generation()!=expected.generation()
                ||!latest.title().equals(expected.title())||!latest.artist().equals(expected.artist())
                ||(action==4&&!sameTimeline(expected,latest)))return latest;
        return channel.query(command,latest);
    }
    private void request(String command) {
        if (protectedSession || disposed || busy || worker==null) return;
        Channel active=worker;
        Snapshot prior=current;
        busy=true;repaint();
        new SwingWorker<Snapshot,Void>() {
            protected Snapshot doInBackground() throws IOException {return checked(active,command,prior);}
            protected void done() {
                if (active!=worker || disposed) return;
                if(pendingRefresh||protectedSession){
                    pendingRefresh=false;busy=false;
                    if(!protectedSession&&isShowing())request("0");
                    return;
                }
                try {
                    current=get();
                    updated=System.nanoTime();
                    nextPoll=updated+TimeUnit.MILLISECONDS.toNanos(!command.equals("0")?450:current==null?5500:3000);
                    busy=false;
                    getAccessibleContext().setAccessibleName(current==null?Ui.t("Parça yok"):current.title+" · "+current.artist);
                    if (!sameTimeline(prior,current)||!current.accepted()) resetThumb();
                    else if (queuedSeek) {
                        queuedSeek=false;
                        request("4 "+thumb);
                    } else if (!scrubbing) thumb=-1;
                    repaint();
                } catch (Exception error) {failed=true;disconnect();}
            }
        }.execute();
    }

    private static final Color WHITE=new Color(247,249,255),SOFT=new Color(197,209,235);
    static void label(Graphics2D g,String text,int x,int y,int width,int size,Color color) {
        g.setColor(color);g.setFont(CardStyle.font(size<15?Font.PLAIN:Font.BOLD,size));
        FontMetrics metrics=g.getFontMetrics();
        g.drawString(CardStyle.fit(metrics,text,width),x,y);
    }
    /** What is left in whole seconds, so that it makes the whole song with the time that has been played. */
    static long remaining(long position,long length) {return Math.max(0,length/1000-position/1000)*1000;}
    static String mmss(long ms) {long s=ms/1000;return s/60+":"+(s%60<10?"0":"")+s%60;}
    @Override protected void paintComponent(Graphics graphics) {
        Graphics2D g=(Graphics2D)graphics.create();
        try {
            Cards.quality(g);
            if(isFocusOwner()){
                g.setColor(CardStyle.CYAN);g.setStroke(new BasicStroke(2));g.drawRoundRect(5,5,309,157,60,60);
            }
            Shape old=g.getClip();
            boolean ink=Ink.active(this);
            Snapshot shown=current;
            if(catalogPreview)shown=new Snapshot("Sunlit","Mira West",61000,180000,true,true,true,true,false,true,null,1);
            if(ink) {
                double position=shown==null?0:shown.position;
                if(!catalogPreview&&shown!=null&&shown.playing){
                    position+=Math.max(0,(System.nanoTime()-updated)/1_000_000);
                    if(shown.length>0)position=Math.min(shown.length,position);
                }
                var record=(Graphics2D)g.create();record.translate(0,-4);
                Ink.vinyl(record,shown==null?null:shown.art,Ink.reduced&&!catalogPreview?0:(position+(catalogPreview&&!Ink.reduced?Ink.demoTime(this):0))*Math.PI/7200);record.dispose();
            } else {
            g.clip(new RoundRectangle2D.Double(15,23,122,122,26,26));
            if (current!=null && current.art!=null) {
                int w=current.art.getWidth(),h=current.art.getHeight(),n=Math.min(w,h);
                g.drawImage(current.art,15,23,137,145,(w-n)/2,(h-n)/2,(w+n)/2,(h+n)/2,null);
            } else if(catalogPreview){
                var cover=(Graphics2D)g.create(15,23,122,122);
                ToolWork.landscape(cover,122,122);cover.dispose();
            } else {
                g.setPaint(new GradientPaint(16,24,new Color(62,66,156),115,146,new Color(159,76,174)));
                g.fillRect(15,23,122,122);
                g.setColor(new Color(255,255,255,206));
                for(int i=0;i<7;i++) {
                    int h=new int[]{20,47,33,70,48,28,14}[i];
                    g.fillRoundRect(37+12*i,84-h/2,6,h,6,6);
                }
            }
            g.setClip(old);
            }
            if (worker!=null) {
                g.setColor(SOFT);g.setStroke(new BasicStroke(1.4f,BasicStroke.CAP_ROUND,BasicStroke.JOIN_ROUND));
                g.draw(new Line2D.Double(292,21,300,29));g.draw(new Line2D.Double(292,29,300,21));
            }
            if (shown==null) {
                label(g,Ui.t("Müzik"),LEFT,46,130,20,WHITE);
                label(g,failed?Ui.t("Medya erişimi yok"):worker==null?Ui.t("Windows oynatıcısı"):busy?Ui.t("Bağlanıyor…"):Ui.t("Oynatıcı bekleniyor"),LEFT,71,SPAN+10,14,SOFT);
                if (worker==null) {
                    g.setColor(pressed==5?CardStyle.MINT.darker():CardStyle.MINT);g.fillRoundRect(LEFT-2,91,SPAN,37,28,28);
                    String action=Ui.t(failed?"Tekrar dene":"Bağlan");
                    int free=SPAN-g.getFontMetrics(CardStyle.font(Font.BOLD,15)).stringWidth(action);
                    label(g,action,LEFT-2+free/2,115,SPAN,15,CardStyle.ON);
                } else label(g,Ui.t("Oynatıcıda medya başlat."),LEFT,114,SPAN+10,12,SOFT);
                return;
            }
            Snapshot s=shown;
            if(catalogPreview)g.translate(0,17);
            label(g,s.title.isBlank()?Ui.t("Windows medya"):s.title,LEFT,40,130,17,WHITE);
            label(g,s.artist,LEFT,62,SPAN,13,SOFT);
            long elapsed=s.playing&&!catalogPreview?Math.max(0,(System.nanoTime()-updated)/1_000_000):0;
            long pos=thumb>=0?Math.round(s.length*(thumb/1000000.0)):Math.min(s.length,s.position+elapsed);
            double progress=s.length==0?0:(double)SPAN*pos/s.length;
            int height=scrubbing?7:5,top=scrubbing?78:79;
            if(s.length>0){
            if(ink){
                for(int j=0;j<SPAN/4;j++){
                    int a=(int)(3+13*Math.abs(Math.sin(1.53*j)*Math.cos(.17*j)));
                    g.setColor(j*4<progress?new Color(0xff715d):new Color(0x55565a));
                    g.fillRoundRect(LEFT+4*j,81-a/2,3,a,3,3);
                }
            }else{
            g.setColor(new Color(255,255,255,66));g.fillRoundRect(LEFT,top,SPAN,height,height,height);
            g.setColor(scrubbing?new Color(137,213,255):WHITE);g.fill(new RoundRectangle2D.Double(LEFT,top,progress,height,height,height));
            }
            int radius=scrubbing?6:4;
            g.setColor(scrubbing?new Color(0x89d5ff):WHITE);
            if(s.enabled(4)&&!catalogPreview)g.fill(new Ellipse2D.Double(LEFT+progress-radius,81-radius,radius*2+1,radius*2+1));
                label(g,mmss(pos),LEFT,101,70,12,SOFT);
                String remaining="−"+mmss(remaining(pos,s.length));
                int start=LEFT+SPAN-g.getFontMetrics(CardStyle.font(Font.PLAIN,12)).stringWidth(remaining);
                label(g,remaining,start,101,80,12,SOFT);
            }
            if(catalogPreview)return;
            for (int a=1;a<=3;a++) {
                int x=LEFT+SPAN/2+(a-2)*52;
                if(pressed==a&&s.enabled(a)){g.setColor(CardStyle.TRACK);g.fillOval(x-23,103,46,46);}
                g.setColor(s.enabled(a)&&!busy?WHITE:new Color(255,255,255,85));
                if(a==2 && s.enabled(a) && !busy){
                    g.setColor(ink?new Color(0xff715d):CardStyle.FG);g.fillOval(x-20,106,40,40);g.setColor(Ink.black);
                }
                if (a==2 && s.playing) {
                    g.fillRoundRect(x-9,115,6,22,4,4);g.fillRoundRect(x+3,115,6,22,4,4);
                } else {
                    int d=a==1?-1:1;
                    g.fillPolygon(new int[]{x-7*d,x-7*d,x+9*d},new int[]{116,136,126},3);
                    if (a!=2) g.fillRoundRect(x+10*d-2,116,4,20,3,3);
                }
            }
            if (!s.accepted) label(g,Ui.t("Komut uygulanamadı"),LEFT,159,SPAN,12,new Color(255,199,126));
        } finally {g.dispose();}
    }
}
