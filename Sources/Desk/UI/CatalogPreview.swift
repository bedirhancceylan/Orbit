import SwiftUI

/// A draft has no live settings, subscriptions or permissions. Fitting the
/// card and the action as a unit avoids a tall, mostly empty settings panel.
struct CatalogPreview:View {
    @ObservedObject var desk:Desktop
    @ObservedObject var tile:Tile
    let available:CGSize
    @Environment(\.colorScheme) private var scheme
    private var style:ShellStyle {ShellStyle(scheme)}
    private var entry:CatalogEntry {
        if let design=tile.inkDesign {return .ink(design)}
        if let panel=tile.panel {return .panel(panel)}
        return .tool(tile.kind)
    }
    private var star:Bool {entry.isFavorite(desk.board)}
    private var starLabel:String {star ? orbitText("Favorilerden çıkar","Remove from favorites"):orbitText("Favorilere ekle","Add to favorites")}
    private var caption:String? {
        switch tile.inkDesign {
        case .tasks:return orbitText("Bugünün üç görevini seç.","Choose three tasks for today.")
        case .upcoming:return orbitText("Sıradaki dersini veya teslimini gör.","Check your next class or deadline.")
        case .study:return orbitText("Bir odak turu başlat.","Start a focus session.")
        case .today:return orbitText("Bugünkü çalışma süreni incele.","Review today’s study time.")
        case .gap:return orbitText("Sıradaki dersine kadar bir tur başlat.","Start a session before your next class.")
        case .shelf:return orbitText("Dosyalarını bırak ve önizle.","Drop files here to preview them.")
        case .lens:return orbitText("Bir görseldeki veya PDF’deki metni kopyala.","Copy text from an image or a PDF.")
        case .overlap:return orbitText("İki şehrin ortak çalışma saatini bul.","Find shared working hours in two cities.")
        default:
            if tile.panel == .limits {return orbitText("Kullanımını görmek için sağlayıcı hesabınla giriş yap.","Sign in to your provider to see your usage.")}
            return nil
        }
    }
    private var header:some View {
        HStack(spacing:8) {
            Button {desk.editing=nil} label:{Image(systemName:"xmark").font(.system(size:14,weight:.semibold))}
                .accessibilityLabel(orbitText("Kapat","Close")).help(orbitText("Kapat","Close"))
            VStack(spacing:3) {
                Text(orbitText("Önizleme","Preview")).font(.system(size:12,weight:.medium)).foregroundStyle(style.muted)
                Text(entry.name).font(ShellStyle.section).multilineTextAlignment(.center)
                    .lineLimit(2).fixedSize(horizontal:false,vertical:true)
            }.frame(maxWidth:.infinity)
            Button {entry.toggleFavorite(in:desk)} label:{
                Image(systemName:star ? "star.fill":"star").font(.system(size:17))
                    .foregroundStyle(star ? style.gold:style.text)
            }.help(starLabel).accessibilityLabel(entry.actionLabel(starLabel)).disabled(desk.isReadOnly)
        }.buttonStyle(ShellButton(.icon))
    }

    var body:some View {
        let layout=CatalogPreviewLayout(card:tile.size,available:available,hasCaption:caption != nil)
        VStack(spacing:15) {
            header
            Group {
                if tile.inkDesign != nil {
                    // Ink is the same 320 × 168 design in both presentations.
                    // Never create another timer, menu or permission surface.
                    CatalogArtwork(entry:entry)
                } else if tile.isPreview, CatalogDetailSample.supports(entry) {
                    CatalogDetailSample(entry:entry,kind:tile.kind,size:tile.size,radius:tile.cardRadius)
                } else {
                    Card(tile:tile,shadow:false)
                }
            }
                .frame(width:tile.size.width,height:tile.size.height)
                .background {
                    if tile.inkDesign==nil && tile.finish.surface != .dusk {
                        OrbitBackdrop().clipShape(RoundedRectangle(cornerRadius:tile.cardRadius,style:.continuous))
                    }
                }
                .scaleEffect(layout.scale)
                .frame(width:tile.size.width*layout.scale,height:tile.size.height*layout.scale)
                .environment(\.inkShowcaseActive,false)
                .allowsHitTesting(false).accessibilityHidden(true)
            if let failure=desk.failure ?? (desk.noticeSucceeded ? nil:desk.message) {
                Text(failure).font(ShellStyle.body).foregroundStyle(style.warning).multilineTextAlignment(.center)
                    .fixedSize(horizontal:false,vertical:true).frame(maxWidth:330)
            } else if let caption {
                Text(caption).font(ShellStyle.body).multilineTextAlignment(.center)
                    .foregroundStyle(style.muted).fixedSize(horizontal:false,vertical:true).frame(maxWidth:330)
            }
            Button {desk.pin(tile)} label:{
                Label(orbitText("Masaüstüne ekle","Add to desktop"),systemImage:"plus")
                    .frame(maxWidth:.infinity,minHeight:38)
            }
            .buttonStyle(ShellButton(.primary))
            .accessibilityLabel(entry.actionLabel(orbitText("Masaüstüne ekle","Add to desktop")))
            .disabled(!desk.writable || desk.arranging || desk.placement != nil)
            .frame(maxWidth:352)
        }
        .padding(.horizontal,22).padding(.top,15).padding(.bottom,22)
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
        let bounds=CGSize(width:max(0,width-44),height:max(0,available.height-reserve))
        scale=min(1,bounds.width/max(1,card.width),bounds.height/max(1,card.height))
    }
}
