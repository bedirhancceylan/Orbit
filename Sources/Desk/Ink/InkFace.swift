import SwiftUI

// Animation timelines can keep the macOS display link busy even for a
// 30-second update interval. Sleep until the next requested observation,
// and cancel the sleep when the view disappears or is no longer visible.
struct InkReadings<Content:View>:View {
    let minimumInterval:Double
    let paused:Bool
    @ViewBuilder let content:(Date)->Content
    @State private var date=Date.now
    var body:some View {
        let interval=paused ? nil:minimumInterval
        content(paused ? .now:date)
            .task(id:interval) {
                guard let interval else{return}
                while !Task.isCancelled {
                    date = .now
                    do {try await Task.sleep(for:.seconds(interval))} catch {return}
                }
            }
    }
}

// The one-second clock updates text only. Core Animation moves the
// illustration in between.
struct InkMotion:View {
    var state:InkState
    let visible:Bool
    var preview=false
    var forecastTile:Tile?=nil
    var action:(InkAction)->Void = {_ in}
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var start=Date.now
    var body:some View {
        // The drops of the rain card rest when the person stops its motion.
        let active=state.animate(visible:visible && forecastTile?.motionPaused != true,reduced:reduced)
        if preview,case .network(let frame)=state {
            NetworkTrafficFace(frame:frame,style:.ink).allowsHitTesting(false)
        } else if preview,case .cpu=state {
            SensorInk(battery:false,data:SystemPreview.sample).allowsHitTesting(false)
        } else if preview,case .battery=state {
            SensorInk(battery:true,data:SystemPreview.sample).allowsHitTesting(false)
        } else if preview, case .limits = state {
            InkSurface(state: state).environment(\.inkLiveTransitions, visible && !reduced)
        } else if preview,case .timer=state {
            InkReadings(minimumInterval:1,paused:!active){date in
                InkSurface(state:state.demoFrame(active ? max(0,date.timeIntervalSince(start)):0),
                           animatedAt:active ? date:nil,action:action)
            }.onChange(of:active){_,on in if on {start = .now}}
        } else {
            InkSurface(state:state,animatedAt:active ? .now:nil,forecastTile:forecastTile,action:action)
                .environment(\.inkLiveTransitions, visible && !preview && !reduced)
        }
    }
}

struct InkFace:View {
    @ObservedObject var tile:Tile
    var design:InkDesign
    @State private var visible=false
    @State private var selected=4
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        Group {
            if design == .timer || design == .study {
                InkTimer(tile:tile,visible:visible,reduced:reduced)
            } else if tile.isPreview && design == .today {
                StudyWeekCard.sample
            } else if tile.isPreview {
                if case let .rain(hours,values,_,calm)=design.sample {
                    InkSurface(state:.rain(hours,values,selected:selected,calm:calm)){if case .hour(let i)=$0 {selected=i}}
                } else {
                    InkMotion(state:design.sample,visible:visible,preview:design == .network || design == .cpu || design == .battery).allowsHitTesting(design == .limits)
                }
            } else {
                switch design {
                case .overlap:InkOverlap(tile:tile,visible:visible)
                case .lens:InkLens(live:visible)
                case .shelf:InkShelf(tile:tile,visible:visible)
                case .gap:
                    if let desk=tile.desktop {
                        InkGap(tile:tile,desk:desk,visible:visible)
                    } else {GapCatalogArtwork()}
                case .battery,.cpu,.network:
                    InkMeter(design:design,session:tile.meterSession,visible:visible)
                case .rain:InkWeather(tile:tile,feed:tile.forecasts,visible:visible)
                case .music:InkMusic(tile:tile,player:tile.musicSession,visible:visible)
                case .limits:InkLimits(tile:tile,visible:visible)
                case .shuttle:InkShuttle(tile:tile,visible:visible)
                case .timer,.study:EmptyView()
                case .tasks:
                    if let desk=tile.desktop {InkTasks(tile:tile,session:tile.studySession,desk:desk,store:desk.focus,visible:visible)}
                case .upcoming:InkUpcoming(tile:tile,session:tile.campus,visible:visible)
                case .today:
                    if let desk=tile.desktop {InkToday(desk:desk,store:desk.focus,social:desk.social,visible:visible)}
                }
            }
        }.frame(width:design.cardSize.width,height:design.cardSize.height)
            .disabled(tile.desktop?.writable == false)
            .background(MeterVisibility(visible:$visible))
            .clipShape(RoundedRectangle(cornerRadius:tile.cardRadius,style:.continuous))
            .onDisappear {visible=false}
    }
}

