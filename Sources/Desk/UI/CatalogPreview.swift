import SwiftUI

/// A draft has no live settings, subscriptions or permissions. Fitting the
/// card and the action as a unit avoids a tall, mostly empty settings panel.
struct CatalogPreview:View {
    @ObservedObject var desk:Desktop
    @ObservedObject var tile:Tile
    let available:CGSize
    @State private var sampleTime = Date.now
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
        if case .panel(.timer)=entry {
            return orbitText("Süreyi karttan seç.","Choose the duration on the card.")
        }
        switch tile.inkDesign {
        case .upcoming:return orbitText("Sıradaki dersini veya teslimini gör.","Check your next class or deadline.")
        case .study:return orbitText("Çalıştığın süreyi konuya göre gör.","See your study time by topic.")
        case .today:return orbitText("Haftadan bir gün seç ve sürelerini gör.","Pick a day to review your week.")
        case .gap:return orbitText("14.00–14.30, ders 14.32","2:00–2:30 PM, class at 2:32 PM")
        case .shelf:return orbitText("Kartı ekledikten sonra dosyalarını bırak.","Add the card, then drop your files onto it.")
        default:return nil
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
                .accessibilityHidden(tile.isPreview)
            Button {entry.toggleFavorite(in:desk)} label:{
                Image(systemName:star ? "star.fill":"star").font(.system(size:17))
                    .foregroundStyle(star ? style.gold:style.text)
            }.help(starLabel).accessibilityLabel(entry.actionLabel(starLabel)).disabled(desk.isReadOnly)
        }.buttonStyle(ShellButton(.icon))
    }

    var body:some View {
        let summary=tile.isPreview && entry != .ink(.today) && MusicPresentation(entry) == nil ? CatalogSummaryGroup(entry):nil
        let layout=CatalogPreviewLayout(card:summary == nil ? tile.size : CatalogArtwork.size,
                                        available:available,hasCaption:caption != nil)
        VStack(spacing:15) {
            header
            ZStack {
                if let summary {
                    summary.view(entry)
                        .frame(width:min(320,max(0,layout.width-44)),height:168)
                        .environment(\.inkShowcaseActive,false)
                        .environment(\.colorScheme,.dark)
                        .foregroundStyle(.white)
                        .background(Color.rgb(0x0a0c10))
                        .compositingGroup()
                        .clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
                        .allowsHitTesting(false)
                } else if tile.isPreview, MusicPresentation(entry) == nil, let edge=CatalogDetailSample.compactEdge(entry,scale:layout.scale) {
                    // Typeset at the displayed size. Only sub-minimum windows need downscaling.
                    let side=max(216,edge)
                    CatalogDetailSample(entry:entry,kind:tile.kind,size:CGSize(width:side,height:side),
                                        radius:tile.cardRadius*side/tile.size.width)
                        .scaleEffect(edge/side).frame(width:edge,height:edge)
                } else {
                    Group {
                        if tile.inkDesign != nil {
                            // Use the same card size in the grid and the detail view.
                            // Never create another timer, menu or permission surface.
                            CatalogArtwork(entry:entry)
                        } else if tile.isPreview, MusicPresentation(entry) == nil, CatalogDetailSample.supports(entry) {
                            CatalogDetailSample(entry:entry,kind:tile.kind,size:tile.size,radius:tile.cardRadius)
                        } else {
                            Card(tile:tile,shadow:false)
                                .foregroundStyle(tile.finish == .pearl ? Color.black : Color.white)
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
                }
            }
            .environment(\.catalogSampleTime, sampleTime)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(Text(verbatim:orbitText("Önizleme. ","Preview. ")+entry.name+". " +
                                       CatalogSummaryGroup.spokenResult(entry,at:sampleTime)))
            .accessibilityAddTraits(.isStaticText)
            .accessibilityHidden(!tile.isPreview)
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

/// Preview-only content uses the actual panel width. Keeping it separate from
/// the placed tile avoids attaching real inputs, timers or data providers.
@MainActor enum CatalogSummaryGroup:CaseIterable {
    case panel, utility, focus, source, time, device, data, work

    func includes(_ entry:CatalogEntry)->Bool {
        switch self {
        case .panel:return CatalogPanelSummary.supports(entry)
        case .utility:return CatalogUtilitySummary.supports(entry)
        case .focus:return CatalogFocusSummary.supports(entry)
        case .source:return CatalogSourceSummary.supports(entry)
        case .time:return CatalogTimeSummary.supports(entry)
        case .device:return CatalogDeviceSummary.supports(entry)
        case .data:return CatalogDataSummary.supports(entry)
        case .work:return CatalogWorkSummary.supports(entry)
        }
    }

    init?(_ entry:CatalogEntry) {
        guard let group=Self.allCases.first(where:{$0.includes(entry)}) else{return nil}
        self=group
    }

    @MainActor @ViewBuilder func view(_ entry:CatalogEntry)->some View {
        switch self {
        case .panel:CatalogPanelSummary(entry:entry)
        case .utility:CatalogUtilitySummary(entry:entry)
        case .focus:CatalogFocusSummary(entry:entry)
        case .source:CatalogSourceSummary(entry:entry)
        case .time:CatalogTimeSummary(entry:entry)
        case .device:CatalogDeviceSummary(entry:entry)
        case .data:CatalogDataSummary(entry:entry)
        case .work:CatalogWorkSummary(entry:entry)
        }
    }
}

extension EnvironmentValues {
    @Entry var catalogSampleTime: Date? = nil
}
