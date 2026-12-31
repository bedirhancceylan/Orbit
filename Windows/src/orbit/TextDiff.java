package orbit;

import java.util.*;

/** The places where two texts differ, line by line and in a changed line word by word. Lines
 * that were only moved apart by an inserted one still find each other. */
final class TextDiff {
    private TextDiff(){}
    /** Ranges are positions in the whole text. A missing line is an empty range at its place, an
     * additional line without words is the range of its line break. */
    record Change(int lineA,int lineB,int fromA,int toA,int fromB,int toB,int character){}
    private static final long LIMIT=4_000_000;
    private static final int REACH=200,WORDS=250_000;
    static List<Change> changes(String x,String y){
        if(x.equals(y))return List.of();
        String[] a=x.split("\n",-1),b=y.split("\n",-1);
        int[] startA=starts(a),startB=starts(b);
        int head=0,tail=0,least=Math.min(a.length,b.length);
        while(head<least&&a[head].equals(b[head]))head++;
        while(tail<least-head&&a[a.length-1-tail].equals(b[b.length-1-tail]))tail++;
        int n=a.length-head-tail,m=b.length-head-tail;
        var found=new ArrayList<Change>();
        int i=0,j=0;long[] work={LIMIT};
        // Beyond the limit only the lines close by are searched, that stays fast and still shows every place.
        int[][] common=(long)(n+1)*(m+1)>LIMIT?null:table(a,b,head,n,m);
        while(i<n||j<m){
            int fromI=i,fromJ=j;
            while((i<n||j<m)&&!(i<n&&j<m&&a[head+i].equals(b[head+j]))){
                if(common==null){
                    int more=i<n&&j<m?ahead(a,b,head+i,head+n,head+j,head+m):0;
                    if(more>0)i+=more;else if(more<0)j-=more;else{if(i<n)i++;if(j<m)j++;}
                }
                else if(j>=m||i<n&&common[i+1][j]>=common[i][j+1])i++;
                else j++;
            }
            pair(a,b,startA,startB,head+fromI,head+i,head+fromJ,head+j,found,work);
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
    /** How many lines one side has more before both meet again, below zero for the second side. */
    private static int ahead(String[] a,String[] b,int i,int endA,int j,int endB){
        for(int k=1;k<=REACH;k++){
            if(i+k<endA&&a[i+k].equals(b[j]))return k;
            if(j+k<endB&&a[i].equals(b[j+k]))return -k;
        }
        return 0;
    }
    /** Where the words of a line begin and end, one after the other. */
    private static List<int[]> words(String line,int from,int to){
        var words=new ArrayList<int[]>();int start=-1;
        for(int i=from;i<to;){
            int point=line.codePointAt(i),next=i+Character.charCount(point);
            if(Character.isLetterOrDigit(point)){if(start<0)start=i;}
            else if(start>=0){words.add(new int[]{start,i});start=-1;}
            i=next;
        }
        if(start>=0)words.add(new int[]{start,to});return words;
    }
    /** One changed line. Words that stand in both keep two edits apart. */
    private static void line(String p,String q,int placeA,int placeB,int lineA,int lineB,List<Change> found,long[] work){
        int[] whole=trim(p,q,0,p.length(),0,q.length());
        var one=words(p,whole[0],whole[1]);var two=words(q,whole[2],whole[3]);
        long size=(long)one.size()*two.size();int fromA=whole[0],fromB=whole[2];
        if(size>0&&size<=WORDS&&size<=work[0]){
            work[0]-=size;
            String[] a=one.stream().map(w->p.substring(w[0],w[1])).toArray(String[]::new),b=two.stream().map(w->q.substring(w[0],w[1])).toArray(String[]::new);
            int[][] common=table(a,b,0,a.length,b.length);
            for(int i=0,j=0;i<a.length&&j<b.length;){
                if(a[i].equals(b[j])){
                    add(p,q,fromA,one.get(i)[0],fromB,two.get(j)[0],placeA,placeB,lineA,lineB,found);
                    fromA=one.get(i++)[1];fromB=two.get(j++)[1];
                }else if(common[i+1][j]>=common[i][j+1])i++;else j++;
            }
        }
        add(p,q,fromA,whole[1],fromB,whole[3],placeA,placeB,lineA,lineB,found);
    }
    private static void add(String p,String q,int fromA,int toA,int fromB,int toB,int placeA,int placeB,int lineA,int lineB,List<Change> found){
        int[] rest=trim(p,q,fromA,toA,fromB,toB);if(rest[0]==rest[1]&&rest[2]==rest[3])return;
        found.add(new Change(lineA,lineB,placeA+rest[0],placeA+rest[1],placeB+rest[2],placeB+rest[3],p.codePointCount(0,rest[0])+1));
    }
    /** Leaves out what is the same at both ends. */
    private static int[] trim(String p,String q,int fromA,int toA,int fromB,int toB){
        while(fromA<toA&&fromB<toB&&p.codePointAt(fromA)==q.codePointAt(fromB)){int width=Character.charCount(p.codePointAt(fromA));fromA+=width;fromB+=width;}
        // Never half of an emoji.
        while(fromA<toA&&fromB<toB&&p.codePointBefore(toA)==q.codePointBefore(toB)){int width=Character.charCount(p.codePointBefore(toA));toA-=width;toB-=width;}
        return new int[]{fromA,toA,fromB,toB};
    }
    /** A line without words has only its line break to show. Lines that reach the end of the text
     * came with the one before them, so that each has its own. */
    private static int[] range(int place,String line,boolean last){
        if(!line.isEmpty())return new int[]{place,place+line.length()};
        return last?new int[]{place-1,place}:new int[]{place,place+1};
    }
    private static void pair(String[] a,String[] b,int[] startA,int[] startB,int i,int endA,int j,int endB,List<Change> found,long[] work){
        while(i<endA||j<endB){
            boolean one=i<endA,two=j<endB;
            int placeA=Math.min(startA[Math.min(i,a.length)],startA[a.length]-1),placeB=Math.min(startB[Math.min(j,b.length)],startB[b.length]-1);
            if(one&&two)line(a[i],b[j],placeA,placeB,i+1,j+1,found,work);
            else{
                int[] inA=one?range(placeA,a[i],endA==a.length):new int[]{placeA,placeA},inB=two?range(placeB,b[j],endB==b.length):new int[]{placeB,placeB};
                found.add(new Change(one?i+1:Math.min(i+1,a.length),two?j+1:Math.min(j+1,b.length),inA[0],inA[1],inB[0],inB[1],1));
            }
            if(one)i++;if(two)j++;
        }
    }
}