// The small caption describes the configured interval. Only the large
// clock counts down, including when a run started on a partial minute.
enum InkTimerCaption {
    static func duration(_ total:Int)->String {
        let parts=[
            (total/3600, orbitText("sa","h")),
            (total/60%60, orbitText("dk","min")),
            (total%60, orbitText("sn","s"))
        ]
        return parts.compactMap { value,unit in
            value > 0 ? "\(value) \(unit)":nil
        }.joined(separator:" ")
    }
}

extension Tile {
    func inkTimerState(at date:Date)->InkState {
        let total=timer.activeDuration, left=timer.remaining(at:date)
        var caption:String
        if isStudyMode {
            let subject=StudyTopic.clean(timer.phase == .ready ? label:(options["studyLabel"] ?? label))
            caption=studyBreak ? orbitText("Mola","Break"):
                (subject.isEmpty ? orbitText("Serbest odak","Free focus"):subject)
        } else {
            caption=InkTimerCaption.duration(total)
        }
        if timer.ringing {caption=orbitText("Süre doldu","Time’s up")}
        if timer.phase == .finished {caption=orbitText("Tamamlandı","Finished")}
        return .timer(left:left,total:Double(total),running:timer.running,caption:caption,
                      study:isStudyMode,rest:studyBreak,canSet:timer.phase == .ready)
    }
    func handleInkTimer(_ event:InkAction) {
        switch event {
        case .toggle:
            guard !isPreview else{return}
            if isStudyMode && timer.phase == .finished {reset();return}
            toggle()
        case .reset:reset()
        case .minutes(let m):
            if timer.phase == .ready && [25,50].contains(m) {configureStudy(work:m*60,rest:m==25 ? 300:600)}
        case .finish,.shortBreak:
            guard isStudyMode,!studyBreak,timer.phase != .ready else{return}
            if case .shortBreak=event,desktop?.allowCounter(self)==false {return}
            if let store=desktop?.focus {store.finishInk(self)}
            else {reset()}
            if case .shortBreak=event,!isPreview {
                let old=options["studyRest"]
                options["studyRest"]="300"
                toggle()
                options["studyRest"]=old
            }
        case .configure:desktop?.show(self)
        case .setTime(let s):
            guard !isStudyMode,timer.phase == .ready,s.isFinite else{return}
            let seconds=Int(max(1,min(86400,s)))
            if timer.duration != seconds {timer.configure(seconds:seconds)}
        default:break
        }
    }
}

struct InkTimer:View {
    @ObservedObject var tile:Tile
    let visible:Bool
    let reduced:Bool
    var body:some View {
        // Interpolate from the real deadline, never the previous render. The
        // desktop clock remains the only writer of elapsed time and history.
        let running=visible && tile.timer.running && !tile.isPreview
        InkReadings(minimumInterval:1,paused:!running){date in
            face(date)
        }
    }
    private func face(_ date:Date)->some View {
        let state=tile.inkTimerState(at:date)
        let progress=Double(tile.timer.activeDuration)-tile.timer.remaining(at:date)
        return InkSurface(state:state,time:reduced || tile.studyBreak ? 0:progress,focusID:tile.id,animatedAt:state.animate(visible:visible && !tile.isPreview,reduced:reduced) ? date:nil,action:tile.handleInkTimer)
    }
}

