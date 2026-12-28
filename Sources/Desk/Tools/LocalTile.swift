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

private struct LocalImport: View {
    @State private var sales: LocalRevenue?
    @State private var source: URL?
    @State private var busy = false
    @State private var error = ""
    @State private var currency = ""
    @State private var period = "Tümü"

    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                WorkHeading("Gelir özeti","chart.pie")
                Spacer()
                if source != nil {
                    Button("Yenile",systemImage:"arrow.clockwise") { if let source { load(source) } }.labelStyle(.iconOnly)
                    Button("Kapat") { reset() }
                }
                Button("CSV seç") {
                    let type = UTType.commaSeparatedText
                    if let url = workChoose([type]).first { load(url) }
                }
            }.disabled(busy)
            if busy { ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity) }
            else if let sales { revenue(sales) }
            else {
                WorkGuide("tablecells", "CSV başlıkları\namount, currency, date\n\nÖrnek satır\n120.50, TRY, 2026-03-21\n\nİadeler için eksi tutar kullan.")
            }
            if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.orange) }
            if let source {
                Text(source.lastPathComponent).font(.caption).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
            } else if !busy {
                Text("Yerel dosya • 32 MB sınırı • Kaydedilmez").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    func revenue(_ data:LocalRevenue) -> some View {
        let summary = data.group(currency,period:period == "Tümü" ? nil : period == "Bugün" ? .day : .month)
        let missing = data.entries.filter { $0.date == nil }.count
        return VStack(alignment:.leading,spacing:9) {
            HStack {
                Picker("Dönem",selection:$period) {
                    ForEach(["Tümü","Bugün","Bu ay"],id:\.self) { Text($0) }
                }.labelsHidden().pickerStyle(.segmented)
                Picker("Birim",selection:$currency) {
                    ForEach(data.currencies,id:\.self) { Text($0) }
                }.labelsHidden().fixedSize()
            }
            Text(summary.net.formatted()).font(.system(size:32,weight:.semibold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.6)
            Text("İadeler sonrası toplam • \(currency)").font(.caption)
            HStack {
                metric("Satış • \(summary.payments)",summary.sales.formatted())
                metric("İade • \(summary.reversals)",summary.refunds.formatted())
            }
            Spacer(minLength:0)
            Text("Atlanan \(data.skipped) satır. Tarihsiz \(missing) satır yalnızca Tümü görünümünde.").font(.caption2)
        }
    }
    func metric(_ label:String,_ value:String) -> some View {
        VStack(alignment:.leading,spacing:3) {
            Text(value).lineLimit(1).minimumScaleFactor(0.5).font(.system(.headline,design:.rounded)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,alignment:.leading).padding(8).workCard()
    }

    func reset() {
        error = ""
        sales = nil
        source = nil
        period = "Tümü"
        currency = ""
    }

    func load(_ url:URL) {
        reset()
        busy = true
        Task {
            defer { busy = false }
            do {
                sales = try await Task.detached(priority:.utility) {
                    try LocalRevenue.read(localReadText(url))
                }.value
                currency = sales?.currencies.first ?? ""
                source = url
            } catch { self.error = error.localizedDescription }
        }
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
