import SwiftUI

enum InkDesign: String, CaseIterable, Identifiable {
    case tasks, study, upcoming, today, timer, battery, rain, music, cpu, shuttle, limits, network, shelf, gap, lens, overlap
    static let work:[Self]=[.tasks,.study,.upcoming,.today]
    var id: Self {self}
    static let size=WidgetSize.wide.size
    var widgetSize:WidgetSize {self == .today ? .square:.wide}
    var cardSize:CGSize {widgetSize.size}
    var name:String {orbitText(names.0,names.1)}
    var names:(String,String) {
        switch self {
        case .overlap:return ("Ortak Saat","Shared Hours")
        case .lens:return ("Metin Merceği","Text Lens")
        case .gap:return ("Nova","Nova")
        case .shelf:return ("Dosya İskelesi","File Dock")
        case .tasks:return ("Bugünün Üçü · kitaplar","Today’s Three · Books")
        case .upcoming:return ("Sıradaki ve teslimler","Upcoming & Deadlines")
        case .today:return ("Bugünkü çalışma","Study Today")
        case .timer:return ("Kadranlı sayaç","Dial Timer")
        case .battery:return ("Pil","Battery")
        case .rain:return ("Yağış tahmini","Rain Forecast")
        case .music:return ("Müzik","Music Player")
        case .study:return ("Ders Odak","Study Focus")
        case .cpu:return ("CPU ve bellek","CPU & Memory · Cores")
        case .shuttle:return ("Kampüs servisi","Campus Shuttle")
        case .limits:return ("AI sınırları · halkalar","AI Limits · Rings")
        case .network:return ("Ağ trafiği · bit","Network Traffic · Bits")
        }
    }

    // Isolated, deterministic catalog artwork. Never applied to a Record.
    var sample: InkState {
        switch self {
        case .overlap:return .overlap
        case .lens:return .lens
        case .gap:return .gap
        case .shelf:return .shelf
        case .tasks:return .tasks([.init(title:orbitText("Raporu yaz","Write report"),course:orbitText("Fizik","Physics")),
                                   .init(title:orbitText("Problem seti","Problem set"),course:orbitText("Matematik","Mathematics")),
                                   .init(title:orbitText("Notları düzenle","Organize notes"),course:"",done:true)])
        case .upcoming:return .upcoming(.init(title:orbitText("Fizik dersi","Physics"),stamp:OrbitFormat.current.time(Date(timeIntervalSince1970:52_200),zone:.gmt),detail:orbitText("30 dk kaldı","30 min left"),position:0.5,page:1,count:3))
        case .today:return .today(.sample)
        case .timer:return .timer(left:876,total:1500,running:true,caption:orbitText("25 dk","25 min"),study:false,rest:false,canSet:false)
        case .battery:return .battery(0.74,charging:true,plugged:true)
        case .rain:
            let weather=ForecastExamples.weather,samples=weather.hourlyRain
            return .rain(samples.map(\.hour),samples.map(\.mm),selected:4,calm:weather.calmHour)
        case .music:return MusicPresentation.inkSample
        case .study:return .timer(left:1500,total:1500,running:false,caption:orbitText("Serbest odak","Free focus"),study:true,rest:false,canSet:true)
        case .cpu:return .cpu(0.43,[0.89,0.34,0.2,0.51,0.35,0.62,0.5,0.39,0.69,0.22,0.78,0.12],"10,0 / 16 GB",0.625,frozen:false)
        case .shuttle:return .shuttle("Kadıköy",orbitText("12 dk","12 min"),0.6,scheduled:true,note:CampusPlan.Window.departs(CampusClock.date(2026,12,28,18,30)))
        case .limits:
            return .limits([
                .init(label:orbitText("5 saat","5 hours"),remaining:68,renewal:nil,countdown:orbitText("39 dk","39 min")),
                .init(label:orbitText("Haftalık","Weekly"),remaining:42,renewal:nil,countdown:orbitText("12 sa 5 dk","12 h 5 min"))
            ])
        case .network:return .network(.example)
        }
    }
}

struct InkQuota {
    /// The provider, the period and which way the share counts.
    var spoken:String {
        let share:String? = refreshing ? nil:LimitWindowDisplay.left(remaining) ?? LimitWindowDisplay.percentage(remaining)
        return [provider.name,label,share,renewal].compactMap{$0}.joined(separator:", ")
    }
    var label:String
    var remaining:Double?
    var renewal:String?
    var window:Int?=nil
    var refreshing=false
    var countdown:String?=nil
    var age:String?=nil
    var cycleEnd:Date?=nil
    var provider:LimitProvider = .codex
    var busy=false
}

