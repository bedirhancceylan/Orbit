package orbit;

import java.awt.*;
import java.awt.datatransfer.DataFlavor;
import java.io.File;
import java.util.*;
import java.util.List;
import javax.swing.*;
import static orbit.Tools.*;

/** A local list of references. Dragging from Explorer must never ask it to MOVE the originals. */
final class FileShelf {
    private static final int MAX=Items.MAX;
    private static final Set<String> PROGRAMS=Set.of("exe","msi","msp","bat","cmd","com","pif","scr","cpl","msc","ps1","vbs","vbe","js","jse","wsf","wsh","hta","chm","reg","inf","scf",
        "lnk","url","appref-ms","application","gadget","jar","py","pyw","msix","msixbundle","appx","appxbundle","appinstaller","settingcontent-ms");
    static boolean program(String name){
        // Windows drops dots and spaces at the end of a name.
        String plain=name.replaceAll("[. ]+$","");
        int dot=plain.lastIndexOf('.');
        return dot>=0&&PROGRAMS.contains(plain.substring(dot+1).toLowerCase(Locale.ROOT));
    }
    private final Card card;
    private final Items items;
    private final FileIcons icons;
    private final RowList rows=new RowList(37,7);
    /** The buttons of the rows in sight, each with its path. */
    private final Map<JButton,String> shown=new LinkedHashMap<>();
    private final JLabel status=text("",12,faint);
    private final JLabel heading=result("Dosya rafı",16,white);
    private final javax.swing.Timer dragExit=new javax.swing.Timer(280,e->drop(false));
    private boolean drop;
    private void drop(boolean active){
        if(drop==active)return;
        drop=active;
        heading.setIcon(active?new Glyph("Klasör",19):null);heading.setForeground(active?green:white);
        if(active)ResultMotion.of(heading).start();
        else ResultMotion.of(heading).stop();
        heading.repaint();
    }
    private final JTextField filter=input("","Rafta ara");
    private final JButton undo=button("Geri al",this::restore);
    FileShelf(Card card){
        this.card=card;items=new Items(card);icons=new FileIcons(card,()->shown.forEach(this::dress));dragExit.setRepeats(false);
        if(card.preview){
            String[] names={Ui.t("Araştırma notları.pdf"),Ui.t("Sunum.pptx"),Ui.t("Kapak.png"),Ui.t("Proje dosyaları")};
            items.sample(names);
        }
        var head=panel(new BorderLayout(8,5));
        var search=button("Ara",()->{});search.setIcon(new Glyph("Ara",14));
        search.addActionListener(e->{
            if(filter.isVisible())filter.setText("");
            filter.setVisible(!filter.isVisible());search.setText(filter.isVisible()?Ui.t("Kapat"):Ui.t("Ara"));
            if(filter.isVisible())filter.requestFocusInWindow();
            card.revalidate();card.repaint();
        });
        filter.setVisible(false);filter.getAccessibleContext().setAccessibleName(Ui.t("Rafta ara"));
        filter.registerKeyboardAction(e->search.doClick(0),KeyStroke.getKeyStroke("ESCAPE"),JComponent.WHEN_FOCUSED);
        Ui.on(card,()->{
            filter.getAccessibleContext().setAccessibleName(Ui.t("Rafta ara"));
            search.setText(filter.isVisible()?Ui.t("Kapat"):Ui.t("Ara"));refresh();
        });
        listen(filter,()->{rows.still();refresh();});
        var add=button("+ Ekle",()->{});
        add.addActionListener(e->{
            if(card.preview)return;
            var kinds=new JPopupMenu();
            kinds.add(Ui.t("Dosya seç")).addActionListener(chosen->append(Arrays.asList(Tools.files(card,"Rafa ekle",true))));
            kinds.add(Ui.t("Klasör seç")).addActionListener(chosen->append(Arrays.asList(Tools.folders(card,"Rafa ekle"))));
            kinds.show(add,0,add.getHeight()+4);
        });
        head.add(row(heading,row(search,add)));
        head.add(filter,BorderLayout.SOUTH);card.top(head);
        card.add(rows);card.foot(row(status,undo));
        if(!card.preview)card.setTransferHandler(new TransferHandler(){
            public boolean canImport(TransferSupport transfer){
                if(card.closed() || !transfer.isDrop() || !accepts(transfer.getSourceDropActions()) ||
                        !transfer.isDataFlavorSupported(DataFlavor.javaFileListFlavor))return false;
                transfer.setDropAction(COPY);
                if(card.isShowing()){drop(true);dragExit.restart();}
                return true;
            }
            public boolean importData(TransferSupport transfer){
                if(!canImport(transfer))return false;
                dragExit.stop();drop(false);
                try{
                    Object input=transfer.getTransferable().getTransferData(DataFlavor.javaFileListFlavor);
                    rows.land(card,transfer.getDropLocation().getDropPoint());
                    if(input instanceof List<?> files)return append(files);
                }catch(Exception ex){status.setText(Ui.t("Eklenemedi. Dosyayı seçerek ekle."));}
                return false;
            }
        });
        refresh();
    }
    static boolean accepts(int actions){return (actions & TransferHandler.COPY)!=0;}
    private int count(){return items.count();}
    private String get(int i){return items.get(i);}
    private static String local(File file){
        String s=file.getPath();
        if(!file.isAbsolute() || s.startsWith("\\\\") || s.startsWith("//") || s.length()>32767 ||
                s.chars().anyMatch(Character::isISOControl))throw new IllegalArgumentException();
        return file.toPath().normalize().toString();
    }
    boolean append(List<?> input){
        if(card.preview||card.closed()||input.isEmpty())return false;
        int n=count();
        if(input.size()>MAX){status.setText(Ui.t("Tek seferde en fazla 500 öğe eklenebilir."));return false;}
        Set<String> seen=new TreeSet<>(String.CASE_INSENSITIVE_ORDER);
        for(int i=0;i<n;i++)seen.add(get(i));
        List<String> added=new ArrayList<>(),back=new ArrayList<>();
        try{
            for(Object value:input){
                if(!(value instanceof File file))throw new IllegalArgumentException();
                String path=local(file);
                if(seen.add(path))added.add(path);
                if(icons.gone(path))back.add(path);
            }
        }catch(IllegalArgumentException ex){status.setText(Ui.t("Yerel bir dosya veya klasör seç."));return false;}
        icons.again(back,null);
        if(n+added.size()>MAX){status.setText(Ui.t("Rafta en fazla 500 öğe olabilir."));return false;}
        if(added.isEmpty()){status.setText(Ui.t("Bu öğeler zaten rafta."));return false;}
        items.add(added);filter.setText("");refresh();rows.show(Integer.MAX_VALUE);status.setText(added.size()+Ui.t(" öğe eklendi."));return true;
    }
    void remove(int i){
        if(!items.remove(i))return;
        refresh();undo.requestFocusInWindow();
    }
    void restore(){
        int at=items.restore();if(at<0)return;
        refresh();rows.focus(at);
    }
    private void launch(String path,boolean reveal){launch(path,reveal,false);}
    private void launch(String path,boolean reveal,boolean asked){
        if(card.preview || card.closed() || card.busy())return;
        File file=new File(path);
        // A document opens like in Explorer. Only what runs code asks first.
        if(!reveal&&!asked&&program(file.getName())){
            CardSheet.ask(card,"Bu program açılsın mı?",path,"Aç",()->launch(path,false,true));return;
        }
        if(card.twice(path+reveal))return;
        status.setText(Ui.t("Açılıyor…"));
        card.async(()->{
            local(file);Tools.start.open(file,reveal);return true;
        },ok->{
            status.setText(Ui.t("Dosya veya klasör sürükle."));if(icons.gone(path))icons.again(List.of(path),null);
        },()->icons.again(List.of(path),()->status.setText(Ui.t("Konum bulunamadı veya erişilemiyor."))));
    }
    static String fitName(FontMetrics metrics,String name,int width){
        int dot=name.lastIndexOf('.');
        if(dot<1||dot==name.length()-1||metrics.stringWidth(name)<=width)
            return CardStyle.fit(metrics,name,width);
        String ext=name.substring(dot);
        int available=width-metrics.stringWidth(ext);
        if(available<metrics.stringWidth("…"))return CardStyle.fit(metrics,name,width);
        return CardStyle.fit(metrics,name.substring(0,dot),available)+ext;
    }
    private static String name(String path){String name=new File(path).getName();return name.isBlank()?path:name;}
    /** What a row says about its file, as far as that is known by now. */
    private void dress(JButton open,String path){
        String name=name(path);var parent=new File(path).getParentFile();String nearby=parent==null?"":parent.getName();
        // The room that is left beside a scroll bar.
        boolean gone=icons.gone(path);var icon=icons.of(path);int room=icon==null?152:146;
        String tail="   ·   "+(gone?Ui.t("bulunamadı"):nearby);var metrics=open.getFontMetrics(open.getFont());
        if(!gone&&(nearby.isBlank()||metrics.stringWidth(name+tail)>=room))tail="";
        open.setText(fitName(metrics,name,room-metrics.stringWidth(tail))+tail);open.setForeground(gone?faint:white);
        open.getAccessibleContext().setAccessibleName(name+(gone?", "+Ui.t("bulunamadı"):""));
        open.setIconTextGap(icon==null?9:7);open.setIcon(icon!=null?icon:new Glyph(card.preview&&name.indexOf('.')<0?"Klasör":"Dosya",16));
    }
    private void refresh(){
        int scroll=rows.scrolled();rows.clear();shown.clear();
        int count=count();
        String needle=Gallery.normalized(filter.getText());
        for(int i=0;i<count;i++){
            int index=i;String path=get(i),name=name(path);
            if(!needle.isEmpty()&&!Gallery.normalized(name).contains(needle))continue;
            var open=button("",()->launch(path,false));open.putClientProperty("html.disable",true);
            open.setToolTipText(" "+path);open.setHorizontalAlignment(SwingConstants.LEADING);
            shown.put(open,path);dress(open,path);
            var show=small("Klasör","Klasörde göster",()->launch(path,true));show.setForeground(faint);
            var remove=small("Kaldır","Raftan kaldır",()->remove(index));
            open.setPreferredSize(new Dimension(180,37));
            rows.append(row(open,grid(1,2,show,remove)),index,path);
        }
        if(count==0)rows.empty("Klasör","Dosya veya klasör bırak","Asıl dosyalar yerinde kalır.");
        else if(rows.count()==0)rows.empty("Ara","Eşleşen öğe yok","Adın bir bölümünü yaz.");
        icons.look(items.all());
        heading.setText(Ui.t("Dosya rafı")+(count==0?"":"   ·   "+count));
        undo.setVisible(items.removed());
        status.setText(items.removed()?Ui.t("Raftan kaldırıldı."):count==0?" ":Ui.t("Dosya veya klasör sürükle."));
        rows.show(scroll);
    }
}
