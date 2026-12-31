package orbit;

import java.text.Normalizer;
import java.util.*;
import java.util.regex.Pattern;
import java.util.stream.*;

/** What the study time was for. The recorded labels are only read here, never rewritten. */
final class StudyTopics {
    private StudyTopics() {}
    private static final Pattern SPACE=Pattern.compile("\\p{IsWhite_Space}+");
    /** Names that a card uses when the person has not written one. They stay unclassified. */
    private static final Set<String> UNNAMED=Stream.of("","Odak","Focus","Nova","Boşluğum","Focus Window","Serbest odak","Free focus",
        "Sınıflandırılmamış","Unclassified").map(StudyTopics::key).collect(Collectors.toUnmodifiableSet());

    static String clean(String text){return SPACE.matcher(text).replaceAll(" ").strip();}
    /** One topic, whatever its capital letters. Every other difference in the
     * text, also a single space, makes another topic. A capital I belongs to ı in
     * Turkish and to i in English, so all four letters share one key. */
    static String key(String name){
        return Normalizer.normalize(name,Normalizer.Form.NFC).replace('İ','I').toUpperCase(Locale.ROOT).toLowerCase(Locale.ROOT);
    }
    /** Null while the time belongs to no topic. */
    static String named(String label){
        String name=clean(label);
        return UNNAMED.contains(key(name))?null:name;
    }
    static String id(String topic){return topic==null?"":key(topic);}
    static String title(String topic){return topic==null?Ui.t("Sınıflandırılmamış"):topic;}
    /** Recent names that fit what is being typed. The current one is left out. */
    static List<String> suggestions(List<String> recent,String typed,String current){
        String part=key(clean(typed)),own=id(current);
        return recent.stream().filter(name->!key(name).equals(own)
            &&(part.isEmpty()||part.equals(own)||key(name).contains(part))).limit(20).toList();
    }

    /** One stretch of a day that belongs to one topic. Pauses inside it do not
     * count, and another topic ends it. */
    record Piece(String topic,long from,long to,long net){}
    /** Orders the day, counts every moment once and joins neighbours of the
     * same topic. The parts keep the order in which they were studied. */
    static List<Piece> pieces(Collection<Rhythm.Span> spans,long from,long to){
        var ordered=new ArrayList<>(spans);
        // A common start is settled as on the Mac: by the topic, then by the end.
        ordered.sort(Comparator.comparingLong(Rhythm.Span::from).thenComparing(span->Objects.requireNonNullElse(named(span.topic()),""))
            .thenComparingLong(Rhythm.Span::to));
        var result=new ArrayList<Piece>();
        long through=from;
        for(var span:ordered){
            long start=Math.max(through,span.from()),end=Math.min(to,span.to());
            if(start>=end)continue;
            through=end;
            String topic=named(span.topic());
            int last=result.size()-1;
            if(last>=0&&id(result.get(last).topic()).equals(id(topic))){
                var open=result.get(last);
                result.set(last,new Piece(open.topic(),open.from(),end,open.net()+end-start));
            }else result.add(new Piece(topic,start,end,end-start));
        }
        return List.copyOf(result);
    }

    /** Sum of one topic. */
    record Share(String topic,long net){}
    /** In the order in which the topics first appear. Spellings of one topic are one share. */
    static List<Share> shares(List<Piece> pieces){
        var sums=new LinkedHashMap<String,Share>();
        for(var part:pieces)sums.merge(id(part.topic()),new Share(part.topic(),part.net()),(a,b)->new Share(a.topic(),a.net()+b.net()));
        return List.copyOf(sums.values());
    }
    /** Labels show whole minutes below their sum. Rounding each one down would lose
     * a minute or two, so the parts closest to a full minute receive them. */
    static List<Share> rounded(List<Share> shares){
        long[] minutes=shares.stream().mapToLong(share->share.net()/60000).toArray();
        long missing=shares.stream().mapToLong(Share::net).sum()/60000-LongStream.of(minutes).sum();
        IntStream.range(0,minutes.length).boxed().sorted(Comparator.comparingLong(i->-(shares.get(i).net()%60000)))
            .limit(missing).forEach(i->minutes[i]++);
        return IntStream.range(0,minutes.length).mapToObj(i->minutes[i]>0?new Share(shares.get(i).topic(),minutes[i]*60000):shares.get(i)).toList();
    }

    /** A topic gets its colour the first time it is studied and keeps it. A new
     * topic takes the first colour that is free or whose topic has rested for two
     * months, so the clearest colours stay with the work of these weeks. */
    static final class Palette {
        /** Eight hues, then the same eight as frames. */
        static final int SIZE=16;
        static final long REST=60*86_400_000L;
        private final Map<String,Integer> slots=new HashMap<>();
        private final String[] owners=new String[SIZE];
        private final long[] used=new long[SIZE];

        Palette(Collection<Rhythm.Span> seen){
            record Use(long from,long to,String id){}
            // A long history repeats few names.
            var names=new HashMap<String,String>();
            var uses=new ArrayList<Use>();
            for(var span:seen){
                String id=names.computeIfAbsent(span.topic(),label->id(named(label)));
                if(!id.isEmpty())uses.add(new Use(span.from(),span.to(),id));
            }
            uses.sort(Comparator.comparingLong(Use::from).thenComparing(Use::id));
            for(var use:uses){
                int slot=take(use.id(),use.from());
                slots.put(use.id(),slot);owners[slot]=use.id();used[slot]=Math.max(used[slot],use.to());
            }
        }
        private int take(String id,long at){
            // Another topic may have received the colour during a long rest.
            Integer own=slots.get(id);
            if(own!=null&&id.equals(owners[own]))return own;
            int longest=0;
            for(int i=0;i<SIZE;i++){
                if(owners[i]==null||at-used[i]>=REST)return i;
                if(used[i]<used[longest])longest=i;
            }
            return longest;
        }
        /** Negative while the time has no topic. */
        int slot(String topic){return topic==null?-1:slots.getOrDefault(key(topic),-1);}
        /** The colour of a name that is being typed or was just chosen. */
        int preview(String topic,long now){return topic==null?-1:take(key(topic),now);}
        @Override public boolean equals(Object other){return other instanceof Palette p&&slots.equals(p.slots);}
        @Override public int hashCode(){return slots.hashCode();}
    }
}