extension MeterReadings {
    func ink(_ design:InkDesign,frozen:Bool=false)->InkState {
        switch design {
        case .battery:
            if let battery=internalBattery,let level=battery.level {
                return .battery(level,charging:battery.charging,plugged:battery.plugged)
            }
            return .empty(design,orbitText("Dahili pil bulunamadı","No internal battery"),action:nil)
        case .cpu:
            if let cpu {
                let ram=system.first{$0.name=="RAM"}
                return .cpu(cpu,cores,ram?.detail ?? "—",ram?.number,frozen:frozen)
            }
        case .network:
            if let traffic {return .network(traffic)}
        default:break
        }
        return .empty(design,unavailable ? orbitText("Ölçüm alınamadı","Unavailable"):orbitText("Ölçülüyor…","Measuring…"),action:nil)
    }
}

private struct InkMeter:View {
    let design:InkDesign
    @ObservedObject var session:MeterSession
    let visible:Bool
    @State private var client=UUID()
    private var channel:PanelID {design == .cpu ? .cpu:design.panel}
    var body:some View {
        Group {
            if design == .network {
                NetworkTrafficFace(frame:session.snapshot?.traffic ?? .warming, style:.ink, interactive:true)
            } else if let data=session.snapshot {
                SensorInk(battery:design == .battery,data:data,live:visible)
            } else {
                VStack(alignment:.leading,spacing:6) {
                    Text(design == .battery ? orbitText("Pil","Battery"):orbitText("İşlemci","CPU")).cardText(.label)
                    Text(SystemText.wait).cardText(.title).frame(height:44).lateSign()
                }.cardInset().frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).background(InkColor.hex(CardLook.ground))
            }
        }.onChange(of:visible,initial:true){_,enabled in
            session.request(client,kind:channel,enabled:enabled,preview:false)
        }.onDisappear {session.request(client,kind:channel,enabled:false,preview:false)}
    }
}

private struct InkWeather: View {
    @ObservedObject var tile:Tile
    @ObservedObject var feed:ForecastSession
    let visible:Bool
    @State private var index=0
    @State private var choosing=false
    @State private var listening=false
    private var hours:[String] {
        guard case .weather(let reading)=feed.value else {return []}
        return reading.hourlyRain.map(\.hour)
    }
    private var state:InkState {
        guard let place=tile.forecastPlace else {
            return .empty(.rain,"",action:orbitText("Şehir seç","Choose city"))
        }
        let known=feed.location==place.coordinates && !hours.isEmpty
        if !feed.error.isEmpty,!known || !RainWindow.usable(feed.updated,at:.now) {
            return .empty(.rain,feed.error,action:orbitText("Tekrar dene","Retry"))
        }
        guard known,case .weather(let reading)=feed.value else {
            return .empty(.rain,feed.loading ? orbitText("Yükleniyor…","Loading…"):orbitText("Yağış verisi yok","No rain data"),action:feed.loading ? nil:orbitText("Yenile","Refresh"))
        }
        let rows=reading.hourlyRain
        // The line of a failed refresh takes the place of the calm hour.
        let calm=feed.error.isEmpty && RainCalm.fresh(feed.updated,at:.now) ? reading.calmHour:nil
        return .rain(rows.map(\.hour),rows.map(\.mm),selected:min(index,rows.count-1),calm:calm)
    }
    var body:some View {
        InkMotion(state:state,visible:visible,forecastTile:tile){event in
            switch event {
            case .hour(let i):index=i
            case .configure:
                if let place=tile.forecastPlace {feed.load(.weather,place.coordinates)}
                else {choosing=true}
            default:break
            }
        }
        .popover(isPresented:$choosing) {
            ForecastSettings(tile:tile,id:.weather).frame(width:276).padding(16)
        }
        .onChange(of:visible,initial:true){_,shown in
            if shown && !listening {listening=true;feed.appear(.weather,place:tile.forecastPlace)}
            if !shown && listening {listening=false;feed.disappear()}
        }.onChange(of:state.moves,initial:true){_,moves in tile.motionAvailable=moves
        }.onChange(of:hours){old,new in index=RainWindow.follow(index,from:old,to:new)
        }.onChange(of:tile.forecastPlace?.coordinates){_,_ in
            index=0
            if visible,let place=tile.forecastPlace {feed.configure(.weather,place:place)}
        }.onDisappear {if listening {listening=false;feed.disappear()}}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didWakeNotification)){_ in
            if visible {feed.resume()}
        }
    }
}

