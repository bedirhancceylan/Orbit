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
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        let layout=CatalogColumns(width:width,count:entries.count)
        LazyVGrid(columns:layout.items,alignment:.leading,spacing:20) {
            ForEach(entries) {entry in
                CatalogCell(desk:desk,entry:entry,group:group,edge:layout.edge,
                            selected:entry==selection || entry.matches(desk.editing)).id(entry)
            }
        }
        // A card that the next letter of a search still finds goes to its new place, so nobody has to look for it again.
        .animation(CardLook.motion(.change,reduced:reduced),value:entries)
        .frame(width:layout.span,alignment:.leading).frame(maxWidth:.infinity,alignment:.leading)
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
    /// Counts how often this card went to the desktop.
    var sent=0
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
            .background { if !paint {shape.fill(Color.rgb(CardLook.ground))} }
            .overlay(shape.strokeBorder(selected ? style.accent:hovered ? style.muted:style.edge,lineWidth:selected ? 2:1))
            // The pointer lifts a card by one step. Only the strength of its shadow changes, so no blur is drawn again.
            .shadow(color:.black.opacity(hovered ? 0.36:0),radius:12,y:8)
            .offset(y:hovered && !reduced ? -4:0)
            .contentShape(Rectangle())
            .animation(CardLook.motion(.change,reduced:reduced),value:hovered)
            .keyframeAnimator(initialValue:CatalogDeparture(),trigger:sent) {card,now in
                card.scaleEffect(now.scale).offset(y:now.lift).opacity(now.light)
            } keyframes:{_ in
                KeyframeTrack(\.lift) {
                    LinearKeyframe(-24.0,duration:0.2,timingCurve:CatalogDeparture.curve)
                    MoveKeyframe(0.0)
                }
                KeyframeTrack(\.light) {
                    LinearKeyframe(0.0,duration:0.2,timingCurve:CatalogDeparture.curve)
                    LinearKeyframe(1.0,duration:0.24,timingCurve:CatalogDeparture.curve)
                }
                KeyframeTrack(\.scale) {
                    LinearKeyframe(1.03,duration:0.2,timingCurve:CatalogDeparture.curve)
                    MoveKeyframe(0.96)
                    LinearKeyframe(1.0,duration:0.24,timingCurve:CatalogDeparture.curve)
                }
            }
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

/// A card that goes to the desktop rises out of its place. Then the next example lies there.
private struct CatalogDeparture {
    static let curve=UnitCurve.bezier(startControlPoint:.init(x:0.23,y:1),endControlPoint:.init(x:0.32,y:1))
    var lift=0.0,light=1.0,scale=1.0
}

