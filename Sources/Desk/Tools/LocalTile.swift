import SwiftUI
import UniformTypeIdentifiers
@preconcurrency import AVFoundation

struct LocalTile: View {
    @ObservedObject var tile: Tile
    var body: some View {
        Group {
            if tile.kind == .mirror {
                if tile.isPreview {
                    WorkGuide("camera","Yerleştirdikten sonra kamerayı aç. Ayna yalnızca önizleme gösterir, kayıt yapmaz.")
                } else {
                    LocalMirror()
                }
            }
            else { LocalImport() }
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
    @State private var currency=""
    @State private var period=0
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
                Image(systemName:"tablecells").font(.system(size:34)).foregroundStyle(WorkInk.mint)
                if failed {
                    Text(issue?.errorDescription ?? orbitText("Dosyaya erişilemiyor.","File unavailable."))
                        .font(.system(size:15,weight:.medium)).foregroundStyle(WorkInk.ember)
                } else {
                    Text(orbitText("Tutar, para birimi, tarih","Amount, currency, date")).workType(17,WorkInk.white,.semibold)
                    Text(orbitText("İadeler için eksi tutar kullan.","Enter refunds as negative amounts.")).workType(14,WorkInk.gray)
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
                    Text(orbitText("Bugün","Today")).tag(1)
                    Text(orbitText("Bu ay","Month")).tag(2)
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
                Capsule().fill(WorkInk.white).frame(width:2,height:24)
                RoundedRectangle(cornerRadius:4).fill(WorkInk.mint.gradient)
                    .frame(width:size*(right/total),height:16).frame(maxWidth:.infinity,alignment:.leading)
            }
        }.frame(height:24).accessibilityHidden(true)
    }
}

/// All session configuration, starting and stopping are serialized away from the UI thread.
private final class LocalCamera: ObservableObject, @unchecked Sendable {
    let session = AVCaptureSession()
    let queue = DispatchQueue(label:"Kiyi.camera.session")
    @Published var wanted = false
    @Published var running = false
    @Published var error = ""
    private var request = UUID()

    @MainActor func start() {
        guard !wanted else { return }
        error = ""
        let id = UUID()
        request = id
        wanted = true
        Task {
            let allowed = await AVCaptureDevice.requestAccess(for:.video)
            guard wanted, request == id else { return }
            guard allowed else { wanted = false; error = "Kamera izni verilmedi."; return }
            queue.async { [self] in
                if session.inputs.isEmpty {
                    guard let device = AVCaptureDevice.default(for:.video),
                          let input = try? AVCaptureDeviceInput(device:device),session.canAddInput(input) else {
                        DispatchQueue.main.async { [weak self] in
                            guard self?.request == id else { return }
                            self?.error = "Kameraya ulaşılamadı."
                            self?.wanted = false
                        }
                        return
                    }
                    session.beginConfiguration()
                    if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
                    session.addInput(input)
                    session.commitConfiguration()
                }
                session.startRunning()
                let ok = session.isRunning
                DispatchQueue.main.async { [weak self] in
                    guard let self, request == id else { return }
                    running = ok
                    if !ok { error = "Kamera başlatılamadı."; wanted = false }
                }
            }
        }
    }
    @MainActor func stop() {
        request = UUID()
        running = false
        wanted = false
        let session = self.session
        queue.async { if session.isRunning { session.stopRunning() } }
    }

    deinit {
        let session = self.session
        queue.async { if session.isRunning { session.stopRunning() } }
    }
}

private final class LocalCaptureView: NSView {
    let preview = AVCaptureVideoPreviewLayer()
    weak var camera: LocalCamera?
    var visible: ((Bool)->Void)?
    init(camera:LocalCamera) {
        self.camera = camera
        super.init(frame:.zero)
        wantsLayer = true
        preview.session = camera.session
        preview.videoGravity = .resizeAspectFill
        layer?.addSublayer(preview)
    }
    required init?(coder:NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        preview.frame = bounds
    }
    func mirror() {
        guard let connection = preview.connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = true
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
        let onScreen = window?.occlusionState.contains(.visible) == true
        if !onScreen && camera?.wanted == true { camera?.stop() }
        visible?(onScreen)
    }
}

private struct LocalPreview: NSViewRepresentable {
    @ObservedObject var camera: LocalCamera
    @Binding var onScreen:Bool
    func makeNSView(context:Context) -> LocalCaptureView {
        let view = LocalCaptureView(camera:camera)
        view.visible = { state in DispatchQueue.main.async { onScreen = state } }
        return view
    }
    func updateNSView(_ view:LocalCaptureView,context:Context) {
        if camera.running { view.mirror() }
    }
    static func dismantleNSView(_ view:LocalCaptureView,coordinator:()) {
        view.visible = nil
        view.camera?.stop()
        view.preview.session = nil
    }
}

private struct LocalMirror: View {
    @StateObject private var camera = LocalCamera()
    @State private var onScreen = false
    @State private var round = true
    var body: some View {
        VStack(spacing:8) {
            HStack {
                WorkHeading("Ayna","camera")
                Spacer()
                Toggle("Yuvarlak",isOn:$round)
            }
            ZStack {
                LocalPreview(camera:camera,onScreen:$onScreen)
                    .clipShape(RoundedRectangle(cornerRadius:round ? 120 : 14))
                    .frame(width:236,height:236).opacity(camera.running ? 1 : 0)
                if !camera.running {
                    WorkGuide("video",camera.wanted ? "Kamera bekleniyor…" : camera.error.isEmpty ?
                        "Yalnızca canlı önizleme. Ses alınmaz, kayıt yapılmaz. Pencere tamamen örtülünce kamera durur." : camera.error)
                }
            }
            Button(camera.wanted ? "Kapat" : "Kamerayı aç") {
                if camera.wanted { camera.stop() } else { camera.start() }
            }.disabled(!onScreen).buttonStyle(.borderedProminent)
        }
        .onDisappear { camera.stop() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.willSleepNotification)) { _ in
            camera.stop()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)) { _ in
            camera.stop()
        }
    }
}
