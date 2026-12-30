import SwiftUI

private struct CatalogColumns {
    let count:Int
    let edge:CGFloat
    init(width:CGFloat,count:Int) {
        self.count=width<550 || count==1 ? 1:2
        edge=max(1,min(320,floor((width-24*CGFloat(self.count-1))/CGFloat(self.count))))
    }
    var items:[GridItem] {Array(repeating:GridItem(.fixed(edge),spacing:24,alignment:.top),count:count)}
    var span:CGFloat {edge*CGFloat(count)+24*CGFloat(count-1)}
}

struct CatalogGrid:View {
    @ObservedObject var desk:Desktop
    let entries:[CatalogEntry]
    let group:OrbitTab
    let width:CGFloat
    let selection:CatalogEntry?
    var body:some View {
        let layout=CatalogColumns(width:width,count:entries.count)
        LazyVGrid(columns:layout.items,alignment:.leading,spacing:20) {
            ForEach(entries) {entry in
                CatalogCell(desk:desk,entry:entry,group:group,edge:layout.edge,
                            selected:entry==selection || entry.matches(desk.editing)).id(entry)
            }
        }.frame(width:layout.span,alignment:.leading).frame(maxWidth:.infinity,alignment:.leading)
    }
}

/// Inner layer observes one light. Sibling cells and the library never depend
/// on its frame value. A fully offscreen cell has no mounted drawing.
private struct CatalogIllustration:View {
    let size:CGSize
    let radius:CGFloat
    let source:()->Tile
    let key:String
    let edge:CGFloat
    let selected:Bool
    @Environment(\.catalogConductor) private var conductor
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var light=CatalogLight()
    @State private var intersects=false
    @State private var halfVisible=false
    @State private var hovered=false
    private var style:ShellStyle {ShellStyle(scheme)}
    private var paint:Bool {
        #if ORBIT_INK_QA
        if OrbitLanguage.reviewingShell {return true}
        #endif
        return intersects
    }
    var body:some View {
        let ratio=edge/CatalogArtwork.width
        let area=CatalogArtwork.footprint(size)
        let width=area.width*ratio,height=area.height*ratio
        let shape=RoundedRectangle(cornerRadius:radius*CatalogArtwork.scale(size)*ratio,style:.continuous)
        ZStack {
            if paint {
                CatalogLitArt(source:source,light:light)
                    .scaleEffect(ratio).frame(width:width,height:height)
            }
        }.frame(width:width,height:height)
            .background { if !paint {shape.fill(Color.rgb(0x090b10))} }
            .overlay(shape.strokeBorder(selected ? style.accent:hovered ? style.muted:style.edge,
                                        lineWidth:selected ? 2.5:hovered ? 1.5:0.5))
            // A lit edge and a small lift belong to the shelf, not to the card.
            .shadow(color:style.accent.opacity(hovered || selected ? 0.22:0),radius:hovered ? 16:9,y:hovered ? 8:3)
            .offset(y:hovered && !reduced ? -3:0)
            .contentShape(Rectangle())
            .animation(reduced ? nil:.smooth(duration:0.22),value:hovered)
            .onHover {inside in
                hovered=inside
                if inside {conductor?.interact(key)}
            }
            .onChange(of:selected){_,isSelected in if isSelected {conductor?.interact(key)}}
            .onScrollVisibilityChange(threshold:0.001){intersects=$0}
            .onScrollVisibilityChange(threshold:0.5){flag in
                halfVisible=flag
                conductor?.show(key,light,flag)
            }
            .onAppear {if halfVisible {conductor?.show(key,light,true)}}
            .onDisappear {conductor?.show(key,light,false)}
            .frame(width:edge)
            .accessibilityElement(children:.ignore)
    }
}

/// A new theme, face or language builds a new example.
private struct CatalogLook:Hashable {
    let entry:CatalogEntry
    let finish:Finish
    let accent:Accent
    let mode:String
    let compact:Bool
    let english:Bool
    init(_ tile:Tile) {
        entry=CatalogEntry(tile)
        finish=tile.finish
        accent=tile.accent
        mode=tile.mode
        compact=tile.compact
        english=OrbitLanguage.english
    }
}

private struct CatalogLitArt:View {
    let source:()->Tile
    let light:CatalogLight
    var body:some View {
        CatalogArtwork(tile:source()).environment(\.catalogPulse,light.pulse)
            .environment(\.catalogTurn,light.turn)
    }
}

private struct CatalogCell:View {
    @ObservedObject var desk:Desktop
    let entry:CatalogEntry
    let group:OrbitTab
    let edge:CGFloat
    let selected:Bool
    @FocusState private var focused:Bool
    @Environment(\.colorScheme) private var scheme
    private func draft()->Tile {entry.draft(in:desk,group:group)}
    var body:some View {
        let look=draft()
        VStack(alignment:.leading,spacing:7) {
            CatalogButton(desk:desk,key:"thumbnail."+entry.dragKey,source:draft) {
                CatalogIllustration(size:look.size,radius:look.cardRadius,source:draft,key:entry.dragKey,
                                    edge:edge,selected:selected || focused)
                    .id(CatalogLook(look))
            }.focused($focused)
                .accessibilityLabel(entry.actionLabel(orbitText("önizleme","preview")))
                .accessibilityAddTraits(selected ? .isSelected:[])
            HStack(spacing:5) {
                CatalogButton(desk:desk,key:entry.dragKey+".title",source:draft) {
                    Text(entry.name).font(.system(size:14,weight:.semibold)).foregroundStyle(ShellStyle(scheme).text)
                        .multilineTextAlignment(.leading).lineLimit(2)
                        .fixedSize(horizontal:false,vertical:true)
                        .frame(maxWidth:.infinity,minHeight:32,alignment:.leading).contentShape(Rectangle())
                }.focusable(false).accessibilityHidden(true)
                CatalogActions(desk:desk,entry:entry,group:group)
            }.padding(.horizontal,4)
        }.frame(width:edge,alignment:.leading).buttonStyle(.plain)
    }
}

