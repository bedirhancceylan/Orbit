package orbit;

import javax.sound.sampled.*;
import javax.swing.SwingUtilities;
import java.awt.Toolkit;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Locally synthesized alert tones. No audio files, system volume changes or downloads. */
final class TimeChime {
    private static final int RATE=22050;
    static final String[] NAMES={"Cam","Yumuşak","Dijital","Çan","Sessiz"};
    static final String[] DURATIONS={"Bir kez","10 saniye","30 saniye","Durdurana kadar"};
    private static final ExecutorService AUDIO=Executors.newCachedThreadPool(r -> {
        Thread worker=new Thread(r,"Orbit Chime");worker.setDaemon(true);return worker;
    });
    private volatile long revision;
    private volatile boolean active;
    private volatile boolean unavailable;

    static byte[] tone(int voice) {
        byte[] pcm=new byte[RATE*2];
        double hz=switch (voice) {case 1->440;case 2->1040;case 3->660;default->875;};
        for (int i=0;i<RATE;i++) {
            double t=(double)i/RATE;
            double x=voice==2 && t>0.21 ? t-0.21:t;
            double length=voice==2 ? 0.125:0.88;
            if (x>=length) continue;
            double a=2*Math.PI*hz*x;
            double wave=Math.sin(a);
            if (voice==0 || voice==3) wave+=0.38*Math.sin(a*(voice==0?2.72:1.58));
            double envelope=Math.min(1,x*100)*Math.min(1,(length-x)*45)*Math.exp(-(voice==2?2:4.8)*x);
            int sample=(int)(10000*wave*envelope);
            pcm[2*i]=(byte)sample;pcm[2*i+1]=(byte)(sample>>8);
        }
        return pcm;
    }

    boolean active() {return active;}
    boolean unavailable() {return unavailable;}
    void stop() {revision++;active=false;unavailable=false;}
    void play(int voice,int duration) {
        stop();
        if (voice<0 || voice>=NAMES.length-1) return;
        active=true;
        long id=revision;
        int repeat=switch (duration) {case 1->10;case 2->30;case 3->Integer.MAX_VALUE;default->1;};
        AUDIO.execute(()->{
            byte[] sound=tone(voice);
            AudioFormat format=new AudioFormat(RATE,16,1,true,false);
            try (SourceDataLine line=AudioSystem.getSourceDataLine(format)) {
                if (id!=revision) return;
                line.open(format,4096);
                line.start();
                for (int i=0;i<repeat && id==revision;i++) {
                    int pos=0;
                    while (pos<sound.length && id==revision) {
                        int n=line.write(sound,pos,Math.min(1024,sound.length-pos));
                        if (n<=0) break;
                        pos+=n;
                    }
                }
                if (id==revision) line.drain();
                else line.flush();
            } catch (LineUnavailableException | RuntimeException ex) {
                SwingUtilities.invokeLater(()->{
                    if (id==revision) { unavailable=true;Toolkit.getDefaultToolkit().beep(); }
                });
            } finally {
                SwingUtilities.invokeLater(()->{if (id==revision) active=false;});
            }
        });
    }
}
