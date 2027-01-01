import SwiftUI

/// Fit inside the scroll viewport, never inside the whole window. The header,
/// footer and native title bar may consume much of a short display.
struct InspectorFit {
    static let insetX:CGFloat=CardLook.inset, insetY:CGFloat=16
    let scale:CGFloat
    let size:CGSize

    init(size:CGSize,viewport:CGSize) {
        let width=max(0,viewport.width-2*Self.insetX)
        let height=max(0,viewport.height-2*Self.insetY)
        scale=min(1,width/max(1,size.width),height/max(1,size.height))
        self.size=CGSize(width:size.width*scale,height:size.height*scale)
    }
}

struct Inspector:View {
    @ObservedObject var desk:Desktop
    @ObservedObject var tile:Tile
    var local=false
    @Environment(\.colorScheme) private var scheme
    private var style:ShellStyle {ShellStyle(scheme)}
    private var entry:CatalogEntry {CatalogEntry(tile)}
    private var busy:Bool {tile.timer.paused || tile.timer.running || tile.timer.ringing}
    private var stacked:Bool {desk.stack(for:tile.id) != nil}
    private var locked:Bool {desk.positionLocked(tile)}
    private func dismiss() {
        if local {desk.closeCardPanel(for:tile.id)}
        else {desk.editing=nil}
    }
    var body:some View {
        if tile.isPreview {
            GeometryReader {proxy in
                CatalogPreview(desk:desk,tile:tile,available:proxy.size)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        } else {
            VStack(spacing:0) {
                header
                Divider()
                ScrollView {
                    VStack(alignment:.leading,spacing:16) {
                        if tile.inkDesign != .gap,let (key,title)=tile.availableMode {
                            CardSegments(options:["",key],selection:tile.mode,title:{$0.isEmpty ? tile.panel?.name ?? "":title}) {tile.setMode($0)}
                                .disabled(busy).opacity(busy ? 0.5:1)
                                .accessibilityElement(children:.contain).accessibilityLabel(orbitText("Mod","Mode"))
                            if busy {
                                Text(orbitText("Modu değiştirmek için sayacı sıfırla.","Reset the timer to change mode."))
                                    .font(ShellStyle.note).foregroundStyle(style.muted)
                            }
                        }
                        if tile.panel != nil || tile.kind == .hourglass || tile.kind == .pomodoro {
                            VStack(alignment:.leading,spacing:12){content}.frame(maxWidth:.infinity,alignment:.leading)
                        } else {
                            appearance
                        }
                        if let note=connection {
                            ShellGroup(title:note.0) {
                                Text(note.1).fixedSize(horizontal:false,vertical:true).foregroundStyle(style.muted)
                            }
                        }
                    }
                    .padding(.horizontal,InspectorFit.insetX).padding(.vertical,InspectorFit.insetY)
                    .frame(maxWidth:.infinity,alignment:.leading)
                    .disabled(!desk.writable)
                    .environment(\.requestedDuration,local ? desk.durationRequest:nil)
                    .onGeometryChange(for:CGFloat.self){$0.size.height} action:{value in
                        if local,let panel=desk.cardPanel,panel.cardID==tile.id {panel.fit(body:value)}
                    }
                }
                Divider()
                HStack {
                    if let problem=desk.saveIssue {
                        Text(problem.saveMessage).font(ShellStyle.note).foregroundStyle(style.warning).lineLimit(2)
                        if problem.canRetry {
                            Button(orbitText("Tekrar dene","Retry")){desk.retrySave()}.disabled(desk.retryingSave)
                        }
                    }
                    Spacer(minLength:0)
                    Button(orbitText("Bitti","Done")){dismiss()}.buttonStyle(ShellButton(.primary))
                }.padding(.horizontal,InspectorFit.insetX).frame(height:55)
            }.onExitCommand {dismiss()}.background(style.window)
                .foregroundStyle(style.text).tint(style.accent)
        }
    }

    private var header:some View {
        let star=entry.isFavorite(desk.board)
        let pinned=desk.board.pinned.contains(tile.id)
        let starLabel=star ? orbitText("Favorilerden çıkar","Remove from favorites"):orbitText("Favorilere ekle","Add to favorites")
        let close=orbitText("Kapat","Close")
        let quick=orbitText("Hızlı erişim","Quick access")
        return HStack(spacing:4) {
            Button {dismiss()} label:{Image(systemName:"xmark")}.help(close).accessibilityLabel(close)
            VStack(alignment:.leading,spacing:2) {
                Text(orbitText("Kart ayarları","Card settings")).font(ShellStyle.note).foregroundStyle(style.muted)
                Text(tile.modeTitle).font(ShellStyle.section).lineLimit(2).minimumScaleFactor(0.82)
            }.frame(maxWidth:.infinity,alignment:.leading)
            Button {entry.toggleFavorite(in:desk)} label:{
                Image(systemName:star ? "star.fill":"star").foregroundStyle(star ? style.accent:style.muted)
            }.accessibilityLabel(starLabel).help(starLabel).disabled(!desk.writable)
            Button {desk.togglePin(tile)} label:{Image(systemName:pinned ? "pin.fill":"pin")}
                .help(quick).accessibilityLabel(quick).disabled(!desk.writable)
            Menu {
                operations
            } label:{Image(systemName:"ellipsis.circle").font(.system(size:18))}
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(orbitText("Diğer işlemler","More actions")).disabled(!desk.writable)
        }.padding(.horizontal,12).frame(height:61).buttonStyle(ShellButton(.icon))
    }

    @ViewBuilder private var operations:some View {
        if tile.panel != nil || tile.kind == .hourglass || tile.kind == .pomodoro {display}
        if locked {Text(orbitText("Konum kilitli","Position locked"))}
        if stacked {Text(orbitText("Yığında","In a stack"))}
        Toggle(orbitText("Konumu kilitle","Lock position"),isOn:Binding(get:{tile.locked},set:{desk.setPositionLocked(tile,$0)}))
        Button(orbitText("Konum seç","Choose position")){desk.beginPlacement(tile)}.disabled(!desk.canPlace(tile))
        Button(orbitText("Görünümü sıfırla","Reset appearance")){desk.useDefaults(tile)}.disabled(locked || stacked)
        Divider()
        Button(orbitText("Kopya oluştur","Duplicate")){desk.duplicate(tile)}
        if desk.current.contains(tile.id) {
            Button(orbitText("Bu profilden kaldır","Remove from this profile")){desk.detach(tile)}
        }
        Button(orbitText("Her yerden sil…","Delete from all profiles…"),role:.destructive){desk.remove(tile)}
    }

    /// A tool has no settings but these, so they stand in the panel. Other cards keep them in the menu.
    private var appearance:some View {
        ShellGroup(title:orbitText("Görünüm","Appearance")) {
            if tile.inkDesign == nil {
                ShellFinishPicker(selection:Binding(get:{tile.finish.surface},set:{tile.followsStyle=false;tile.finish=$0}))
                Divider()
            }
            ShellScalePicker(selection:tile.scale) {value in tile.followsScale=false;tile.scale=value}
                .disabled(locked || stacked)
            if tile.panel == nil {
                Divider()
                let accent=orbitText("Vurgu","Accent")
                ShellRow(title:accent) {
                    Picker(accent,selection:$tile.accent) {
                        ForEach(Accent.allCases,id:\.self){Text($0.title).tag($0)}
                    }.labelsHidden()
                }
            }
        }
    }
    @ViewBuilder private var display:some View {
        if tile.supportsInk && tile.inkDesign != .gap && tile.inkDesign != .lens {
            Picker(orbitText("Kart yüzü","Face"),selection:Binding(get:{tile.inkDesign != nil},set:{active in
                if tile.panel == .clock {tile.options["orbitMode"]=active ? "overlap":nil}
                if active && tile.panel == .calendar {tile.setMode("upcoming")}
                tile.options[InkDesign.key]=active ? "1":nil
            })) {
                Text(orbitText("Siyah","Black")).tag(true)
                Text(orbitText("Klasik","Classic")).tag(false)
            }.disabled(locked || stacked)
        }
        if tile.inkDesign == nil {
            Picker(orbitText("Görünüm","Theme"),selection:Binding(get:{tile.finish.surface},set:{tile.followsStyle=false;tile.finish=$0})) {
                ForEach(Finish.surfaces,id:\.self){Text($0.surfaceName).tag($0)}
            }
        }
        Picker(orbitText("Ölçek","Scale"),selection:Binding(get:{tile.scale},set:{tile.followsScale=false;tile.scale=$0})) {
            ForEach(Array(Set(Metrics.scales+[tile.scale])).sorted(),id:\.self){value in
                Text(OrbitFormat.current.percent(value*100)).tag(value)
            }
        }.disabled(locked || stacked)
        if tile.panel == nil {
            Picker(orbitText("Vurgu","Accent"),selection:$tile.accent) {
                ForEach(Accent.allCases,id:\.self){Text($0.title).tag($0)}
            }
        }
    }
    private var connection:(String,String)? {
        let privacy=orbitText("Gizlilik","Privacy"),link=orbitText("Bağlantı","Connection")
        switch tile.panel {
        case .calendar where tile.mode=="upcoming" && tile.campusAgenda.calendarID != nil:
            return (privacy,orbitText("Takvim yalnız okunur.","Calendar access is read-only."))
        case .clipboard:return (privacy,orbitText("Pano geçmişi bu Mac’te tutulur.","Clipboard history stays on this Mac."))
        case .air:return (link,"CAMS · Open-Meteo · CC BY 4.0")
        case .weather:return (link,"Open-Meteo · CC BY 4.0")
        case .radar:return (link,"RainViewer · Apple Maps")
        case .currency:return (link,"ECB")
        case .stock:return (link,"Yahoo Finance")
        default:return nil
        }
    }
    @ViewBuilder var content:some View {
        if let id=tile.panel {
            switch id {
            case .timer where tile.inkDesign == .gap:InkGapSettings(tile:tile)
            case .timer: if tile.isStudyMode {FocusSettings(tile:tile,owner:desk)} else {TimerEditor(tile:tile)}
            case .calendar where tile.mode=="upcoming":UpcomingSettings(tile:tile)
            case .friends:
                Text(orbitText("Çalışan sayaçların günlük toplama otomatik eklenir.","Running timers count towards your daily total."))
                Button(orbitText("Günlük çalışma","Study history")){desk.showFocusHistory()}
                Button(orbitText("Yakınlar ve hesap…","Close friends and account…")){desk.showPeersPanel()}
            case .clock where tile.inkDesign == .overlap:InkOverlapSettings(tile:tile)
            case .files where tile.inkDesign == .lens:
                Label(orbitText("Yerel metin tanıma","Local text recognition"),systemImage:"text.viewfinder").font(.headline)
                Text(orbitText("Karta bir görsel veya kopyalamaya izin veren bir PDF bırak. Tanınan metin yalnızca Kopyala’ya bastığında panoya gider.",
                               "Drop an image or a PDF that allows copying. Text reaches the clipboard only when you choose Copy."))
                    .fixedSize(horizontal:false,vertical:true)
            case .limits:LimitSettings(tile:tile)
            case .three:ThreeSettings(tile:tile)
            case .shuttle:ShuttleSettings(tile:tile)
            case .desk:DeskPowerSettings(tile:tile)
            case .weather,.air,.radar:ForecastSettings(tile:tile,id:id)
            case .system,.batteries,.activity,.cpu,.storage,.network,.devices,.caffeine:MeterSettings(tile:tile,id:id)
            default:PersonalSettings(tile:tile,id:id)
            }
        } else if tile.kind == .hourglass {TimerEditor(tile:tile)}
        else if tile.kind == .pomodoro {PhaseEditor(tile:tile)}

    }
}

/// The raw value is what the record keeps. It is Turkish and never shown as it is.
extension Accent {
    var title:String {
        switch self {
        case .blue:return orbitText("Gökyüzü","Sky")
        case .violet:return orbitText("Leylak","Lilac")
        case .sea:return orbitText("Deniz","Sea")
        case .rose:return orbitText("Mercan","Coral")
        case .gold:return orbitText("Bal","Honey")
        }
    }
}