extension PersonalMusicTrack {
    /// `held` stands still while the player is silent. The button keeps its meaning.
    func ink(at date:Date,held:PersonalMusicTrack?=nil,note:String?=nil)->InkState {
        let position=(held ?? self).fraction(at:date)
        return .music(title,note ?? artist,playing:playing && position != 1,position:position,canSeek:held == nil && target(fraction:0) != nil)
    }
}

private struct InkMusic:View {
    @ObservedObject var tile:Tile
    @ObservedObject var player:PersonalMusicSession
    let visible:Bool
    @State private var client=UUID()
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var track:PersonalMusicTrack? {
        guard let track=player.track,player.issue==nil,tile.musicSource==track.identity.source else{return nil}
        return track
    }
    /// The last song has ended and the next one has no name yet.
    private var between:InkState {
        .music(player.link.note ?? "",tile.musicSource?.rawValue ?? "",playing:true,position:nil,canSeek:false)
    }
    var body:some View {
        Group {
            let track=track
            if track != nil || player.link == .changing {
                // A song that streams takes a moment. The card keeps its shape and its buttons, and with them the keyboard.
                let still=player.link == .reconnecting
                InkReadings(minimumInterval:1,paused:!visible || track?.playing != true || still){tick in
                    InkMotion(state:track?.ink(at:tick,held:still ? player.shown:nil,note:player.link.note) ?? between,visible:visible){event in
                        switch event {
                        case .previous:player.send(.back)
                        case .next:player.send(.next)
                        case .toggle:if track != nil {player.send(.play)}
                        case .seek(let fraction):if let track {player.seek(fraction,identity:track.identity)}
                        default:break
                        }
                    }.environment(\.inkResting,player.pending)
                }
            } else if let issue=player.issue,let source=tile.musicSource {
                InkSurface(state:.empty(.music,issue.reason(source),action:issue.remedy(source))){_ in player.resolve()}
            } else {
                let none=tile.musicSource == nil
                InkSurface(state:.empty(.music,none ? orbitText("Oynatıcı seçilmedi","No player selected"):orbitText("Bağlanıyor…","Connecting…"),
                                        action:none ? orbitText("Oynatıcı seç","Choose a player"):nil)){_ in tile.desktop?.show(tile)}
            }
        // Both sides paint their own ground. Without one behind them the desktop shines through half way.
        }.background(InkColor.black).animation(CardLook.motion(.change,reduced:reduced),value:track == nil)
        .onChange(of:visible,initial:true){_,shown in player.display(client,visible:shown)}
        .onChange(of:tile.musicSource){_,_ in player.display(client,visible:visible)}
        .onDisappear {player.display(client,visible:false)}
    }
}