enum InkState {
    case shelf, gap, lens, overlap
    case tasks([InkTask])
    case upcoming(InkEvent)
    case today(InkDay)
    case timer(left:Double,total:Double,running:Bool,caption:String,study:Bool,rest:Bool,canSet:Bool)
    case battery(Double,charging:Bool,plugged:Bool)
    case rain([String],[Double?],selected:Int,calm:Int?=nil)
    case music(String,String,playing:Bool,position:Double?,canSeek:Bool)
    case cpu(Double,[Double],String,Double?,frozen:Bool)
    /// Route with the time to leave, what is left until then, and the departure of the timetable or why it changed.
    case shuttle(String,String,Double,scheduled:Bool,note:String?=nil)
    case limits([InkQuota])
    case network(NetworkTrafficFrame)
    case empty(InkDesign,String,action:String?)
    var moves:Bool {
        switch self {
        case let .timer(left,_,running,_,_,rest,_):return running && left>0 && !rest
        case let .music(_,_,playing,_,_):return playing
        case let .battery(value,charging,_):return charging && value<1
        case let .rain(_,values,_,_):return values.contains{($0 ?? 0)>0}
        // Discrete readings animate once on change and own no running clock.
        case .limits,.shuttle:return false
        default:return false
        }
    }
    func demoFrame(_ elapsed:Double)->Self {
        guard case let .timer(left,total,true,caption,study,rest,canSet)=self else{return self}
        return .timer(left:left-elapsed.truncatingRemainder(dividingBy:max(1,left)),total:total,running:true,
                      caption:caption,study:study,rest:rest,canSet:canSet)
    }
    func animate(visible:Bool,reduced:Bool)->Bool {visible && !reduced && moves}
}

enum InkAction {
    case startTask(Int,Int?), resumeTask(Int), mark(Int), finish, shortBreak, minutes(Int)
    case toggle, reset, configure, previous, next, setTime(Double), seek(Double), hour(Int), freeze, route
}

/// Draws again for every step of an arrival.
private struct InkArrivingArt<Art:View>:View,Animatable {
    var run:Double
    @ViewBuilder let art:(Double)->Art
    var animatableData:Double {get {run} set {run=newValue}}
    var body:some View {art(run)}
}

