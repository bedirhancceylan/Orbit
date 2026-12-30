import SwiftUI
import UniformTypeIdentifiers
@preconcurrency import AVFoundation

struct LocalTile: View {
    @ObservedObject var tile: Tile
    var body: some View {
        Group {
            if tile.kind == .mirror {
                if tile.isPreview {
                    VStack(spacing:10) {
                        Text(orbitText("Ayna","Mirror")).workType(19,WorkInk.white,.bold)
                            .frame(maxWidth:.infinity,alignment:.leading)
                        LocalMirrorIdle()
                        WorkButton(orbitText("Kamerayı aç","Open camera"),WorkInk.ice,symbol:"video"){}
                    }
                } else {
                    LocalMirror()
                }
            }
            else { LocalImport(example:tile.showsExample) }
        }
        .tint(tile.tint)
        .buttonStyle(.borderless)
        .disabled(tile.isPreview)
        .frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}

struct LocalImport:View {
    @State private var sales:LocalRevenue?
    @State private var source:URL?
    @State private var request:UUID?
    @State private var loaded:Date?
    @State private var issue:LocalReadError?
    @State private var failed=false
    @State private var currency:String
    @State private var period=0
    init(example:Bool=false) {
        _sales=State(initialValue:example ? CardSamples.revenue:nil)
        _loaded=State(initialValue:example ? .now:nil)
        _source=State(initialValue:example ? URL(fileURLWithPath:orbitText("/Satışlar.csv","/Sales.csv")):nil)
        _currency=State(initialValue:example ? "TRY":"")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                Text(orbitText("CSV gelir özeti","CSV revenue")).workType(18,WorkInk.white,.bold)
                Spacer(minLength:1)
                if source != nil {
                    WorkButton(orbitText("Yenile","Refresh"),symbol:"arrow.clockwise",iconOnly:true) {
                        request=UUID()
                    }.disabled(request != nil)
                    WorkButton(orbitText("Kapat","Close"),symbol:"xmark",iconOnly:true){reset()}
                }
                WorkButton(failed ? orbitText("Yeniden seç","Choose again"):orbitText("CSV seç","Choose CSV"),
                           symbol:"folder",iconOnly:source != nil) {
                    guard let url=workChoose([.commaSeparatedText]).first else{return}
                    reset()
                    source=url
                    request=UUID()
                }.disabled(request != nil)
            }
            if request != nil {
                ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity)
            } else if let sales,let loaded {
                LocalSalesFace(data:sales,loaded:loaded,currency:$currency,period:$period)
            } else {
                Spacer()
                WorkInputDrawing(kind:.revenue).frame(maxWidth:.infinity)
                if failed {
                    Text(issue?.errorDescription ?? orbitText("Dosyaya erişilemiyor.","File unavailable."))
                        .font(.system(size:15,weight:.medium)).foregroundStyle(WorkInk.ember)
                } else {
                    Text(orbitText("Tutar, para birimi, tarih","Amount, currency, date")).workType(17,WorkInk.white,.semibold).frame(maxWidth:.infinity)
                    Text(orbitText("İadeler için eksi tutar kullan.","Enter refunds as negative amounts.")).workType(14,WorkInk.gray).frame(maxWidth:.infinity)
                }
                Spacer()
                Text(orbitText("Yerel dosya · en çok 32 MB","Local file · up to 32 MB")).workType(13,WorkInk.gray)
            }
        }
        .onDisappear{reset()}
        .workHideSensitive{reset()}
        .task(id:request){
            guard let id=request,let url=source else{return}
            issue=nil
            failed=false
            sales=nil
            loaded=nil
            do {
                let data=try await Task.detached(priority:.utility){
                    try LocalRevenue.read(localReadText(url))
                }.value
                guard !Task.isCancelled,request==id else{return}
                if !data.currencies.contains(currency) {currency=data.currencies.first ?? ""}
                sales=data
                loaded = .now
            } catch {
                guard !Task.isCancelled,request==id else{return}
                source=nil
                failed=true
                issue=error as? LocalReadError
            }
            request=nil
        }
    }
    private func reset(){
        request=nil
        issue=nil
        failed=false
        sales=nil
        source=nil
        loaded=nil
        period=0
        currency=""
    }
}

