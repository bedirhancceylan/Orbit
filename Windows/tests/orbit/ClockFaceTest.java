package orbit;
import java.time.*;
import java.util.*;
import javax.swing.*;

/** W01, 02, 07, 08, 13–20. Local clock fixtures only. */
public final class ClockFaceTest{
    private static void check(boolean ok){if(!ok)throw new AssertionError();}
    private static void ui(){
        var calendar=Tools.create("calendar",new Properties(),()->{},false);
        var layout=(java.awt.BorderLayout)calendar.getLayout();
        var grid=(JPanel)layout.getLayoutComponent(java.awt.BorderLayout.CENTER);
        var below=(JLabel)layout.getLayoutComponent(java.awt.BorderLayout.SOUTH);
        var day=java.time.format.DateTimeFormatter.ofPattern("d MMMM EEEE",Tools.tr);
        var first=LocalDate.now().withDayOfMonth(1);
        var last=first.plusDays(42-first.getDayOfWeek().getValue());
        ((JButton)((JPanel)grid.getComponent(48)).getComponent(0)).doClick(0);
        check(below.getText().equals(day.format(last)));
        ToolsTest.find(calendar,JButton.class,"Bugün").doClick(0);
        check(below.getText().equals(day.format(LocalDate.now())));Tools.dispose(calendar);
    }
    public static void main(String[] args)throws Exception{
        var zone=ZoneId.of("Europe/Istanbul");
        var date=LocalDate.of(2026,12,29);
        long now=date.atTime(23,50).atZone(zone).toInstant().toEpochMilli();
        var p=new Properties();var m=new TimeModel("pomodoro",p,new TimeHistory(null));m.toggle(now);
        check(TimeEditor.endHint(m,1500000,now,zone).equals("Biter yarın 00:15"));
        m.toggle(now+5*60000);
        check(TimeEditor.endHint(m,1800000,now+15*60000,zone).equals("Şimdi başlarsa 00:30"));
        check(TimeEditor.endHint(m,1800000,now+15*60000,ZoneOffset.UTC).equals("Şimdi başlarsa 21:30"));
        check(!m.running()&&m.value(now+30*60000)==1200000);
        for(int minute=0;minute<1440;minute++){
            LocalTime time=LocalTime.ofSecondOfDay(minute*60L);
            check(Ui.clock(time).equals(String.format(Locale.ROOT,"%02d:%02d",minute/60,minute%60)));
            check(!ToolTime.words(time.getHour()).isEmpty()&&!ToolTime.words(time.getMinute()).isEmpty());
        }
        check(ToolTime.words(0).equals("sıfır")&&ToolTime.words(22).toUpperCase(Tools.tr).equals("YİRMİ İKİ"));
        SwingUtilities.invokeAndWait(ClockFaceTest::ui);
        System.out.println("Clock faces · 1,440 local minutes, overnight editing, paused estimate, zone and adjacent month passed");
    }
}
