package orbit;

import java.util.ArrayList;
import java.util.List;

/** The numbered entries of a card, "item.0" to "item.n", and the one that was taken away
 * last. It can come back to its old place until something else changes. */
final class Items {
    static final int MAX=500;
    private final Tools.Card card;
    private String gone;
    private int place;
    Items(Tools.Card card){this.card=card;}
    /** Every entry, also one that a filter hides. */
    List<String> all(){
        var all=new ArrayList<String>();for(int i=0;i<count();i++)if(!get(i).isEmpty())all.add(get(i));return all;
    }
    int count(){return Math.max(0,Math.min(MAX,card.number("item.size",0)));}
    String get(int i){return card.get("item."+i,"");}
    boolean full(){return count()>=MAX;}
    private void size(int n){card.put("item.size",Integer.toString(n));}
    void add(List<String> values){
        int n=count();for(String value:values)card.data.setProperty("item."+n++,value);
        gone=null;size(n);
    }
    void set(int i,String value){gone=null;card.put("item."+i,value);}
    boolean remove(int i){
        int n=count();
        if(card.preview||card.closed()||i<0||i>=n)return false;
        gone=get(i);place=i;
        for(int j=i;j<n-1;j++)card.data.setProperty("item."+j,get(j+1));
        card.data.remove("item."+(n-1));size(n-1);return true;
    }
    boolean removed(){return gone!=null;}
    void forget(){gone=null;}
    /** The old place, or -1 when there is nothing to bring back. */
    int restore(){
        int n=count(),at=Math.min(place,n);
        if(gone==null||card.closed()||n>=MAX)return -1;
        for(int j=n;j>at;j--)card.data.setProperty("item."+j,get(j-1));
        card.data.setProperty("item."+at,gone);gone=null;size(n+1);return at;
    }
    void sample(String... rows){
        for(int i=0;i<rows.length;i++)card.data.setProperty("item."+i,rows[i]);
        card.data.setProperty("item.size",Integer.toString(rows.length));
    }
}