struct CatalogPlacedGrid:View {
    @ObservedObject var desk:Desktop
    let tiles:[Tile]
    let current:Bool
    let width:CGFloat
    let selected:UUID?
    var body:some View {
        let layout=CatalogColumns(width:width,count:tiles.count)
        LazyVGrid(columns:layout.items,alignment:.leading,spacing:20) {
            ForEach(tiles){tile in
                SavedGalleryCell(desk:desk,tile:tile,current:current,edge:layout.edge,selected:selected==tile.id)
                    .id(tile.id)
            }
        }.frame(width:layout.span,alignment:.leading).frame(maxWidth:.infinity,alignment:.leading)
    }
}

private struct SavedGalleryCell:View {
    @ObservedObject var desk:Desktop
    @ObservedObject var tile:Tile
    let current:Bool
    let edge:CGFloat
    let selected:Bool
    @FocusState private var focused:Bool
    var body:some View {
        let key="placed."+tile.id.uuidString
        let show=orbitText("Karta git","Show card")
        let add=orbitText("Bu profile ekle","Add to this profile")
        let pin=orbitText("Hızlı erişim","Quick access")
        VStack(alignment:.leading,spacing:7) {
            CatalogButton(desk:desk,key:key,source:{tile}) {
                CatalogIllustration(size:tile.size,radius:tile.cardRadius,source:{tile.example},key:key,
                                    edge:edge,selected:selected || focused)
                    .id(CatalogLook(tile))
            }.focused($focused).accessibilityLabel(tile.modeTitle+", "+(current ? show:add))
            HStack(spacing:6) {
                VStack(alignment:.leading,spacing:2) {
                    Text(tile.modeTitle).font(.system(size:14,weight:.semibold)).lineLimit(2)
                    if current && desk.preferences.hidden {Text(orbitText("Gizli","Hidden")).font(.caption)}
                    else if current && desk.stack(for:tile.id) != nil {Text(orbitText("Yığında","In a stack")).font(.caption)}
                }.frame(maxWidth:.infinity,alignment:.leading)
                if current {
                    Button {desk.togglePin(tile)} label:{
                        Image(systemName:desk.board.pinned.contains(tile.id) ? "pin.fill":"pin").frame(width:32,height:32)
                    }.help(pin).accessibilityLabel(pin).disabled(!desk.writable)
                    Button(show){desk.openStoredCard(tile)}.buttonStyle(ShellButton())
                } else {
                    Button(add){desk.pin(tile)}.buttonStyle(ShellButton())
                        .help(orbitText("Yeni kopya oluşturulmaz.","No new copy is created."))
                        .disabled(!desk.writable || desk.arranging || desk.placement != nil)
                }
            }.padding(.horizontal,4)
        }.frame(width:edge,alignment:.leading).buttonStyle(.plain)
    }
}

struct CatalogActions:View {
    @ObservedObject var desk:Desktop
    let entry:CatalogEntry
    let group:OrbitTab
    @Environment(\.colorScheme) private var scheme
    @State private var accepted:UUID?
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body:some View {
        let style=ShellStyle(scheme)
        let favorite=entry.isFavorite(desk.board)
        let star=favorite ? orbitText("Favorilerden çıkar","Remove from favorites"):orbitText("Favorilere ekle","Add to favorites")
        let add=orbitText("Masaüstüne ekle","Add to desktop")
        Button {entry.toggleFavorite(in:desk)} label:{
            Image(systemName:favorite ? "star.fill":"star").font(.system(size:15,weight:.medium))
                .foregroundStyle(favorite ? style.gold:style.muted).frame(width:32,height:32).contentShape(Rectangle())
        }.animation(reduce ? nil:.easeOut(duration:0.12),value:favorite).disabled(!desk.writable).help(star).accessibilityLabel(entry.actionLabel(star))
            .accessibilityAddTraits(favorite ? .isSelected:[])
        Button {
            let draft=entry.draft(in:desk,group:group)
            desk.pin(draft)
            if desk.current.contains(draft.id), desk.saveIssue==nil {accepted=UUID()}
        } label:{
            Image(systemName:accepted==nil ? "plus":"checkmark").contentTransition(.opacity).font(.system(size:14,weight:.bold)).foregroundStyle(style.onAccent)
                .frame(width:31,height:31).background(style.accent,in:Circle()).contentShape(Circle())
        }.help(add).disabled(!desk.writable || desk.arranging || desk.placement != nil)
            .accessibilityLabel(entry.actionLabel(add))
            .animation(reduce ? nil:.easeOut(duration:0.16),value:accepted)
            .task(id:accepted) {
                guard accepted != nil else{return}
                do {try await Task.sleep(for:.milliseconds(840))} catch {return}
                accepted=nil
            }
    }
}