extension CampusPlan {
    /// The next shuttle can be days away. Nobody counts those in minutes.
    static func wait(_ minutes:Int)->String {
        minutes<600 ? OrbitFormat.current.duration(minutes:minutes):String(minutes/60)+orbitText(" saat"," h")
    }
    // All leave times and Istanbul midnight fall on whole minutes. Anchor
    // both readings per minute to the clock, independent of when the card opens.
    static func inkInterval(at date:Date)->DateInterval {
        let step:TimeInterval=30
        let start=(date.timeIntervalSinceReferenceDate/step).rounded(.down)*step
        return DateInterval(start:Date(timeIntervalSinceReferenceDate:start),duration:step)
    }
    func ink(at date:Date)->InkState {
        var trip=window(at:date)
        guard let route=current,let leave=trip.leave else {
            let notes=trip.notes(current)
            let message=notes.isEmpty ? trip.headline:([trip.headline]+notes).joined(separator:". ")+"."
            return .empty(.shuttle,message,action:trip.remedy)
        }
        // A wake-up can be late. Keep "Leave now" for its first reading,
        // but always decide whether the walk still fits using the actual time.
        if trip.state == .reduced && leave >= Self.inkInterval(at:date).start {trip.state = .go}
        let seconds=leave.timeIntervalSince(date)
        let stamp=CampusClock.format(leave,CampusClock.istanbul.isDate(leave,inSameDayAs:date) ? "HH:mm":"d MMM HH:mm")
        let remaining=seconds>0 ? Self.wait(Int(ceil(seconds/60))):trip.headline
        return .shuttle(route.direction+" · "+stamp,remaining,min(1,max(0,1-seconds/1800)),scheduled:true,
                        note:trip.remark ?? trip.departures.first.map(CampusPlan.Window.departs))
    }
}
private struct InkShuttle:View {
    @ObservedObject var tile:Tile
    let visible:Bool
    @State private var tick=Date.now
    var body:some View {
        InkMotion(state:tile.campusPlan.ink(at:visible ? tick:.now),visible:visible){_ in tile.desktop?.show(tile)}
            .task(id:visible) {
                guard visible else {return}
                tile.campus.validateAlert(tile)
                while !Task.isCancelled {
                    let now=Date.now
                    tick=now
                    let delay=CampusPlan.inkInterval(at:now).end.timeIntervalSince(now)
                    do {try await Task.sleep(for:.seconds(delay))} catch {return}
                }
            }
    }
}

extension LimitReading {
    /// The card shows two rings. Page any further, model-specific meters.
    static let ringsPerPage=2
    var ringPages:Int {max(1,(windows.count+(unmeasured == nil ? 0:1)+Self.ringsPerPage-1)/Self.ringsPerPage)}

    func ink(at date:Date,provider:LimitProvider = .codex,page:Int=0,busy:Bool=false)->InkState {
        guard !isStale(at:date),!windows.isEmpty else {
            return .empty(.limits,orbitText("Güncel ölçüm yok","No current measurement"),action:orbitText("Yenile","Refresh"))
        }
        let rows=presentation(at:date),start=min(max(0,page),ringPages-1)*Self.ringsPerPage
        return .limits(rows.dropFirst(start).prefix(Self.ringsPerPage).map {
            InkQuota(label:$0.label,remaining:$0.remaining,renewal:$0.renewal,window:$0.id,refreshing:$0.refreshing,
                     countdown:LimitClock.span(until:$0.reset,at:date),age:LimitClock.age(self.date,at:date),
                     cycleEnd:$0.reset,provider:provider,busy:busy)
        })
    }
}
extension Tile {
    /// A cover stops the waves without changing the provider sessions' visibility.
    func showsQuotaMotion(visible:Bool)->Bool {visible && !covered}
}

/// Each provider keeps its own session, failure, retry and sign-out. Only the
/// selection and the drawing are shared.
private struct InkLimits:View {
    @ObservedObject var tile:Tile
    @ObservedObject var codex:LimitSession = .shared
    @ObservedObject var claude:LimitSession = .claude
    let visible:Bool
    @State private var client=UUID()
    @State private var signingOut:LimitProvider?
    @State private var inspecting:LimitProvider?
    @State private var browserFailure:LimitProvider?
    @State private var page=0
    private var linked:[LimitProvider] {tile.ringProviders.filter(\.live)}
    private var focus:LimitProvider {inspecting ?? tile.ringProviders.first ?? tile.limitProvider}
    private func session(_ provider:LimitProvider)->LimitSession {provider == .claude ? claude:codex}

