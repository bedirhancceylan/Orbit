package orbit;

import java.time.*;
import java.util.*;
import javax.swing.SwingUtilities;

public final class RateDateTest {
    private static final String FEED="<Cube time='2026-12-25'><Cube currency='TRY' rate='40'/>"+
        "<Cube currency='USD' rate='1'/><Cube currency='GBP' rate='.75'/></Cube>";
    public static void main(String[] args)throws Exception{
        var friday=ToolOnline.rates(FEED);
        long sunday=LocalDate.of(2026,12,27).atTime(14,55).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli();
        var data=new Properties();
        SwingUtilities.invokeAndWait(()->{
            var c=new Tools.Card("rates",data,()->{},false);
            ToolOnline.saveRates(c,friday,sunday);
            if(!ToolOnline.rateDate(data.getProperty("date")).equals("25.12.2026")||
                !ToolOnline.received(data.getProperty("received")).contains("27.12 14:55"))throw new AssertionError("dates");
            var before=new Properties();before.putAll(data);
            for(String broken:List.of(FEED.replace("GBP","JPY"),FEED.replace("rate='.75'","rate='0'"),
                    FEED.replace("</Cube>","<Cube currency='GBP' rate='8'/></Cube>"))){
                try{ToolOnline.saveRates(c,ToolOnline.rates(broken),sunday+60000);throw new AssertionError("invalid feed");}
                catch(Exception invalid){}
            }
            if(!data.equals(before))throw new AssertionError("preserve previous rates and time");
            c.dispose();
        });
        System.out.println("Exchange rates · effective date and retrieval time stay separate, partial or duplicate feed preserves both");
    }
}
