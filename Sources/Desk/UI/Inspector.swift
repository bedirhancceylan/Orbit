import SwiftUI

/// Fit inside the scroll viewport, never inside the whole window. The header,
/// footer and native title bar may consume much of a short display.
struct InspectorFit {
    static let insetX:CGFloat=18, insetY:CGFloat=15
    let scale:CGFloat
    let size:CGSize

    init(size:CGSize,viewport:CGSize) {
        let width=max(0,viewport.width-2*Self.insetX)
        let height=max(0,viewport.height-2*Self.insetY)
        scale=min(1,width/max(1,size.width),height/max(1,size.height))
        self.size=CGSize(width:size.width*scale,height:size.height*scale)
    }
}

struct Inspector: View {
    @ObservedObject var desk:Desktop
    @ObservedObject var tile:Tile
    @ObservedObject var feed:ForecastSession
    @ObservedObject var meter:MeterSession
    @ObservedObject var market:MarketSession
    @Environment(\.colorScheme) private var scheme
    let local:Bool
    private func dismiss() {
        if local {desk.closeCardPanel(for:tile.id)}
        else {desk.editing=nil}
    }
    init(desk:Desktop,tile:Tile,local:Bool=false){self.local=local;self.desk=desk;self.tile=tile;self.feed=tile.forecasts;self.meter=tile.meterSession;self.market=tile.market}
    private var existing:Bool {!tile.isPreview && desk.current.contains(tile.id)}
    var body:some View {
        VStack(spacing:0){
            HStack {
                Button{dismiss()}label:{Image(systemName:"xmark.circle.fill").font(.title3)}.buttonStyle(.plain).foregroundStyle(.secondary).help(orbitText("Kapat","Close"))
                Text(tile.modeTitle).font(.system(size:16,weight:.semibold)).lineLimit(1)
                Spacer()
                if let design=tile.inkDesign {
                    let entry=CatalogEntry.ink(design)
                    favoriteButton(entry.isFavorite(desk.board)) {entry.toggleFavorite(in:desk)}
                } else if let id=tile.panel {
                    favoriteButton(desk.board.favorites.contains(id)) {desk.toggleFavorite(id)}
                } else if tile.kind.canFavoriteAsTool {
                    favoriteButton(desk.board.toolFavorites?.contains(tile.kind)==true) {desk.toggleToolFavorite(tile.kind)}
                }
                if !tile.isPreview {
                    Button{desk.togglePin(tile)}label:{Image(systemName:desk.board.pinned.contains(tile.id) ? "pin.fill":"pin")}.buttonStyle(.borderless).help(orbitText("Hızlı erişim","Quick access"))
                }
            }.padding(.horizontal,19).frame(height:51)
            Divider()
            GeometryReader { viewport in
                ScrollView{
                    VStack(alignment:.leading,spacing:14){
                        if !local {preview(in:viewport.size)}
                        if tile.inkDesign != .gap, let (key,title)=tile.availableMode {
                            Picker(orbitText("Mod","Mode"),selection:Binding(get:{tile.mode},set:{tile.setMode($0)})){
                                Text(tile.panel?.name ?? "").tag("")
                                Text(title).tag(key)
                            }.labelsHidden().pickerStyle(.segmented)
                            .disabled(tile.timer.paused || tile.timer.running || tile.timer.ringing)
                        }
                        if tile.panel == .timer && (tile.timer.paused || tile.timer.running || tile.timer.ringing) && tile.inkDesign != .gap {
                            Text(orbitText("Modu değiştirmek için sayacı sıfırla.","Reset the timer to change mode."))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        VStack(alignment:.leading,spacing:10){content}
                            .frame(maxWidth:.infinity,alignment:.leading)
                            .environment(\.requestedDuration,local ? desk.durationRequest:nil)
                        Divider()
                        if tile.panel == nil && !tile.kind.isTimer && tile.kind != .pomodoro {display}
                        else {DisclosureGroup(orbitText("Görünüm ve konum","Appearance and position")) {
                            display.padding(.top,10)
                        }}
                        if tile.panel != nil {
                            DisclosureGroup(orbitText("Bilgi ve izinler","Information and permissions")){
                                properties.padding(.top,8)
                            }
                        }
                        if !tile.isPreview {
                            HStack {
                                Button(orbitText("Kopyasını oluştur","Make a copy")){desk.duplicate(tile)}
                                Spacer()
                                Menu(orbitText("Kaldır","Remove")){
                                    if existing {Button(orbitText("Bu profilden kaldır","Remove from profile")){desk.detach(tile)}}
                                    Button(orbitText("Tüm profillerden sil…","Delete from all profiles…"),role:.destructive){desk.remove(tile)}
                                }.fixedSize()
                            }
                        }
                    }.padding(.horizontal,InspectorFit.insetX).padding(.vertical,InspectorFit.insetY).disabled(!desk.writable)
                }
            }
            Divider()
            HStack{
                Button(orbitText("Konum seç","Choose position")){desk.beginPlacement(tile)}.disabled(!desk.canPlace(tile))
                Spacer()
                Button {
                    if local || existing {dismiss()}
                    else {desk.pin(tile)}
                } label:{
                    Label(local || existing ? orbitText("Bitti","Done"):orbitText("Masaüstüne ekle","Add to desktop"),systemImage:local || existing ? "checkmark":"plus")
                }.buttonStyle(.borderedProminent).disabled(!existing && !desk.writable)
            }.padding(.horizontal,18).frame(height:56)
        }.onExitCommand {dismiss()}.background(scheme == .dark ? Color.rgb(0x222529):Color.rgb(0xf8f9f7)).task(id:tile.isPreview && tile.timer.running) {
            guard tile.isPreview,tile.panel == .timer else{return}
            while tile.timer.running && !Task.isCancelled {
                do {try await Task.sleep(for:.milliseconds(250))} catch{return}
                if tile.timer.remaining(at:.now)<=0 {tile.timer.silence()}
            }
        }
    }
    private func favoriteButton(_ selected:Bool,action:@escaping ()->Void)->some View {
        let title=selected ? orbitText("Favorilerden çıkar","Remove from favorites") : orbitText("Favorilere ekle","Add to favorites")
        return Button(action:action) {
            Image(systemName:selected ? "star.fill":"star")
                .frame(width:24,height:24).contentShape(Rectangle())
        }.buttonStyle(.borderless).help(title).accessibilityLabel(title).disabled(!desk.writable)
    }
    private func preview(in viewport:CGSize)->some View {
        let fit=InspectorFit(size:tile.size,viewport:viewport)
        let sample=tile.panel != nil || tile.isPreview ? tile:Tile(tile.record,preview:true)
        return Card(tile:sample,shadow:false)
            .allowsHitTesting(tile.kind.isTimer || tile.inkDesign != nil)
            .frame(width:tile.size.width,height:tile.size.height)
            .background {
                if tile.inkDesign == nil {
                    Color.rgb(0x25313b).clipShape(RoundedRectangle(cornerRadius:tile.panel == nil ? 29:tile.cardRadius,style:.continuous))
                }
            }
            .scaleEffect(fit.scale)
            .frame(width:fit.size.width,height:fit.size.height)
            .frame(maxWidth:.infinity)
    }
    private var display:some View {
        VStack(alignment:.leading,spacing:10) {
            if tile.supportsInk && tile.inkDesign != .gap && tile.inkDesign != .lens {
                Picker(orbitText("Kart yüzü","Face"),selection:Binding(get:{tile.inkDesign != nil},set:{active in
                    if tile.panel == .clock {tile.options["orbitMode"]=active ? "overlap":nil}
                    if active && tile.panel == .calendar {tile.setMode("upcoming")}
                    tile.options[InkDesign.key]=active ? "1":nil
                })) {
                    Text(orbitText("Siyah","Black")).tag(true)
                    Text(orbitText("Klasik","Classic")).tag(false)
                }.pickerStyle(.segmented).disabled(!tile.isPreview && (desk.positionLocked(tile) || desk.stack(for:tile.id) != nil))
            }
            if tile.inkDesign == nil {
            Picker(orbitText("Görünüm","Theme"),selection:Binding(get:{tile.finish.surface},set:{tile.followsStyle=false;tile.finish=$0})){
                ForEach(Finish.surfaces,id:\.self){Text($0.surfaceName).tag($0)}
            }.pickerStyle(.segmented).labelsHidden()
            }
            HStack {
                if tile.inkDesign == nil && tile.panel == .timer && !tile.isStudyMode {
                    Picker(orbitText("Boyut","Size"),selection:$tile.compact){
                        Text("1 × 1").tag(true);Text("2 × 1").tag(false)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:128)
                }
                Spacer()
                Picker(orbitText("Ölçek","Scale"),selection:Binding(get:{tile.scale},set:{tile.followsScale=false;tile.scale=$0})) {
                    ForEach(Array(Set(Metrics.scales+[tile.scale])).sorted(),id:\.self){Text("%\(Int(($0*100).rounded()))").tag($0)}
                }.fixedSize()
            }
            HStack {
                Toggle(orbitText("Konumu kilitle","Lock position"),isOn:Binding(get:{tile.locked},set:{desk.setPositionLocked(tile,$0)}))
                Spacer()
                Button(orbitText("Varsayılanlar","Defaults")){desk.useDefaults(tile)}.buttonStyle(.link)
            }
            if tile.panel == nil {Picker(orbitText("Vurgu","Accent"),selection:$tile.accent){ForEach(Accent.allCases,id:\.self){Text($0.rawValue).tag($0)}}}
        }
    }
    private var properties:some View {
        VStack(alignment:.leading,spacing:7){
            LabeledContent(orbitText("Veri kaynağı","Data source"),value:source.0)
            LabeledContent(orbitText("Durum","Status"),value:status)
            LabeledContent(orbitText("İzin","Permission"),value:source.1)
            LabeledContent(orbitText("Son güncelleme","Last update"),value:stamp)
        }.frame(maxWidth:.infinity,alignment:.leading).font(.callout).padding(12).background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:13))
    }
    private var status:String {
        if !tile.isPreview && tile.panel == .three {
            if tile.studySession.authorization != nil {return orbitText("İzin gerekli","Permission required")}
            if tile.studySession.connected {return orbitText("Bağlı","Connected")}
        }
        return tile.stateLabel
    }
    private var stamp:String {
        if tile.isPreview {return "—"}
        if !meter.stamp.isEmpty {return meter.stamp}
        if tile.panel == .shuttle || tile.mode=="upcoming" {return tile.campusUpdateText}
        if let raw=tile.options["pDownload"],let seconds=Double(raw),seconds.isFinite {
            return Date(timeIntervalSince1970:seconds).formatted(date:.abbreviated,time:.shortened)
        }
        return feed.stamp.isEmpty ? "—":feed.stamp
    }
    private var source:(String,String) {
        let none=orbitText("Gerekmez","None"),network=orbitText("İsteğe bağlı ağ","Optional network")
        switch tile.panel {
        case .air:return ("CAMS · Open-Meteo",network)
        case .weather:return ("Open-Meteo",network)
        case .radar:return ("RainViewer · Apple Maps",network)
        case .limits:return (tile.limitProvider.name,network)
        case .three:return ("Orbit · Reminders",orbitText("İsteğe bağlı","Optional"))
        case .friends:return ("Orbit",orbitText("Paylaşım isteğe bağlı","Optional sharing"))
        case .shuttle:return ("Sabancı · Orbit",orbitText("Bildirim isteğe bağlı","Optional alerts"))
        case .calendar where tile.mode=="upcoming":return ("Orbit · ICS · EventKit",orbitText("Takvim isteğe bağlı","Optional calendar"))
        case .audio:return ("Core Audio",orbitText("Denetim isteğe bağlı","Optional control"))
        case .music:return ("Music · Spotify",orbitText("Otomasyon","Automation"))
        case .files:return ("Finder",orbitText("Seçilen dosyalar","Selected files"))
        case .clipboard:return ("NSPasteboard",orbitText("Açık onay","Opt in"))
        case .timer:return ("Orbit",orbitText("Bildirim isteğe bağlı","Optional alerts"))
        case .currency:return ("ECB",network)
        case .stock:return ("Yahoo Finance",network)
        default:return (tile.panel == nil ? "Orbit":"macOS",none)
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
