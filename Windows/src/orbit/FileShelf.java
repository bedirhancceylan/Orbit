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
    private static final int MAX=500;
    private final Card card;
    private final JPanel rows=panel(null);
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
    private String removed;
    private int slot;
    FileShelf(Card card){
        this.card=card;dragExit.setRepeats(false);
        if(card.preview){
            String[] names={Ui.t("Araştırma notları.pdf"),Ui.t("Sunum.pptx"),Ui.t("Kapak.png"),Ui.t("Proje dosyaları")};
            for(int i=0;i<names.length;i++)card.data.setProperty("item."+i,names[i]);
            card.data.setProperty("item.size",Integer.toString(names.length));
        }
        rows.setLayout(new BoxLayout(rows,BoxLayout.Y_AXIS));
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
        listen(filter,this::refresh);
        head.add(row(heading,row(search,button("+ Ekle",()->{
            if(card.preview)return;
            var picker=new JFileChooser();picker.setMultiSelectionEnabled(true);
            picker.setFileSelectionMode(JFileChooser.FILES_AND_DIRECTORIES);
            if(picker.showOpenDialog(card)==JFileChooser.APPROVE_OPTION)append(Arrays.asList(picker.getSelectedFiles()));
        }))));
        head.add(filter,BorderLayout.SOUTH);card.top(head);
        card.add(scroll(rows));card.foot(row(status,undo));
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
                    if(input instanceof List<?> files)return append(files);
                }catch(Exception ex){status.setText(Ui.t("Eklenemedi. Dosyayı seçerek ekle."));}
                return false;
            }
        });
        refresh();
    }
    static boolean accepts(int actions){return (actions & TransferHandler.COPY)!=0;}
    private int count(){return Math.max(0,Math.min(MAX,card.number("item.size",0)));}
    private String get(int i){return card.get("item."+i,"");}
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
        List<String> added=new ArrayList<>();
        try{
            for(Object value:input){
                if(!(value instanceof File file))throw new IllegalArgumentException();
                String path=local(file);
                if(seen.add(path))added.add(path);
            }
        }catch(IllegalArgumentException ex){status.setText(Ui.t("Yerel bir dosya veya klasör seç."));return false;}
        if(n+added.size()>MAX){status.setText(Ui.t("Rafta en fazla 500 öğe olabilir."));return false;}
        if(added.isEmpty()){status.setText(Ui.t("Bu öğeler zaten rafta."));return false;}
        for(String path:added)card.data.setProperty("item."+n++,path);
        card.put("item.size",Integer.toString(n));
        removed=null;filter.setText("");refresh();status.setText(added.size()+Ui.t(" öğe eklendi."));return true;
    }
    void remove(int i){
        int n=count();
        if(card.preview || card.closed() || i<0 || i>=n)return;
        slot=i;removed=get(i);
        for(int j=i;j<n-1;j++)card.data.setProperty("item."+j,get(j+1));
        card.data.remove("item."+(n-1));card.put("item.size",Integer.toString(n-1));refresh();
    }
    void restore(){
        int n=count();if(removed==null||card.closed()||n>=MAX)return;
        for(int j=n;j>slot;j--)card.data.setProperty("item."+j,get(j-1));
        card.data.setProperty("item."+slot,removed);removed=null;
        card.put("item.size",Integer.toString(n+1));refresh();
    }
    private void launch(String path,boolean reveal){
        if(card.preview || card.closed() || card.busy())return;
        File file=new File(path);
        if(!reveal){
            JTextArea label=new JTextArea(path,3,30);label.setEditable(false);label.setLineWrap(true);
            if(JOptionPane.showConfirmDialog(card,new JScrollPane(label),Ui.t("Bu konum açılsın mı?"),JOptionPane.YES_NO_OPTION)!=JOptionPane.YES_OPTION)return;
        }
        status.setText(Ui.t("Açılıyor…"));
        card.async(()->{
            local(file);
            Desktop desk=Desktop.getDesktop();
            if(!reveal)desk.open(file);
            else if(desk.isSupported(Desktop.Action.BROWSE_FILE_DIR))desk.browseFileDirectory(file);
            else desk.open(file.getParentFile()==null?file:file.getParentFile());
            return true;
        },ok->status.setText(Ui.t("Dosya veya klasör sürükle.")),()->status.setText(Ui.t("Konum bulunamadı veya erişilemiyor.")));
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
    private void refresh(){
        rows.removeAll();
        int count=count(),matches=0;
        String needle=Gallery.normalized(filter.getText());
        for(int i=0;i<count;i++){
            int index=i;String path=get(i);String name=new File(path).getName();
            if(name.isBlank())name=path;
            if(!needle.isEmpty()&&!Gallery.normalized(name).contains(needle))continue;
            var open=button("",()->launch(path,false));
            var parent=new File(path).getParentFile();
            String nearby=parent==null?"":parent.getName();
            String contextual=nearby.isBlank()?name:name+"   ·   "+nearby;
            open.putClientProperty("html.disable",true);var metrics=open.getFontMetrics(open.getFont());
            open.setText(metrics.stringWidth(contextual)<169?contextual:fitName(metrics,name,169));
            open.setToolTipText(" "+path);open.getAccessibleContext().setAccessibleName(name);
            open.setHorizontalAlignment(SwingConstants.LEADING);
            open.setIconTextGap(9);open.setIcon(new Glyph("Dosya",16));
            var show=button("",()->launch(path,true));show.setIcon(new Glyph("Klasör",16));show.setForeground(blue);
            show.setToolTipText(Ui.t("Klasörde göster"));show.getAccessibleContext().setAccessibleName(Ui.t("Klasörde göster"));
            var remove=button("",()->remove(index));remove.setIcon(new Glyph("Kaldır",16));remove.setForeground(faint);
            remove.setToolTipText(Ui.t("Raftan kaldır"));remove.getAccessibleContext().setAccessibleName(Ui.t("Raftan kaldır"));
            show.setIconTextGap(0);remove.setIconTextGap(0);
            var strip=row(open,grid(1,2,show,remove));
            open.setPreferredSize(new Dimension(180,37));open.setMinimumSize(new Dimension(0,37));
            strip.setMaximumSize(new Dimension(Integer.MAX_VALUE,37));strip.setAlignmentX(0);rows.add(strip);
            rows.add(Box.createVerticalStrut(7));matches++;
        }
        if(matches==0){
            rows.add(Box.createVerticalStrut(55));var icon=new JLabel(new Glyph(count==0?"Klasör":"Ara",32));icon.setForeground(blue);
            icon.setAlignmentX(0);rows.add(icon);rows.add(Box.createVerticalStrut(12));
            JLabel hint=text(count==0?Ui.t("Dosya veya klasör bırak"):Ui.t("Eşleşen öğe yok"),16,white);hint.setAlignmentX(0);rows.add(hint);
        }
        heading.setText(Ui.t("Dosya rafı")+(count==0?"":"   ·   "+count));
        undo.setVisible(removed!=null);
        status.setText(removed!=null?Ui.t("Raftan kaldırıldı."):count==0?Ui.t("Asıl dosyalar yerinde kalır."):Ui.t("Dosya veya klasör sürükle."));
        rows.revalidate();rows.repaint();
    }
}