struct InkSurface: View {
    #if ORBIT_INK_QA
    static var painted:((Double,Double)->Void)?
    #endif
    typealias C=InkColor
    let state:InkState
    var time:Double=0.65
    var focusID:UUID?=nil
    var animatedAt:Date?=nil
    var forecastTile:Tile?=nil
    var action:(InkAction)->Void = {_ in}
    @Environment(\.inkShowcaseActive) private var active
    @Environment(\.inkLiveTransitions) private var transitions
    @Environment(\.inkResting) private var resting
    @State private var revealed=Set<Int>()
    @State private var hoveredQuota:Int?
    private var showRecordLayer:Bool {
        if case .music=state {return transitions}
        return false
    }
    @FocusState private var focusControl:Bool
    @FocusState private var rainFocus:Bool
    @State private var dialStart:Double?
    private func clock(_ left:Double)->String {
        let s=max(0,Int(ceil(left)))
        if s>=3600 {return String(format:"%d:%02d:%02d",s/3600,s/60%60,s%60)}
        return String(format:"%02d:%02d",s/60,s%60)
    }
    private func label(_ text:String,_ x:Double,_ y:Double,_ width:Double,_ size:Double,_ color:Color=C.white,_ align:Alignment = .leading)->some View {
        Text(text).font(.system(size:size,weight:.medium)).monospacedDigit()
            .tracking(size>27 ? -1.15:0).lineLimit(1).minimumScaleFactor(0.57)
            .foregroundStyle(color).frame(width:width,alignment:align).position(x:x+width/2,y:y)
    }
    private func control(_ icon:String,_ title:String,_ x:Double,_ y:Double,_ width:Double,_ fg:Color,_ bg:Color,_ event:InkAction)->some View {
        Button {action(event)} label:{
            Image(systemName:icon).font(.system(size:18,weight:.bold)).foregroundStyle(fg)
                .frame(width:width,height:36).background(bg,in:Capsule())
                .frame(minWidth:44,minHeight:44).contentShape(Rectangle())
        }.keyboardRest(resting).accessibilityLabel(title).help(title).position(x:x,y:y)
    }
    // Compensate for the folded petal radius in the supplied artwork.
    // Progress still comes directly from the same clock as the countdown.
    static func bloomRect(_ p:Double)->CGRect {
        func smooth(_ value:Double)->Double {
            let u=min(1,max(0,value))
            return u*u*(3-2*u)
        }
        let bud=0.33+0.645*smooth(p/0.69)+0.025*p
        let radius=bud*(0.70+0.30*smooth((p-0.345)/0.324))
        let scale=(0.78+0.22*p)/radius*InkDrawing.bloom,x=Double(InkDrawing.dial.x),y=Double(InkDrawing.dial.y)
        return CGRect(x:x-73*scale,y:y-75*scale,width:146*scale,height:150*scale)
    }
    /// The dial and the flower are drawn up to their value once, when the card comes to the desktop.
    @ViewBuilder private var art:some View {
        switch state {
        case .timer,.music:Arriving(ready:true) {run in InkArrivingArt(run:run) {drawing($0)}}
        default:drawing(1)
        }
    }
    private func drawing(_ run:Double)->some View {
        Canvas { ctx,_ in
            let d=InkDrawing(ctx:ctx,time:time)
            switch state {
            case let .timer(left,total,running,_,study,rest,_):
                #if ORBIT_INK_QA
                if animatedAt == nil {Self.painted?(left,time)}
                #endif
                let fraction=min(1,max(0,left/max(total,1)))
                if study {
                    guard animatedAt == nil else{return}
                    let p=(rest ? 1:1-fraction)*CardArrival.share(run)
                    InkArtwork.bloom(&ctx,in:Self.bloomRect(p),time:time,progress:p)
                } else {d.dial(left:left,fraction:fraction*CardArrival.share(run),running:running,needle:animatedAt == nil)}
            case let .battery(level,charging,_):d.battery(level:level,charging:animatedAt == nil && charging && level<1)
            case let .rain(_,values,selected,calm):d.rain(values,selected:selected,calm:calm,highlight:!transitions)
            case let .music(_,_,playing,position,_):
                if animatedAt == nil && !showRecordLayer {InkArtwork.vinyl(&ctx,in:InkDrawing.platter,time:time,progress:position ?? 0,playing:playing)}
                d.waveform(position,run:run)
            case let .cpu(load,cores,_,ram,_):d.cpu(cores:cores.isEmpty ? [load]:cores,memory:ram)
            case .shuttle,.limits:break
            case .network:break
            case .empty,.today,.upcoming,.tasks,.gap,.shelf,.lens,.overlap:break
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    var body:some View {
        ZStack {
            C.black
            InkReadingBackdrop(state:state,time:time,live:transitions)
            art
            if animatedAt != nil || showRecordLayer {
                InkLayers(state:state,sampled:animatedAt ?? .now)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            switch state {
            case .overlap:InkOverlapFace.sample(active:active)
            case .lens:InkLens(live:active,sample:true)
            case .gap:InkGapFace.sample(active:active)
            case .shelf:InkShelfFace.sample
            case let .tasks(rows):InkTaskList(rows:rows,action:action)
            case let .today(day):InkDayView(day:day,action:action)
            case let .upcoming(event):InkEventView(event:event,action:action)
            case let .timer(left,_,run,caption,study,rest,canSet):
                timer(left,run,caption,study,rest,canSet)
            case let .battery(level,charging,plugged):
                label("\(Int((level*100).rounded()))%",19,40,141,44)
                Label(level>=1 ? orbitText("Tam dolu","Full"):charging ? orbitText("Şarj oluyor","Charging"):plugged ? orbitText("Adaptör","Plugged in"):orbitText("Pilde","On battery"),systemImage:charging ? "bolt.fill":plugged ? "powerplug.fill":"battery.50")
                    .font(.system(size:15,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(charging ? C.green:C.gray).frame(width:132,height:33)
                    .background(charging ? C.hex(0x102f20):C.hex(0x26282b),in:Capsule()).position(x:233,y:40)
            case let .rain(hours,values,selected,calm):rain(hours,values,selected,calm)
            case let .music(title,artist,playing,position,canSeek):music(title,artist,playing,position,canSeek)
            case let .cpu(load,_,ram,_,frozen):
                label("CPU",22,31,46,17,C.violet)
                control(frozen ? "play.fill":"pause.fill",frozen ? orbitText("Ölçümü sürdür","Resume sampling"):orbitText("Ölçümü duraklat","Pause sampling"),77,30,36,C.violet,.clear,.freeze)
                label("\(Int((load*100).rounded()))%",19,77,116,45)
                label("RAM",22,126,45,16,C.gray)
                label(ram,70,126,215,16)
            case let .shuttle(route,remaining,_,scheduled,note):
                label(route,22,24,220,17)
                // The note begins at 144. "Leave soon" would touch it.
                label(remaining,20,56,scheduled ? 116:130,31,C.gold)
                if scheduled {label(note ?? orbitText("Tarifeye göre","Scheduled"),144,45,119,14,C.white,.trailing)}
                control("arrow.left.arrow.right",orbitText("Hat seç","Choose route"),282,30,42,C.gold,.clear,.route)
            case let .limits(values):
                ForEach(Array(values.prefix(2).enumerated()),id:\.offset){ i,q in
                    quota(i,q).position(x:QuotaRing.center(i,count:values.count),y:80)
                }
            case .network(let frame):
                NetworkTrafficFace(frame: frame, style: .ink)
            case let .empty(.upcoming,message,option):
                InkPrompt(title:message,detail:orbitText("Bugün için bir kayıt ekle.","Add an event for today."),button:option,action:action)
            case let .empty(kind,message,option):
                VStack(alignment:.leading,spacing:9) {
                    Text(kind.name).font(.system(size:20,weight:.semibold))
                    Text(message).font(.system(size:14)).foregroundStyle(C.gray).lineLimit(3).minimumScaleFactor(0.78)
                    if let option {
                        Button {action(.configure)} label:{
                            Label(option,systemImage:"arrow.up.right").font(.system(size:13,weight:.semibold))
                                .padding(.horizontal,14).frame(height:32).background(.white.opacity(0.13),in:Capsule())
                        }
                    }
                }.frame(width:272,alignment:.leading)
            }
        }.foregroundStyle(C.white).buttonStyle(.plain).frame(width:320,height:168)
            .clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
    }
    @ViewBuilder private func timer(_ left:Double,_ running:Bool,_ caption:String,_ study:Bool,_ rest:Bool,_ canSet:Bool)->some View {
        let title=running ? orbitText("Duraklat","Pause"):left==0 ? orbitText("Tamam","Done"):canSet ? orbitText("Başlat","Start"):orbitText("Devam et","Resume")
        // Keep the subject or initial duration visible when the clock stops.
        // Neither a ready interval nor a finished alarm is a paused run.
        let paused = !running && !canSet && left > 0
        if study {
            column(left,title,caption,paused) {
                Menu {
                    if canSet {
                        Button(orbitText("25 dakika","25 minutes")){action(.minutes(25))}
                        Button(orbitText("50 dakika","50 minutes")){action(.minutes(50))}
                    } else {
                        if !rest && left>0 {Button(orbitText("Bitir","Finish")){action(.finish)}}
                        if !rest {Button(orbitText("5 dk mola","5 min break")){action(.shortBreak)}}
                        Button(orbitText("Sıfırla","Reset")){action(.reset)}
                    }
                    Button(orbitText("Ayarlar","Settings")){action(.configure)}
                } label:{Color.clear.frame(width:36,height:36).contentShape(Rectangle())}
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width:36,height:36).inkMenuIcon().modifier(GapPlate(fill:C.hex(CardLook.raised)))
                    .accessibilityLabel(orbitText("Odak seçenekleri","Focus options")).widgetInput()
            }
        } else {
            column(left,title,caption,paused) {
                Button {action(.reset)} label:{
                    Image(systemName:"arrow.counterclockwise").font(.system(size:14,weight:.medium)).foregroundStyle(C.gray)
                        .frame(width:36,height:36).modifier(GapPlate(fill:C.hex(CardLook.raised)))
                }.buttonStyle(CardPress()).keyboardRest(resting).accessibilityLabel(orbitText("Sıfırla","Reset")).help(orbitText("Sıfırla","Reset"))
            }
            if canSet {
                Color.clear.frame(width:138,height:138).contentShape(Circle())
                    .gesture(DragGesture(minimumDistance:3).onChanged{v in
                        if dialStart==nil {dialStart=left}
                        let seconds=(dialStart ?? left)+60*(v.translation.width/5).rounded()
                        action(.setTime(min(86400,max(1,seconds))))
                    }.onEnded{_ in dialStart=nil})
                    .accessibilityElement().accessibilityLabel(orbitText("Süre","Duration")).accessibilityValue(clock(left))
                    .accessibilityAdjustableAction{action(.setTime(min(86400,max(1,left+($0 == .increment ? 60:-60)))))}
                    .widgetInput().position(InkDrawing.dial)
            }
        }
    }
    /// The left side of a counter: what it is, its one large time, and the next step with one other control beside it.
    @ViewBuilder private func column<Other:View>(_ left:Double,_ title:String,_ caption:String,_ paused:Bool,@ViewBuilder other:()->Other)->some View {
        Text(paused ? caption+" · "+orbitText("Duraklatıldı","Paused"):caption).cardText(.label,minimum:0.7)
            .frame(width:146,height:16,alignment:.leading).position(x:93,y:25)
        Text(clock(left)).cardText(.hero,minimum:0.57).frame(width:146,height:44,alignment:.leading).position(x:93,y:70)
        HStack(spacing:8) {
            Button {action(.toggle)} label:{
                Text(title).cardText(.title,C.hex(CardLook.onAccent)).padding(.horizontal,8).frame(width:104,height:36).modifier(GapPlate(fill:C.mint))
            }.buttonStyle(CardPress()).keyboardRest(resting).focused($focusControl)
                .onReceive(NotificationCenter.default.publisher(for:.inkFocusControl)){note in
                    if let tile=note.object as? Tile,tile.id==focusID {focusControl=true}
                }
            other()
        }.frame(width:160,height:36,alignment:.leading).position(x:100,y:130)
    }
    @ViewBuilder private func rain(_ labels:[String],_ values:[Double?],_ selected:Int,_ calm:Int?)->some View {
        if labels.count==values.count,values.indices.contains(selected) {
            let time=ForecastLabels.clock(labels[selected])
            let amount=RainWindow.amount(values[selected])
            let summary=RainWindow.summary(hours:labels,amounts:values)
            let line=calm.flatMap {values.indices.contains($0) ? RainCalm.line(labels[$0],values[$0]):nil}
            Image(systemName:"cloud.rain.fill").font(.system(size:24)).foregroundStyle(C.blue).position(x:34,y:24)
                .accessibilityHidden(true)
            label(amount,58,22,114,24)
            ForecastInfo(tile:forecastTile).foregroundStyle(C.gray).position(x:192,y:23)
            label(time,208,22,91,17,C.blue,.trailing)
            // A failed refresh keeps the hours and says from when they are.
            if let feed=forecastTile?.forecasts,!feed.error.isEmpty {label(RainWindow.failed(feed.stamp),18,47,284,12,C.gold)}
            else if let calm,let line {
                Button {action(.hour(calm))} label:{
                    Text(line.text).font(.system(size:12,weight:.medium)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.92).frame(height:22).contentShape(Rectangle())
                }.help(orbitText("Bu saati seç","Select this hour"))
                    .accessibilityLabel(line.spoken)
                    .widgetInput().frame(width:284,alignment:.leading).position(x:160,y:47)
            }
            else {label(summary,18,47,284,12,C.white)}
            if forecastTile != nil,let source=URL(string:"https://open-meteo.com/") {
                Link(destination:source) {
                    HStack(spacing:4) {
                        Text("Open-Meteo")
                        Image(systemName:"arrow.up.right").font(.system(size:10,weight:.semibold))
                    }.font(.system(size:12,weight:.medium)).foregroundStyle(C.gray)
                        .frame(width:112,height:28).contentShape(Rectangle())
                }.buttonStyle(.plain).help(orbitText("Tahmin kaynağı","Forecast source"))
                    .accessibilityLabel(orbitText("Tahmin kaynağı, Open-Meteo","Forecast source, Open-Meteo"))
                    .widgetInput().position(x:160,y:154)
            }
            let step=RainScale.step(values.count),strength=RainScale.strength(values[selected])
            ForEach(RainScale.Strength.allCases,id:\.self){part in
                label(part.name,RainScale.names,RainScale.middle(part),53,11,part==strength ? C.white:C.gray)
            }.accessibilityHidden(true)
            ForEach(values.indices,id:\.self){i in
                let x=RainScale.center(i,of:values.count)
                if values[i] == nil {label("–",x-10,110,20,16,C.gray,.center)}
                if i%2==0 {
                    label(RainWindow.tick(labels[i]),x-16,134,32,12,i==selected ? C.white:C.gray,.center)
                }
            }
            Color.clear.frame(width:RainScale.width,height:82).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0).onChanged{action(.hour(min(values.count-1,max(0,Int($0.location.x/step)))))})
                .focusable().focused($rainFocus).onKeyPress(keys:[.leftArrow,.rightArrow,.home,.end]) { key in
                    let next=key.key == .home ? 0:key.key == .end ? values.count-1:selected+(key.key == .leftArrow ? -1:1)
                    action(.hour(max(0,min(values.count-1,next))));return .handled
                }.accessibilityElement().accessibilityLabel(orbitText("Saatlik yağış","Hourly precipitation"))
                .accessibilityValue([time,amount,strength?.name].compactMap{$0}.joined(separator:" · "))
                .accessibilityHint(line?.spoken ?? summary)
                .accessibilityAdjustableAction{action(.hour(max(0,min(values.count-1,selected+($0 == .increment ? 1:-1)))))}
                .widgetInput().takesKeys($rainFocus).position(x:RainScale.left+RainScale.width/2,y:99)
        }
    }
    @ViewBuilder private func music(_ title:String,_ artist:String,_ playing:Bool,_ position:Double?,_ canSeek:Bool)->some View {
        // The record stands at the left, and everything that is said about it keeps the other inset.
        Arriving(ready:true) {run in
            VStack(alignment:.leading,spacing:2) {
                Text(title).cardText(.title).help(title)
                Text(artist).cardText(.label).help(artist)
            }.frame(width:132,height:38,alignment:.topLeading).opacity(CardArrival.share(run)).offset(y:6*(1-CardArrival.share(run)))
        }.position(x:234,y:36)
        if canSeek,let position {
            Color.clear.frame(width:132,height:38).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0).onEnded{action(.seek(max(0,min(1,$0.location.x/132))))})
                .accessibilityElement().accessibilityLabel(orbitText("Parça konumu","Track position"))
                .accessibilityValue("\(Int(position*100))%")
                .accessibilityAdjustableAction{action(.seek(min(1,max(0,position+($0 == .increment ? 0.05:-0.05)))))}
                // The keyboard never stands here, so it can rest at once.
                .disabled(resting).widgetInput().position(x:234,y:80)
        }
        HStack(spacing:12) {
            step(orbitText("Önceki","Previous"),.previous) {Image(systemName:"backward.fill").font(.system(size:18,weight:.semibold))}
            step(playing ? orbitText("Duraklat","Pause"):orbitText("Oynat","Play"),.toggle) {
                let mark=PlayMark(bars:playing ? 1:0)
                ZStack {mark.fill();mark.stroke(style:.init(lineWidth:2,lineJoin:.round))}.frame(width:15,height:18)
                    .animation(CardLook.motion(.change,reduced:!transitions),value:playing)
            }
            step(orbitText("Sonraki","Next"),.next) {Image(systemName:"forward.fill").font(.system(size:18,weight:.semibold))}
        }.position(x:234,y:138)
    }
    private func step<Sign:View>(_ title:String,_ event:InkAction,@ViewBuilder _ sign:()->Sign)->some View {
        Button {action(event)} label:{sign().frame(width:36,height:36).contentShape(Rectangle())}
            .buttonStyle(TransportPress()).keyboardRest(resting).accessibilityLabel(title).help(title)
    }
    private func quota(_ i:Int,_ value:InkQuota)->some View {
        let window=value.window ?? i
        let pending=value.refreshing
        let showingReset = !pending && (revealed.contains(window) || hoveredQuota==window) && value.renewal != nil
        // The name of the provider, and under it which of its periods this is and how long it lasts.
        let content=QuotaFace(title:value.provider.name,remaining:pending ? nil:value.remaining,
                              lines:showingReset ? [.init(text:value.label)]+QuotaFace.detail(value.remaining,value.renewal).prefix(1):
                                [.init(text:[value.label,pending ? value.renewal:value.countdown].compactMap{$0}.joined(separator:" · "))])
        return Group {
            if pending || value.renewal == nil {content.accessibilityElement(children:.combine)}
            else {
                QuotaButton(ring:QuotaFace.side+6,top:QuotaFace.middle-QuotaFace.side/2-3) {
                    if !revealed.insert(window).inserted {revealed.remove(window);hoveredQuota=nil}
                } label:{content}
                .onHover {inside in
                    withAnimation(transitions ? .easeOut(duration:0.16):nil) {
                        if inside {hoveredQuota=window} else if hoveredQuota==window {hoveredQuota=nil}
                    }
                }
            }
        }.accessibilityLabel(value.spoken).help([value.spoken,value.age].compactMap {$0}.joined(separator:" · "))
    }
}