struct LocalSalesFace:View {
    let data:LocalRevenue
    let loaded:Date
    @Binding var currency:String
    @Binding var period:Int
    private var format:OrbitFormat {OrbitFormat.current}
    private var calendar:Calendar {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone = .autoupdatingCurrent
        return cal
    }
    var body:some View {
        let granularity:Calendar.Component?=period==0 ? nil:period==1 ? .day:.month
        let summary=data.group(currency,period:granularity,now:loaded,calendar:calendar)
        let missing=data.entries.lazy.filter{$0.currency==currency && $0.date==nil}.count
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Picker(orbitText("Dönem","Period"),selection:$period) {
                    Text(orbitText("Tümü","All")).tag(0)
                    Text(format.date(loaded,template:"d MMM")).tag(1)
                    Text(format.date(loaded,template:"MMM y")).tag(2)
                }.labelsHidden().pickerStyle(.segmented).widgetInput()
                Picker(orbitText("Birim","Currency"),selection:$currency) {
                    ForEach(data.currencies,id:\.self){Text($0)}
                }.labelsHidden().fixedSize().widgetInput()
            }
            if summary.payments+summary.reversals==0 {
                Text(orbitText("Bu dönemde işlem yok.","No entries for this period.")).workType(17,WorkInk.gray)
                    .frame(maxHeight:.infinity)
            } else {
                HStack(alignment:.firstTextBaseline) {
                    Text("Net").workType(14,WorkInk.gray)
                    Text(WorkMath.render(summary.net)).workType(30,WorkInk.white,.bold,minimum:0.54)
                        .help(WorkMath.render(summary.net))
                    Text(currency).workType(15)
                }
                bars(summary)
                HStack(alignment:.top) {
                    metric(orbitText("İade","Refund")+" · \(summary.reversals)",amount:-summary.refunds,color:WorkInk.pink)
                    Spacer(minLength:6)
                    metric(orbitText("Brüt","Gross")+" · \(summary.payments)",amount:summary.sales,color:WorkInk.mint)
                }
                if let first=summary.start,let last=summary.end {
                    let a=format.date(first,template:"d MMM y"),b=format.date(last,template:"d MMM y")
                    Text(orbitText("İşlemler","Entries")+" · "+(a==b ? a:a+" – "+b)).workType(12,WorkInk.gray)
                }
            }
            Spacer(minLength:0)
            if let line=data.firstIssue {
                Text(orbitText("Atlanan satır","Skipped rows")+" · \(data.skipped)  "+orbitText("İlk hata","First error")+" · \(line)")
                    .workType(12,WorkInk.ember)
            }
            if missing>0 {
                Text(orbitText("Tarihsiz kayıtlar yalnızca Tümü’nde","Undated items only in All")+" · \(missing)")
                    .workType(12,WorkInk.gray)
            }
            Text(orbitText("Okundu","Imported")+" · "+format.date(loaded,template:"d MMM y")+" · "+format.time(loaded,seconds:true))
                .workType(12,WorkInk.gray)
        }
        .monospacedDigit()
    }
    private func metric(_ name:String,amount:Decimal,color:Color)->some View {
        let text=WorkMath.render(amount)
        return VStack(alignment:.leading,spacing:2) {
            Text(name).workType(12,WorkInk.gray)
            Text(text).workType(16,color,.semibold).help(text)
        }
    }
    private func bars(_ summary:LocalRevenue.Group)->some View {
        GeometryReader {space in
            let left=NSDecimalNumber(decimal:summary.refunds).doubleValue
            let right=NSDecimalNumber(decimal:summary.sales).doubleValue
            let total=max(left,right,Double.leastNonzeroMagnitude)
            let size=max(0,space.size.width/2-6)
            HStack(spacing:4) {
                RoundedRectangle(cornerRadius:4).fill(WorkInk.pink.gradient)
                    .frame(width:size*(left/total),height:16).frame(maxWidth:.infinity,alignment:.trailing)
                    .workReading(left/total,numeric:false)
                Capsule().fill(WorkInk.white).frame(width:2,height:24)
                RoundedRectangle(cornerRadius:4).fill(WorkInk.mint.gradient)
                    .frame(width:size*(right/total),height:16).frame(maxWidth:.infinity,alignment:.leading)
                    .workReading(right/total,numeric:false)
            }
        }.frame(height:24).accessibilityHidden(true)
    }
}

