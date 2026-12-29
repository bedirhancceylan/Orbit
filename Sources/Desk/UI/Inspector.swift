import SwiftUI

struct Inspector: View {
    @ObservedObject var desk:Desktop
    @ObservedObject var tile:Tile
    @ObservedObject var feed:ForecastSession
    @ObservedObject var meter:MeterSession
    @ObservedObject var market:MarketSession
    @Environment(\.colorScheme) private var scheme
    init(desk:Desktop,tile:Tile){self.desk=desk;self.tile=tile;self.feed=tile.forecasts;self.meter=tile.meterSession;self.market=tile.market}
    private var existing:Bool {!tile.isPreview && desk.current.contains(tile.id)}
    var body:some View {
        VStack(spacing:0){
            HStack {
                Button{desk.editing=nil}label:{Image(systemName:"xmark.circle.fill").font(.title3)}.buttonStyle(.plain).foregroundStyle(.secondary).help(orbitText("Kapat","Close"))
                Text(tile.modeTitle).font(.headline).lineLimit(1)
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
                    Button{desk.togglePin(tile)}label:{Image(systemName:desk.board.pinned.contains(tile.id) ? "pin.fill":"pin")}.buttonStyle(.borderless).help("Orbit Hub")
                }
            }.padding(.horizontal,19).frame(height:56)
            Divider()
            ScrollView{
                VStack(alignment:.leading,spacing:14){
                    preview
                    if tile.inkDesign == .study {content}
                    if let (key,title)=tile.availableMode {
                        Picker(orbitText("Mod","Mode"),selection:Binding(get:{tile.mode},set:{tile.setMode($0)})){
                            Text(tile.panel?.name ?? "").tag("")
                            Text(title).tag(key)
                        }.labelsHidden().pickerStyle(.segmented)
                        .disabled(tile.timer.paused || tile.timer.running || tile.timer.ringing)
                    }
                    display
                    Divider()
                    if tile.inkDesign != .study {
                        VStack(alignment:.leading,spacing:9){
                            content
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }
                    properties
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
                }.padding(.horizontal,18).padding(.vertical,15).disabled(!desk.writable)
            }
            Divider()
            HStack{
                Button(orbitText("Konum seç","Choose position")){desk.beginPlacement(tile)}.disabled(!desk.canPlace(tile))
                Spacer()
                Button {
                    if existing {desk.editing=nil}
                    else {desk.pin(tile)}
                } label:{
                    Label(existing ? orbitText("Bitti","Done"):orbitText("Masaüstüne ekle","Add to desktop"),systemImage:existing ? "checkmark":"plus")
                }.buttonStyle(.borderedProminent).disabled(!desk.writable)
            }.padding(.horizontal,18).frame(height:56)
        }.background(scheme == .dark ? Color.rgb(0x1e202d):Color.rgb(0xf4f5fb)).task(id:tile.isPreview && tile.timer.running) {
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
    private var preview:some View {
        let fit=min(1.14,308/tile.size.width,189/tile.size.height)
        return ZStack {
            if tile.inkDesign == nil {TimerWaves()} else {Color.secondary.opacity(0.06)}
            Card(tile:tile.panel != nil || tile.isPreview ? tile:Tile(tile.record,preview:true))
                .scaleEffect(fit).frame(width:tile.size.width*fit,height:tile.size.height*fit)
                .allowsHitTesting(tile.kind.isTimer || tile.inkDesign != nil)
        }.frame(height:tile.size.height*fit+39).clipShape(RoundedRectangle(cornerRadius:17,style:.continuous))
        .overlay(alignment:.bottomTrailing){
            if tile.isPreview || tile.panel == nil {
                Text(tile.inkDesign == nil ? orbitText("Önizleme","Preview"):orbitText("Örnek görünüm","Preview")).font(.system(size:10)).foregroundStyle(tile.inkDesign == nil ? Color.white:Color.secondary).padding(.trailing,11).padding(.bottom,5)
            }
        }
    }
    private var display:some View {
        VStack(alignment:.leading,spacing:10) {
            if tile.supportsInk {
                Picker(orbitText("Kart yüzü","Face"),selection:Binding(get:{tile.inkDesign != nil},set:{active in
                    if active && tile.panel == .calendar {tile.setMode("upcoming")}
                    tile.options[InkDesign.key]=active ? "1":nil
                })) {
                    Text("Ink 01").tag(true)
                    Text(orbitText("Klasik","Classic")).tag(false)
                }.pickerStyle(.segmented).disabled(!tile.isPreview && (desk.positionLocked(tile) || desk.stack(for:tile.id) != nil))
            }
            if tile.inkDesign == nil {
            Picker(orbitText("Görünüm","Theme"),selection:Binding(get:{tile.finish.surface},set:{tile.followsStyle=false;tile.finish=$0})){
                ForEach(Finish.surfaces,id:\.self){Text($0.surfaceName).tag($0)}
            }.pickerStyle(.segmented).labelsHidden()
            }
            HStack {
                if tile.inkDesign != nil {Label("320 × 168 pt",systemImage:"aspectratio").foregroundStyle(.secondary)}
                else if tile.panel == .timer && !tile.isStudyMode {
                    Picker(orbitText("Boyut","Size"),selection:$tile.compact){
                        Text("1 × 1").tag(true);Text("2 × 1").tag(false)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:128)
                } else if let id=tile.panel {Label(id.sizes,systemImage:"aspectratio").foregroundStyle(.secondary)}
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
            case .timer: if tile.isStudyMode {FocusSettings(tile:tile,owner:desk)} else {TimerEditor(tile:tile)}
            case .calendar where tile.mode=="upcoming":UpcomingSettings(tile:tile)
            case .friends:
                Text(orbitText("Çalışan sayaçların günlük toplama otomatik eklenir.","Running timers count towards your daily total."))
                Button(orbitText("Günlük çalışma","Study history")){desk.showFocusHistory()}
                Button(orbitText("Hesap ve arkadaşlar","Account and friends")){desk.showCommunity()}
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
        else {Text(orbitText("İçerik ayarları masaüstündeki widget’ta.","Edit content on the desktop widget.")).foregroundStyle(.secondary)}
    }
}