    private func state(_ provider:LimitProvider,at date:Date)->InkState {
        if browserFailure == provider {
            return .empty(.limits,orbitText("Tarayıcı açılamadı","Couldn’t open browser"),action:orbitText("Tekrar dene","Try again"))
        }
        guard provider.live else {return .empty(.limits,provider.name,action:LimitProvider.usageAction)}
        let session=session(provider)
        if let failure=session.failure {
            if failure.needsTool {
                let text=provider == .claude ? failure.message(for:provider):provider.name
                return .empty(.limits,text,action:provider.helpAction)
            }
            if let retry=LimitClock.retry(session.retryAt,at:date) {
                if let data=session.reading,!data.isStale(at:date) {return data.ink(at:date,provider:provider,page:page)}
                return .empty(.limits,failure.message(for:provider),action:retry)
            }
            return .empty(.limits,failure.message(for:provider),action:orbitText("Tekrar dene","Retry"))
        }
        if session.connected,let data=session.reading {return data.ink(at:date,provider:provider,page:page,busy:session.busy)}
        let idle=provider == .claude ? orbitText("Claude kullanımını görüntüle","View Claude usage"):orbitText("Codex kullanımını görüntüle","View Codex usage")
        let text=session.authorizing ? orbitText("Tarayıcıda giriş yap","Sign in in your browser"):
            session.busy ? orbitText("Bağlanıyor…","Connecting…"):idle
        let connect=provider == .claude ? provider.signIn:orbitText("ChatGPT ile bağlan","Connect ChatGPT")
        return .empty(.limits,text,action:session.busy ? orbitText("İptal","Cancel"):connect)
    }
    private func primaryAction(_ provider:LimitProvider)->String? {
        let session=session(provider)
        if session.busy && session.reading == nil {return orbitText("İptal","Cancel")}
        if session.failure?.needsTool==true {return provider.helpAction}
        if session.failure != nil,session.connected || provider == .codex {return orbitText("Yenile","Refresh")}
        return session.connected ? nil:orbitText("Bağlan","Connect")
    }
    private func ring(_ provider:LimitProvider,at date:Date)->LimitRingData {
        let session=session(provider)
        let retry=LimitClock.retry(session.retryAt,at:date),data=session.reading
        let weekly=data?.weekly(at:date)
        // A slow retry must not cover a reading that is still valid.
        let notice=provider == .claude && weekly != nil ? nil:retry
        return LimitRingData(weekly:weekly,session:data?.session(at:date),
                             actionTitle:retry == nil ? primaryAction(provider):nil,retry:notice,measured:data?.date,busy:session.busy && data != nil)
    }
    private func select(_ provider:LimitProvider) {
        let session=session(provider)
        if !provider.live || session.failure?.needsTool==true {
            browserFailure=NSWorkspace.shared.open(provider.live ? provider.helpPage:provider.dashboard) ? nil:provider
            if browserFailure==nil,provider == .claude {session.dismissMissingTool()}
        } else if session.busy && session.reading == nil {session.cancel()}
        else if !session.connected {session.perform(.connect)}
        else if tile.ringProviders.count==1 || session.reading==nil || session.reading?.isStale(at:.now)==true ||
                    (session.failure != nil && !session.retryBlocked) {session.perform(.refresh)}
        else {
            page=0
            inspecting=inspecting==nil ? provider:nil
        }
    }
    @ViewBuilder private func face(at date:Date)->some View {
        let live=tile.showsQuotaMotion(visible:visible)
        if tile.ringProviders.count==2 && inspecting==nil {
            PairedLimits(providers:tile.ringProviders,
                         data:Dictionary(uniqueKeysWithValues:linked.map{($0,ring($0,at:date))}),
                         live:live,select:select,date:date,browserFailure:browserFailure)
        } else {
            let provider=focus,session=session(provider)
            let retry=provider.live ? LimitClock.retry(session.retryAt,at:date):nil
            InkMotion(state:state(provider,at:date),visible:live){_ in
                if retry==nil {select(provider)}
            }.id(page).overlay(alignment:.top) {
                if let retry,let data=session.reading,!data.isStale(at:date) {
                    Text(retry+" · "+LimitClock.age(data.date,at:date))
                        .font(.system(size:11,weight:.medium)).monospacedDigit().foregroundStyle(.orange)
                        .padding(.horizontal,7).padding(.vertical,2).background(InkColor.black,in:Capsule())
                }
            }.overlay(alignment:.topLeading) {
                if provider.live,session.failure?.needsTool != true,let data=session.reading,data.ringPages>1 {
                    let next=(min(page,data.ringPages-1)+1)%data.ringPages
                    let title=next==0 ? orbitText("Genel limitler","Overall limits"):orbitText("Modele özel limitler","Model-specific limits")
                    Button {page=next} label:{
                        Image(systemName:next==0 ? "chevron.left":"chevron.right").font(.system(size:12,weight:.bold))
                            .frame(width:28,height:28).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(title).accessibilityLabel(title).padding(6)
                }
            }
        }
    }
    @ViewBuilder private func commands(_ provider:LimitProvider)->some View {
        let session=session(provider)
        if session.failure?.needsTool==true {
            Button(provider.name+" · "+orbitText("Tekrar dene","Retry")){session.perform(session.connected ? .refresh:.connect)}
                .disabled(session.busy)
        }
        if session.connected {
            Button(provider.name+" · "+orbitText("Yenile","Refresh")){session.perform(.refresh)}.disabled(session.busy || session.retryBlocked)
            Button(provider.name+" · "+orbitText("Oturumu kapat","Sign out")){signingOut=provider}.disabled(session.busy)
        }
    }
    var body:some View {
        let ticking=linked.contains{let s=session($0);return s.connected && (s.reading != nil || s.retryAt != nil)}
        // The limits say their time in minutes. Only the wait for another try counts seconds.
        let seconds=linked.contains{session($0).retryAt != nil}
        return Group {
            if ticking {
                // A new reading comes between two ticks, so the time is the one of this moment.
                InkReadings(minimumInterval:seconds ? 1:15,paused:!visible) {_ in face(at:.now)}
            } else {face(at:.now)}
        }.overlay(alignment:.topTrailing) {
            if inspecting != nil {
                Button {inspecting=nil;page=0} label:{Image(systemName:"chevron.backward").frame(width:28,height:28)}
                    .buttonStyle(.plain).accessibilityLabel(orbitText("Geri","Back")).padding(6)
            } else {
                Menu {
                    RingSelection(tile:tile)
                    if linked.contains(where:{session($0).connected}) {Divider()}
                    ForEach(linked) {provider in commands(provider)}
                } label:{Image(systemName:"ellipsis").frame(width:26,height:26)}
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel(orbitText("Sağlayıcılar","Providers")).padding(7)
            }
        }.onChange(of:tile.ringProviders){_,_ in inspecting=nil;browserFailure=nil;page=0}
        .contextMenu {ForEach(linked) {provider in commands(provider)}}
        .alert(signingOut?.signOutQuestion ?? "",isPresented:Binding(get:{signingOut != nil},set:{if !$0 {signingOut=nil}}),presenting:signingOut){provider in
            Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
            Button(orbitText("Çıkış yap","Sign out"),role:.destructive){session(provider).perform(.logout)}
        } message:{provider in Text(provider.signOutNote)}
        .onChange(of:visible ? linked:[],initial:true){_,active in
            codex.setVisible(client,active.contains(.codex))
            claude.setVisible(client,active.contains(.claude))
        }
        .onDisappear {
            codex.setVisible(client,false)
            claude.setVisible(client,false)
        }
    }
}
