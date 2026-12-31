package orbit;

import java.nio.file.*;
import java.util.*;
import javax.swing.*;
import static orbit.ToolsTest.*;

public final class TaskPositionTest {
    private static void remove(Path root,boolean ink,boolean duplicate,int at,int stage){
        long[] now={TaskFocusTest.START};
        TimeCards.initialize(root);
        var c=new Tools.Card("tasks",new Properties(),()->{},false);
        c.data.setProperty("item.size","3");
        for(int i=0;i<3;i++)c.data.setProperty("item."+i,"0"+(duplicate?"A":String.valueOf((char)('A'+i))));
        var list=new TaskList(c,()->now[0]);Ink.apply(c,ink);
        var focus=list.focus;
        try{
            list.draft.setText("Taslak");list.choose(1);
            list.subject.setText("Konu B");list.subject.select(1,4);
            if(stage!=0){list.start();now[0]+=2000;focus.observe();}
            if(stage==2)focus.pause();
            var id=focus.identity();var before=focus.stage();
            long worked=focus.worked();var remaining=focus.remaining();
            var removals=new ArrayList<JButton>();buttons(c,removals);
            removals.get(at).doClick(0);
            check(c.number("item.size",0)==2&&list.draft.getText().equals("Taslak"),"one deletion preserves draft");
            if(at==1){
                check(!focus.selected(0)&&!focus.selected(1),"removed row detached");
                if(stage==0)check(focus.stage()==TaskFocus.Stage.LIST,"deleted draft closed");
                else check(focus.worked()==worked&&id.equals(focus.identity()),"active timer retained");
                return;
            }
            check(focus.selected(at==0?0:1),"selected index");
            check(focus.stage()==before&&id.equals(focus.identity()),"identity");
            check(focus.worked()==worked&&focus.remaining()==remaining,"exact time");
            check(list.subject.getText().equals("Konu B"),"subject preserved");
            if(stage==0)list.start();
            if(stage==2)focus.resume();
            now[0]+=1000;focus.observe();focus.pause();
            var rows=TimeCards.history().endingAfter(TaskFocusTest.START-1);
            check(!rows.isEmpty()&&rows.stream().allMatch(e->e.topic().equals("Konu B")),"topic in saved intervals");
            check(TimeCards.history().recorded(focus.identity())==worked+1000,"no duplicate interval");
        }finally{c.dispose();}
    }
    private static void buttons(java.awt.Container root,List<JButton> out){
        for(var child:root.getComponents()){
            if(child instanceof JButton b&&b.getText().equals("×")&&
                    Ui.t("Listeden kaldır").equals(b.getAccessibleContext().getAccessibleName()))out.add(b);
            if(child instanceof java.awt.Container nested)buttons(nested,out);
        }
    }
    public static void main(String[] args)throws Exception{
        var root=Files.createTempDirectory("orbit-shift-");
        try{
            SwingUtilities.invokeAndWait(()->{
                for(boolean ink:new boolean[]{true,false})for(boolean duplicate:new boolean[]{false,true})
                    for(int index=0;index<3;index++)for(int stage=0;stage<3;stage++)
                        remove(root.resolve(ink+"-"+duplicate+"-"+index+"-"+stage),ink,duplicate,index,stage);
            });
        }finally{
            try(var stream=Files.walk(root)){for(var file:stream.sorted(Comparator.reverseOrder()).toList())Files.deleteIfExists(file);}
        }
        System.out.println("Focus selection · 36 cases, before/current/after, unique and same names, both faces, draft/running/paused passed");
    }
}
