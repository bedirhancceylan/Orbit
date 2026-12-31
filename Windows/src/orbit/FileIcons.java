package orbit;

import java.awt.EventQueue;
import java.io.File;
import java.util.*;
import java.util.List;
import java.util.concurrent.*;
import java.util.function.Predicate;
import javax.swing.*;
import javax.swing.filechooser.FileSystemView;

/** The pictures that Windows itself shows for files, folders and apps, and what is no longer in
 * its place. A slow drive never holds up the card and a long list is drawn again a few times only. */
final class FileIcons {
    private static final int BATCH=50;
    // Threads of its own, because a drive that does not answer would hold up music, weather and all other work.
    private static final ThreadPoolExecutor LISTS=new ThreadPoolExecutor(2,2,10,TimeUnit.SECONDS,new LinkedBlockingQueue<>(),FileIcons::thread);
    static {LISTS.allowCoreThreadTimeOut(true);}
    private static Thread thread(Runnable work){var t=new Thread(work,"Orbit files");t.setDaemon(true);return t;}
    /** Replaced only by a test. */
    static Predicate<File> there=File::exists;
    private final Map<String,Icon> icons=new HashMap<>();
    private final Set<String> gone=new HashSet<>(),asked=new HashSet<>();
    private final Tools.Card card;
    private final javax.swing.Timer draw;
    /** Changed only repaints what the rows say. It leaves messages, rows and the keyboard where they are. */
    FileIcons(Tools.Card card,Runnable changed){
        this.card=card;draw=new javax.swing.Timer(40,e->{if(!card.closed())changed.run();});draw.setRepeats(false);
    }
    Icon of(String path){return icons.get(path);}
    boolean gone(String path){return gone.contains(path);}
    void look(Collection<String> paths){
        if(card.preview)return;
        var fresh=new ArrayList<String>();for(String path:paths)if(asked.add(path))fresh.add(path);
        for(int i=0;i<fresh.size();i+=BATCH){
            var part=List.copyOf(fresh.subList(i,Math.min(fresh.size(),i+BATCH)));LISTS.execute(()->read(part,null));
        }
    }
    /** Looks once more, because a drive may be back or a file may have moved just now. Somebody
     * waits for the answer, so it does not stand in line behind a long list. */
    void again(Collection<String> paths,Runnable then){
        if(paths.isEmpty())return;
        asked.addAll(paths);var part=List.copyOf(paths);thread(()->read(part,then)).start();
    }
    private void read(List<String> paths,Runnable then){
        for(String path:paths){
            if(card.closed())return;
            var file=new File(path);boolean here=there.test(file);Icon icon=null;
            try{if(here)icon=FileSystemView.getFileSystemView().getSystemIcon(file,24,24);}
            catch(RuntimeException unreadable){/* The plain sign stays. */}
            var picture=icon;EventQueue.invokeLater(()->found(path,here,picture));
        }
        if(then!=null)EventQueue.invokeLater(()->{if(!card.closed())then.run();});
    }
    private void found(String path,boolean here,Icon icon){
        if(card.closed())return;
        boolean news=icon!=null&&icons.put(path,icon)==null;
        news|=here?gone.remove(path):gone.add(path);
        if(news&&!draw.isRunning())draw.start();
    }
}
