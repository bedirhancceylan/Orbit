import SwiftUI

/// A draft has no live settings, subscriptions or permissions. Fitting the
/// card and the action as a unit avoids a tall, mostly empty settings panel.
struct CatalogPreview:View {
    @ObservedObject var desk:Desktop
    @ObservedObject var tile:Tile
    let available:CGSize
    /// The card is on the desktop now and this view is about to go.
    var added:()->Void={}
    @State private var sampleTime = Date.now
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var style:ShellStyle {ShellStyle(scheme)}
    private var entry:CatalogEntry {
        if let design=tile.inkDesign {return .ink(design)}
        if let panel=tile.panel {return .panel(panel)}
        return .tool(tile.kind)
    }
    private var star:Bool {entry.isFavorite(desk.board)}
    private var starLabel:String {star ? orbitText("Favorilerden çıkar","Remove from favorites"):orbitText("Favorilere ekle","Add to favorites")}
    var caption:String? {
        if case .panel(.timer)=entry {
            return orbitText("Süreyi karttan seç.","Choose the duration on the card.")
        }
        switch tile.inkDesign {
        case .upcoming:return orbitText("Sıradaki dersini veya teslimini gör.","Check your next class or deadline.")
        case .study:return orbitText("Çalıştığın süreyi konuya göre gör.","See your study time by topic.")
        case .today:return orbitText("Haftadan bir gün seç ve sürelerini gör.","Pick a day to review your week.")
        case .gap:
            // The hours of the card itself.
            let plan=GapCatalogArtwork.example,format=OrbitFormat.current
            guard let slot=plan.slot,let next=plan.busy.first else{return nil}
            return format.range(slot.start,slot.end)+orbitText(", etkinlik ",", event at ")+format.time(next.start)
        case .shelf:return orbitText("Kartı ekledikten sonra dosyalarını bırak.","Add the card, then drop your files onto it.")
        default:return nil
        }
    }
    private var header:some View {
        HStack(spacing:8) {
            Button {desk.editing=nil} label:{Image(systemName:"xmark").font(.system(size:13,weight:.medium))}
                .accessibilityLabel(orbitText("Kapat","Close")).help(orbitText("Kapat","Close"))
            VStack(spacing:4) {
                Text(orbitText("Önizleme","Preview")).font(ShellStyle.note).foregroundStyle(style.muted)
                Text(entry.name).font(ShellStyle.section).multilineTextAlignment(.center)
                    .lineLimit(2).fixedSize(horizontal:false,vertical:true)
            }.frame(maxWidth:.infinity)
                .accessibilityHidden(tile.isPreview)
            Button {entry.toggleFavorite(in:desk)} label:{
                Image(systemName:star ? "star.fill":"star").font(.system(size:15,weight:.medium))
                    .foregroundStyle(star ? style.accent:style.text)
            }.animation(CardLook.motion(.change,reduced:reduced),value:star)
                .help(starLabel).accessibilityLabel(entry.actionLabel(starLabel)).disabled(desk.isReadOnly)
        }.buttonStyle(ShellButton(.icon))
    }

    var body:some View {
        let layout=CatalogPreviewLayout(card:tile.size,available:available,hasCaption:caption != nil)
        VStack(spacing:16) {
            header
            // The same view as the grid and the desktop. Only the scale differs.
            CardExample(tile:tile,scale:layout.scale)
            .environment(\.catalogSampleTime, sampleTime)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(Text(verbatim:orbitText("Önizleme. ","Preview. ")+entry.name+". " +
                                       CatalogSpeech.result(entry,at:sampleTime)))
            .accessibilityAddTraits(.isStaticText)
            .accessibilityHidden(!tile.isPreview)
            if let failure=desk.failure ?? (desk.noticeSucceeded ? nil:desk.message) {
                Text(failure).font(ShellStyle.body).foregroundStyle(style.warning).multilineTextAlignment(.center)
                    .fixedSize(horizontal:false,vertical:true).frame(maxWidth:330)
            } else if let caption {
                Text(caption).font(ShellStyle.body).multilineTextAlignment(.center)
                    .foregroundStyle(style.muted).fixedSize(horizontal:false,vertical:true).frame(maxWidth:330)
            }
            Button {
                desk.pin(tile)
                if desk.editing==nil {added()}
            } label:{
                Label(orbitText("Masaüstüne ekle","Add to desktop"),systemImage:"plus")
                    .frame(maxWidth:.infinity,minHeight:38)
            }
            .buttonStyle(ShellButton(.primary))
            .accessibilityLabel(entry.actionLabel(orbitText("Masaüstüne ekle","Add to desktop")))
            .disabled(!desk.writable || desk.arranging || desk.placement != nil)
            .frame(maxWidth:352)
        }
        .padding(.horizontal,CardLook.inset).padding(.top,12).padding(.bottom,CardLook.inset)
        .frame(width:layout.width)
        .fixedSize(horizontal:false,vertical:true)
        .foregroundStyle(style.text).background(style.panel)
        .onExitCommand {desk.editing=nil}
    }
}

struct CatalogPreviewLayout {
    let width:CGFloat
    let scale:CGFloat
    init(card:CGSize,available:CGSize,hasCaption:Bool) {
        width=min(max(0,available.width-24),max(378,card.width+48))
        // Reserve close/star, label, optional wrapped caption and add button.
        let reserve:CGFloat=hasCaption ? 278:234
        let bounds=CGSize(width:max(0,width-2*CardLook.inset),height:max(0,available.height-reserve))
        scale=min(1,bounds.width/max(1,card.width),bounds.height/max(1,card.height))
    }
}

extension EnvironmentValues {
    @Entry var catalogSampleTime: Date? = nil
    @Entry var cardExample = false
}
