package orbit;

import java.io.File;
import java.util.*;
import java.util.List;
import javax.swing.*;
import javax.swing.filechooser.FileSystemView;

/** The pictures that Windows itself shows for files, folders and apps, and what is no longer in
 * its place. A slow drive never holds up the card and a long list is drawn again a few times only. */
final class FileIcons {
    private static final int BATCH=50;
    private record Found(String path,boolean there,Icon icon){}
    private final Map<String,Icon> icons=new HashMap<>();
    private final Set<String> gone=new HashSet<>(),asked=new HashSet<>();
    private final Tools.Card card;
    private final Runnable changed;
    FileIcons(Tools.Card card,Runnable changed){this.card=card;this.changed=changed;}
    Icon of(String path){return icons.get(path);}
    boolean gone(String path){return gone.contains(path);}
    void look(Collection<String> paths){
        if(card.preview)return;
        var fresh=new ArrayList<String>();for(String path:paths)if(asked.add(path))fresh.add(path);
        for(int i=0;i<fresh.size();i+=BATCH)read(List.copyOf(fresh.subList(i,Math.min(fresh.size(),i+BATCH))),null);
    }
    /** Looks once more, because a drive may be back or a file may have moved just now. */
    void again(String path,Runnable then){asked.add(path);read(List.of(path),then);}
    private void read(List<String> paths,Runnable then){
        new SwingWorker<List<Found>,Void>(){
            protected List<Found> doInBackground(){
                var found=new ArrayList<Found>();
                for(String path:paths){
                    var file=new File(path);boolean there=file.exists();Icon icon=null;
                    try{if(there)icon=FileSystemView.getFileSystemView().getSystemIcon(file,24,24);}
                    catch(RuntimeException unreadable){/* The plain sign stays. */}
                    found.add(new Found(path,there,icon));
                }
                return found;
            }
            protected void done(){
                if(card.closed())return;
                boolean news=false;
                try{
                    for(var one:get()){
                        if(one.icon!=null)news|=icons.put(one.path,one.icon)==null;
                        news|=one.there?gone.remove(one.path):gone.add(one.path);
                    }
                }catch(Exception stopped){return;}
                if(news)changed.run();
                if(then!=null)then.run();
            }
        }.execute();
    }
}
