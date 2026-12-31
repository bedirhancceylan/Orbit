package orbit;

import java.util.*;

/** The places where two texts differ, line by line. Lines that were only moved apart by an
 * inserted one still find each other. */
final class TextDiff {
    private TextDiff(){}
    /** Ranges are positions in the whole text. A missing line is an empty range at its place. */
    record Change(int lineA,int lineB,int fromA,int toA,int fromB,int toB,int character){}
    private static final long LIMIT=4_000_000;
    static List<Change> changes(String x,String y){
        if(x.equals(y))return List.of();
        String[] a=x.split("\n",-1),b=y.split("\n",-1);
        int[] startA=starts(a),startB=starts(b);
        int head=0,tail=0,least=Math.min(a.length,b.length);
        while(head<least&&a[head].equals(b[head]))head++;
        while(tail<least-head&&a[a.length-1-tail].equals(b[b.length-1-tail]))tail++;
        int n=a.length-head-tail,m=b.length-head-tail;
        var found=new ArrayList<Change>();
        int i=0,j=0;
        // Beyond the limit the lines are compared one to one, that stays fast and still shows every place.
        int[][] common=(long)(n+1)*(m+1)>LIMIT?null:table(a,b,head,n,m);
        while(i<n||j<m){
            int fromI=i,fromJ=j;
            while((i<n||j<m)&&!(i<n&&j<m&&a[head+i].equals(b[head+j]))){
                if(common==null){if(i<n)i++;if(j<m)j++;}
                else if(j>=m||i<n&&common[i+1][j]>=common[i][j+1])i++;
                else j++;
            }
            pair(a,b,startA,startB,head+fromI,head+i,head+fromJ,head+j,found);
            while(i<n&&j<m&&a[head+i].equals(b[head+j])){i++;j++;}
        }
        return found;
    }
    private static int[] starts(String[] lines){
        var starts=new int[lines.length+1];for(int i=0;i<lines.length;i++)starts[i+1]=starts[i]+lines[i].length()+1;
        return starts;
    }
    private static int[][] table(String[] a,String[] b,int head,int n,int m){
        var common=new int[n+1][m+1];
        for(int i=n-1;i>=0;i--)for(int j=m-1;j>=0;j--)
            common[i][j]=a[head+i].equals(b[head+j])?common[i+1][j+1]+1:Math.max(common[i+1][j],common[i][j+1]);
        return common;
    }
    private static void pair(String[] a,String[] b,int[] startA,int[] startB,int i,int endA,int j,int endB,List<Change> found){
        while(i<endA||j<endB){
            boolean one=i<endA,two=j<endB;
            int placeA=Math.min(startA[Math.min(i,a.length)],startA[a.length]-1),placeB=Math.min(startB[Math.min(j,b.length)],startB[b.length]-1);
            if(one&&two){
                String p=a[i],q=b[j];int same=0,end=0;
                while(same<Math.min(p.length(),q.length())&&p.codePointAt(same)==q.codePointAt(same))same+=Character.charCount(p.codePointAt(same));
                while(end<Math.min(p.length(),q.length())-same&&p.charAt(p.length()-1-end)==q.charAt(q.length()-1-end))end++;
                // Never half of an emoji.
                if(end>0&&(Character.isLowSurrogate(p.charAt(p.length()-end))||Character.isLowSurrogate(q.charAt(q.length()-end))))end--;
                found.add(new Change(i+1,j+1,placeA+same,placeA+p.length()-end,placeB+same,placeB+q.length()-end,p.codePointCount(0,same)+1));
            }else found.add(new Change(one?i+1:Math.min(i+1,a.length),two?j+1:Math.min(j+1,b.length),
                placeA,one?placeA+a[i].length():placeA,placeB,two?placeB+b[j].length():placeB,1));
            if(one)i++;if(two)j++;
        }
    }
}
