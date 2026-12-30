package orbit;

import java.time.*;
import javax.swing.*;

/** Catalogue examples. The gallery, the detail view and the drag image all
 * mount the card that lands on the desktop, with fixed local values and no
 * account, device or file access. Only the scale differs. */
final class Example {
    static final ZonedDateTime NOW=ZonedDateTime.of(LocalDateTime.of(2026,12,29,14,5,20),ZoneId.of("Europe/Istanbul"));
    private Example(){}
    static Cards.Surface surface(String key){return Cards.sample(key);}
    // Only these cards move on the desktop as well. The rest stay still.
    static boolean moves(String key){
        return switch(key){
            case "ink.pomodoro","ink.music","word","weather","digital","cube","stars","water"->true;
            default->false;
        };
    }
    static void motion(JComponent sample,String key,double amount){
        long time=!Ink.reduced&&moves(key)?(long)(amount*480):0L;
        if(Ink.demoTime(sample)!=time)sample.putClientProperty("ink.demo",time);
    }
}
