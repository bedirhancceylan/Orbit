package orbit;

import java.io.*;
import java.nio.file.*;
import java.util.*;

import static orbit.ReleaseInfo.*;

/** Read-only, including for records from a previous or newer Orbit. */
final class UpdateGuard {
    private UpdateGuard(){}
    /** Counters keep their start and their paused time in the workspace, so they
     * go on after an update. Only a session that reports to a task has to end. */
    static boolean busy(Properties fields){
        for(String key:fields.stringPropertyNames())
            if(key.startsWith(TaskFocus.KEY)||key.equals("time.session"))return true;
        return false;
    }
    static boolean busy(Board board){
        for(var item:board.items)if(busy(item.content))return true;
        return false;
    }
    static Path home()throws IOException{
        String base=System.getenv("LOCALAPPDATA");
        require(base!=null&&!base.isBlank()&&Path.of(base).isAbsolute());
        return Path.of(base).resolve("Orbit");
    }
    static String saved(Path home,Properties expected)throws IOException{
        Path file=home.resolve("workspace.properties");
        UpdateLayout.regular(file);
        Properties disk=new Properties();
        try(var in=Files.newInputStream(file,LinkOption.NOFOLLOW_LINKS)){disk.loadFromXML(in);}
        require(expected.equals(disk));
        return digest(file);
    }
}
