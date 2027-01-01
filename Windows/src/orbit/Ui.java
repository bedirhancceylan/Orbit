package orbit;

import java.awt.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.time.*;
import java.time.chrono.IsoChronology;
import java.time.format.*;
import java.time.temporal.*;
import java.util.*;
import java.util.List;
import java.util.concurrent.TimeUnit;
import javax.swing.*;

/** Orbit-owned display labels and formats only. No changes to the VM's default
 * locale, user input, transferable text or the keys in the workspace. */
final class Ui {
    private Ui() {}
    enum Mode { SYSTEM,TR,EN }
    static final Locale TR=Locale.forLanguageTag("tr-TR");
    record SystemChoice(List<Locale> preferred,Locale display,Locale region,boolean amPm,
                        DayOfWeek first,boolean reduce) {}
    record Profile(Locale words,Locale format,boolean amPm,DayOfWeek first) {}
    private static SystemChoice system=fallback();
    private static volatile Profile profile=resolve(Mode.TR,system);
    private static final Set<JComponent> components=Collections.newSetFromMap(new WeakHashMap<>());
    private static final String ON_CHANGE="orbit.relabel";
    private static boolean twelve(Locale locale){
        String time=DateTimeFormatterBuilder.getLocalizedDateTimePattern(null,FormatStyle.SHORT,IsoChronology.INSTANCE,locale);
        return time.contains("h")||time.contains("K");
    }
    static SystemChoice fallback(){
        Locale format=Locale.getDefault(Locale.Category.FORMAT);
        return new SystemChoice(List.of(),Locale.getDefault(Locale.Category.DISPLAY),format,twelve(format),
            WeekFields.of(format).getFirstDayOfWeek(),false);
    }
    static Profile resolve(Mode mode,SystemChoice system){
        Locale region=system.region;
        if(mode!=Mode.SYSTEM){
            Locale locale=mode==Mode.TR?TR:region.getLanguage().equals("en")?region:Locale.US;
            return new Profile(mode==Mode.TR?TR:Locale.ENGLISH,locale,twelve(locale),WeekFields.of(locale).getFirstDayOfWeek());
        }
        var order=system.preferred.isEmpty()?List.of(system.display):system.preferred;
        Locale labels=Locale.ENGLISH;
        for(Locale locale:order){
            if(locale.getLanguage().equals("tr")){labels=TR;break;}
            if(locale.getLanguage().equals("en"))break;
        }
        return new Profile(labels,region,system.amPm,system.first);
    }
    // Query only local UI options at application startup. Restricted sessions
    // can use the DISPLAY and FORMAT locales supplied by the Java runtime.
    static void detect(){
        if(GraphicsEnvironment.isHeadless()||!System.getProperty("os.name","").startsWith("Windows"))return;
        Process p=null;
        try{
            Path root=Path.of(System.getenv("SystemRoot"));
            if(!root.isAbsolute())return;
            var exe=root.resolve("System32/WindowsPowerShell/v1.0/powershell.exe");
            String script="""
                $ErrorActionPreference='Stop'
                $fmt=[Globalization.CultureInfo]::CurrentCulture.DateTimeFormat
                $tags=try{(Get-WinUserLanguageList).LanguageTag -join ','}catch{''}
                $reduced=try{Add-Type -AssemblyName PresentationFramework; ![System.Windows.SystemParameters]::ClientAreaAnimation}catch{$false}
                [Console]::Write("$tags|$($fmt.ShortTimePattern.Contains('t'))|$([int]$fmt.FirstDayOfWeek)|$reduced")
                """;
            p=new ProcessBuilder(exe.toString(),"-NoLogo","-NoProfile","-NonInteractive","-WindowStyle","Hidden",
                "-Command",script).redirectError(ProcessBuilder.Redirect.DISCARD).start();
            p.getOutputStream().close();
            if(!p.waitFor(1500,TimeUnit.MILLISECONDS)||p.exitValue()!=0)return;
            String info=new String(p.getInputStream().readNBytes(2048),StandardCharsets.US_ASCII);
            system=options(info,system);
        }catch(Exception e){if(e instanceof InterruptedException)Thread.currentThread().interrupt();}
        finally{if(p!=null&&p.isAlive())p.destroyForcibly();}
    }
    static SystemChoice options(String raw,SystemChoice original){
        String[] parts=raw.strip().split("\\|",-1);
        if(parts.length!=4||!parts[1].matches("(?i)true|false")||!parts[2].matches("[0-6]")||
                !parts[3].matches("(?i)true|false"))return original;
        List<Locale> labels=Arrays.stream(parts[0].split(",")).map(Locale::forLanguageTag)
            .filter(l->!l.getLanguage().isBlank()).toList();
        int day=Integer.parseInt(parts[2]);
        return new SystemChoice(labels,original.display,original.region,Boolean.parseBoolean(parts[1]),
            DayOfWeek.of(day==0?7:day),Boolean.parseBoolean(parts[3]));
    }
    /** Java asks Windows for the time zone once. Whoever travels would see the old time until the next start. */
    static boolean zone(){
        var before=TimeZone.getDefault();
        System.clearProperty("user.timezone");TimeZone.setDefault(null);
        var now=TimeZone.getDefault();
        if(now.hasSameRules(before)&&now.getID().equals(before.getID()))return false;
        if(Tools.time.equals(Clock.system(before.toZoneId())))Tools.time=Clock.systemDefaultZone();
        apply(profile);return true;
    }
    static boolean reduced(){return system.reduce;}
    static String option(Mode m){
        if(m==Mode.SYSTEM)return t("Sistem")+" ("+option(resolve(m,system).words==TR?Mode.TR:Mode.EN)+")";
        return m==Mode.TR?"Türkçe":"English";
    }
    static Locale format(){return profile.format;}
    static Locale words(){return profile.words;}
    static boolean en(){return words()==Locale.ENGLISH;}
    static boolean amPm(){return profile.amPm;}
    static DayOfWeek first(){return profile.first;}
    static void activate(Mode mode){apply(resolve(mode,system));}
    static void apply(Profile next){
        if(!SwingUtilities.isEventDispatchThread())throw new IllegalStateException("Event dispatch thread");
        profile=next;CardStyle.tips();
        UIManager.put("OptionPane.okButtonText",t("Tamam"));
        UIManager.put("OptionPane.cancelButtonText",t("Vazgeç"));
        UIManager.put("OptionPane.yesButtonText",t("Evet"));
        UIManager.put("OptionPane.noButtonText",t("Hayır"));
        MenuSelectionManager.defaultManager().clearSelectedPath();
        for(JComponent component:List.copyOf(components)){
            if(component instanceof Tools.Card c&&c.closed())continue;
            if(component.getClientProperty(ON_CHANGE) instanceof Runnable task)task.run();
        }
        for(Window w:Window.getWindows())if(w.isDisplayable()){w.validate();w.repaint();}
    }
    // Listeners live on their owners. Keeping only weak references here lets
    // a closed popover or removed preview and all its controls go together.
    static void on(JComponent owner,Runnable update){
        if(owner.getClientProperty(ON_CHANGE) instanceof Runnable previous)
            owner.putClientProperty(ON_CHANGE,(Runnable)()->{previous.run();update.run();});
        else owner.putClientProperty(ON_CHANGE,update);
        components.add(owner);
    }
    static void bind(JComponent control,String key){
        if(key==null||key.isBlank()||!Strings.EN.containsKey(trim(key)))return;
        String[] shown={key};
        Runnable set=()->{
            if(control instanceof JLabel l&&Objects.equals(l.getText(),shown[0]))l.setText(shown[0]=t(key));
            if(control instanceof AbstractButton b&&Objects.equals(b.getText(),shown[0]))b.setText(shown[0]=t(key));
        };
        set.run();on(control,set);
    }
    static void tip(JComponent owner,String label){
        Runnable set=()->{owner.setToolTipText(t(label));owner.getAccessibleContext().setAccessibleName(t(label));};
        set.run();on(owner,set);
    }
    private static String trim(String key){
        key=key.strip();return key.contains("  ")?key.replaceAll(" +"," "):key;
    }
    static String english(String key){
        String normalized=trim(key);
        String translated=Strings.EN.get(normalized);
        if(translated==null)return key;
        return key.substring(0,key.length()-key.stripLeading().length())+translated+key.substring(key.stripTrailing().length());
    }
    static void accessible(JComponent component,String name){
        Runnable update=()->component.getAccessibleContext().setAccessibleName(t(name));
        on(component,update);update.run();
    }
    static String t(String key){return !en()||key==null?key:english(key);}
    static String percent(String value){return format().getLanguage().equals("tr")?"%"+value:value+"%";}
    static String percent(long value){return percent(Long.toString(value));}
    static DateTimeFormatter pattern(String p){return DateTimeFormatter.ofPattern(p,words());}
    static boolean monthFirst(){
        String s=DateTimeFormatterBuilder.getLocalizedDateTimePattern(FormatStyle.SHORT,null,IsoChronology.INSTANCE,format());
        return s.indexOf('M')<s.indexOf('d');
    }
    static String date(TemporalAccessor d){return pattern(monthFirst()?"EEEE, MMMM d":"d MMMM EEEE").format(d);}
    static String shortDate(TemporalAccessor d){return pattern(monthFirst()?"EEE, MMM d":"d MMM EEE").format(d);}
    static String monthDay(TemporalAccessor d){return pattern(monthFirst()?"MMM d":"d MMM").format(d);}
    static String clock(TemporalAccessor t){return pattern(amPm()?"h:mm a":"HH:mm").format(t);}
    static DateTimeFormatter input(boolean seconds){
        String order=DateTimeFormatterBuilder.getLocalizedDateTimePattern(FormatStyle.SHORT,null,IsoChronology.INSTANCE,format());
        String date=order.indexOf('y')<order.indexOf('d')?"uuuu-MM-dd":monthFirst()?"MM/dd/uuuu":
            order.contains("/")?"dd/MM/uuuu":"dd.MM.uuuu";
        return new DateTimeFormatterBuilder().parseCaseInsensitive().appendPattern(date+(amPm()?" h:mm":" HH:mm")+
            (seconds?":ss":"")+(amPm()?" a":"")).toFormatter(words()).withResolverStyle(ResolverStyle.STRICT);
    }
    static String[] weekdays(){
        String[] days=en()?new String[]{"Mo","Tu","We","Th","Fr","Sa","Su"}:new String[]{"Pt","Sa","Ça","Pe","Cu","Ct","Pa"};
        var sorted=new String[7];
        for(int n=0;n<7;n++)sorted[n]=days[(n+first().getValue()-1)%7];
        return sorted;
    }
}