/// All session configuration, starting and stopping are serialized away from the UI thread.
private final class LocalCamera:ObservableObject,@unchecked Sendable {
    enum Issue {
        case permission,unavailable,start
        var label:String {
            switch self {
            case .permission:return orbitText("Kamera erişimi kapalı.","Camera access off.")
            case .unavailable:return orbitText("Kamera bulunamadı.","No camera available.")
            case .start:return orbitText("Kamera başlatılamadı.","Couldn’t start the camera.")
            }
        }
    }
    let session=AVCaptureSession()
    private let queue=DispatchQueue(label:"Orbit.mirror.session")
    @Published private(set) var wanted=false
    @Published private(set) var running=false
    @Published private(set) var issue:Issue?
    private let lock=NSLock()
    private var request:UUID?
    private func matches(_ id:UUID)->Bool {lock.withLock{request==id}}
    @MainActor func start() {
        guard !wanted else{return}
        issue=nil
        let id=UUID()
        lock.withLock {request=id}
        wanted=true
        Task {
            let allowed:Bool
            switch AVCaptureDevice.authorizationStatus(for:.video) {
            case .authorized:allowed=true
            case .notDetermined:allowed=await AVCaptureDevice.requestAccess(for:.video)
            default:allowed=false
            }
            guard wanted,matches(id) else{return}
            guard allowed else{wanted=false;issue = .permission;return}
            queue.async { [self] in
                guard matches(id) else{return}
                guard let device=AVCaptureDevice.default(for:.video),
                      let input=try? AVCaptureDeviceInput(device:device),session.canAddInput(input) else{
                    DispatchQueue.main.async { [weak self] in
                        guard let self,matches(id) else{return}
                        issue = .unavailable
                        stop()
                    }
                    return
                }
                session.beginConfiguration()
                if session.canSetSessionPreset(.hd1280x720){session.sessionPreset = .hd1280x720}
                session.addInput(input)
                session.commitConfiguration()
                guard matches(id) else{return}
                session.startRunning()
                let ok=session.isRunning
                DispatchQueue.main.async { [weak self] in
                    guard let self,matches(id) else{return}
                    running=ok
                    if !ok {issue = .start;stop()}
                }
            }
        }
    }
    @MainActor func stop() {
        guard wanted || running else{return}
        lock.withLock {request=nil}
        running=false
        wanted=false
        let session=self.session
        queue.async {
            if session.isRunning {session.stopRunning()}
            for input in session.inputs {session.removeInput(input)}
        }
    }
    deinit {
        let session=self.session
        queue.async {if session.isRunning {session.stopRunning()}}
    }
}

private final class LocalCaptureView:NSView {
    let preview=AVCaptureVideoPreviewLayer()
    weak var camera:LocalCamera?
    init(camera:LocalCamera) {
        self.camera=camera
        super.init(frame:.zero)
        wantsLayer=true
        preview.session=camera.session
        preview.videoGravity = .resizeAspectFill
        layer?.addSublayer(preview)
    }
    required init?(coder:NSCoder){nil}
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.frame=bounds
        CATransaction.commit()
    }
    func mirror() {
        guard let connection=preview.connection,connection.isVideoMirroringSupported else{return}
        connection.automaticallyAdjustsVideoMirroring=false
        connection.isVideoMirrored=true
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self,name:NSWindow.didChangeOcclusionStateNotification,object:nil)
        if let window {
            NotificationCenter.default.addObserver(self,selector:#selector(updateVisibility),
                name:NSWindow.didChangeOcclusionStateNotification,object:window)
        }
        updateVisibility()
    }
    @objc func updateVisibility() {
        if window?.occlusionState.contains(.visible) != true || isHiddenOrHasHiddenAncestor {camera?.stop()}
    }
}