/// A new theme, face or language builds a new example.
private struct CatalogLook:Hashable {
    let entry:CatalogEntry
    let finish:Finish
    let accent:Accent
    let mode:String
    let english:Bool
    init(_ tile:Tile) {
        entry=CatalogEntry(tile)
        finish=tile.finish
        accent=tile.accent
        mode=tile.mode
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
    @State private var sent=0
    @FocusState private var focused:Bool
    @Environment(\.colorScheme) private var scheme
    private func draft()->Tile {entry.draft(in:desk,group:group)}
    var body:some View {
        let look=draft()
        VStack(alignment:.leading,spacing:8) {
            CatalogButton(desk:desk,key:"thumbnail."+entry.dragKey,source:draft) {
                CatalogIllustration(size:look.size,radius:look.cardRadius,source:draft,key:entry.dragKey,
                                    edge:edge,selected:selected || focused,sent:sent)
                    .id(CatalogLook(look))
            }.focused($focused)
                .accessibilityLabel(entry.actionLabel(orbitText("önizleme","preview")))
                .accessibilityAddTraits(selected ? .isSelected:[])
            HStack(spacing:4) {
                CatalogButton(desk:desk,key:entry.dragKey+".title",source:draft) {
                    Text(entry.name).font(ShellStyle.action).foregroundStyle(ShellStyle(scheme).text)
                        .multilineTextAlignment(.leading).lineLimit(2)
                        .fixedSize(horizontal:false,vertical:true)
                        .frame(maxWidth:.infinity,minHeight:32,alignment:.leading).contentShape(Rectangle())
                }.focusable(false).accessibilityHidden(true)
                CatalogActions(desk:desk,entry:entry,group:group) {sent+=1}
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
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        let layout=CatalogColumns(width:width,count:tiles.count)
        LazyVGrid(columns:layout.items,alignment:.leading,spacing:20) {
            ForEach(tiles){tile in
                SavedGalleryCell(desk:desk,tile:tile,current:current,edge:layout.edge,selected:selected==tile.id)
                    .id(tile.id)
            }
        }
        .animation(CardLook.motion(.change,reduced:reduced),value:tiles.map(\.id))
        .frame(width:layout.span,alignment:.leading).frame(maxWidth:.infinity,alignment:.leading)
    }
}

private struct SavedGalleryCell:View {
    @ObservedObject var desk:Desktop
    @ObservedObject var tile:Tile
    let current:Bool
    let edge:CGFloat
    let selected:Bool
    @FocusState private var focused:Bool
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let key="placed."+tile.id.uuidString
        let show=orbitText("Karta git","Show card")
        let add=orbitText("Bu profile ekle","Add to this profile")
        let pin=orbitText("Hızlı erişim","Quick access")
        VStack(alignment:.leading,spacing:8) {
            CatalogButton(desk:desk,key:key,source:{tile}) {
                CatalogIllustration(size:tile.size,radius:tile.cardRadius,source:{tile.example},key:key,
                                    edge:edge,selected:selected || focused)
                    .id(CatalogLook(tile))
            }.focused($focused).accessibilityLabel(tile.shownTitle+", "+(current ? show:add))
            HStack(spacing:4) {
                VStack(alignment:.leading,spacing:2) {
                    Text(tile.shownTitle).font(ShellStyle.action).lineLimit(2)
                    Group {
                        if current && desk.preferences.hidden {Text(orbitText("Gizli","Hidden"))}
                        else if current && desk.stack(for:tile.id) != nil {Text(orbitText("Yığında","In a stack"))}
                    }.font(ShellStyle.note).foregroundStyle(ShellStyle(scheme).muted)
                }.frame(maxWidth:.infinity,alignment:.leading)
                if current {
                    Button {desk.togglePin(tile)} label:{
                        Image(systemName:desk.board.pinned.contains(tile.id) ? "pin.fill":"pin")
                    }.buttonStyle(ShellButton(.icon)).help(pin).accessibilityLabel(pin).disabled(!desk.writable)
                    Button(show){desk.openStoredCard(tile)}.buttonStyle(ShellButton()).disabled(tile.covered)
                        .help(tile.covered ? Desktop.coveredNote:"")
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
    /// The card is on the desktop now. A key needs no gesture for it.
    var sent:()->Void={}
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
                .foregroundStyle(favorite ? style.accent:style.muted)
        }.buttonStyle(ShellButton(.icon)).animation(CardLook.motion(.change,reduced:reduce),value:favorite).disabled(!desk.writable).help(star).accessibilityLabel(entry.actionLabel(star))
            .accessibilityAddTraits(favorite ? .isSelected:[])
        Button {
            let draft=entry.draft(in:desk,group:group)
            desk.pin(draft)
            if desk.current.contains(draft.id), desk.saveIssue==nil {
                accepted=UUID()
                if !reduce,!CatalogPage.keyed {sent()}
            }
        } label:{
            ZStack {
                Image(systemName:"plus").font(.system(size:14,weight:.medium)).opacity(accepted==nil ? 1:0)
                CheckMark().trim(from:0,to:accepted==nil ? 0:1)
                    .stroke(style.accent,style:.init(lineWidth:2,lineCap:.round,lineJoin:.round)).frame(width:12,height:10)
            }.foregroundStyle(style.accent)
        }.buttonStyle(ShellButton()).help(add).disabled(!desk.writable || desk.arranging || desk.placement != nil)
            .accessibilityLabel(entry.actionLabel(add))
            .animation(CardLook.motion(.arrive,reduced:reduce),value:accepted)
            .task(id:accepted) {
                guard accepted != nil else{return}
                do {try await Task.sleep(for:.milliseconds(840))} catch {return}
                accepted=nil
            }
    }
}