private struct LocalPreview:NSViewRepresentable {
    @ObservedObject var camera:LocalCamera
    func makeNSView(context:Context)->LocalCaptureView {LocalCaptureView(camera:camera)}
    func updateNSView(_ view:LocalCaptureView,context:Context){if camera.running {view.mirror()}}
    static func dismantleNSView(_ view:LocalCaptureView,coordinator:()) {view.preview.session=nil}
}

private struct LocalMirrorIdle:View {
    var body:some View {
        VStack(spacing:13) {
            ZStack {
                Ellipse().fill(LinearGradient(colors:[Color.rgb(0x86b8ec),.rgb(0xc3e0fd),
                                                      .rgb(0x65719c),.rgb(0x3c476f)],startPoint:.topLeading,endPoint:.bottomTrailing))
                HStack(spacing:8) {
                    Rectangle().fill(.white.opacity(0.23)).frame(width:16)
                    Rectangle().fill(.white.opacity(0.2)).frame(width:6)
                }.rotationEffect(.degrees(39))
            }
            .frame(width:94,height:121).clipShape(Ellipse())
            .overlay(Ellipse().stroke(LinearGradient(colors:[WorkInk.gray,WorkInk.white,WorkInk.track],
                                                startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:4))
            .accessibilityHidden(true)
            Text(orbitText("Kamera kapalı","Camera off")).workType(17,WorkInk.white,.semibold)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}

private struct LocalMirror:View {
    @StateObject private var camera=LocalCamera()
    @State private var onScreen=false
    @State private var round=true
    var body:some View {
        VStack(spacing:10) {
            HStack {
                Text(orbitText("Ayna","Mirror")).workType(19,WorkInk.white,.bold)
                Spacer()
                if camera.running {
                    Label(orbitText("Açık","On"),systemImage:"video.fill").workType(14,WorkInk.mint)
                    Toggle(orbitText("Yuvarlak","Round"),isOn:$round).widgetInput()
                }
            }
            if camera.running {
                LocalPreview(camera:camera)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
                    .aspectRatio(round ? 1:4/3,contentMode:.fit)
                    .clipShape(RoundedRectangle(cornerRadius:round ? 160:14))
            } else if camera.wanted {
                ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity)
                    .accessibilityLabel(orbitText("Kamera bekleniyor","Waiting for camera"))
            } else {LocalMirrorIdle()}
            if let issue=camera.issue {Text(issue.label).workType(14,WorkInk.ember)}
            HStack {
                if camera.issue == .permission {
                    WorkButton(orbitText("Ayarlar","Settings"),symbol:"gearshape"){
                        if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"){
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
                WorkButton(camera.wanted ? orbitText("Kapat","Close"):orbitText("Kamerayı aç","Open camera"),
                           camera.wanted ? WorkInk.ember:WorkInk.ice,symbol:camera.wanted ? "video.slash":"video"){
                    if camera.wanted {camera.stop()} else if onScreen {camera.start()}
                }.disabled(!onScreen && !camera.wanted)
            }
        }
        .background{MeterVisibility(visible:$onScreen)}
        .onChange(of:onScreen){_,visible in if !visible {camera.stop()}}
        .workHideSensitive{camera.stop()}
        .onDisappear{camera.stop()}
        .onReceive(NotificationCenter.default.publisher(for:AVCaptureSession.wasInterruptedNotification,object:camera.session)){_ in
            camera.stop()
        }
        .onReceive(NotificationCenter.default.publisher(for:AVCaptureSession.runtimeErrorNotification,object:camera.session)){_ in
            camera.stop()
        }
    }
}
