import SwiftUI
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
            else { RevenueTile(example:tile.showsExample) }
        }
        .tint(tile.tint)
        .buttonStyle(.borderless)
        .inert(tile)
        .frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}

/// All session configuration, starting and stopping are serialized away from the UI thread.
private final class LocalCamera:ObservableObject,@unchecked Sendable {
    enum Issue {
        case permission,unavailable,start
        var label:String {
            switch self {
            case .permission:return orbitText("Kamera erişimi kapalı","Camera access off")
            case .unavailable:return orbitText("Kamera bulunamadı","No camera available")
            case .start:return orbitText("Kamera başlatılamadı","Couldn’t start the camera")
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

/// The mirror without a picture. One line says why, so the glass keeps its size in every state.
private struct LocalMirrorIdle:View {
    var issue:String?
    var waits=false
    private var line:String {
        issue ?? (waits ? orbitText("Kamera bekleniyor…","Waiting for camera…"):orbitText("Kamera kapalı","Camera off"))
    }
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
            .overlay {if waits {ProgressView().controlSize(.small).environment(\.colorScheme,.dark).transition(.opacity)}}
            .accessibilityHidden(true)
            Text(line).workType(15,issue == nil ? WorkInk.white:WorkInk.ember,.semibold)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}

private struct LocalMirror:View {
    @StateObject private var camera=LocalCamera()
    @State private var onScreen=false
    @State private var round=true
    @State private var slow=false
    var body:some View {
        VStack(spacing:10) {
            HStack {
                Text(orbitText("Ayna","Mirror")).workType(19,WorkInk.white,.bold)
                Spacer()
                if camera.running {
                    Label(orbitText("Açık","On"),systemImage:"video.fill").workType(14,WorkInk.mint)
                    Toggle(orbitText("Yuvarlak","Round"),isOn:$round).widgetInput()
                }
            }.frame(height:24)
            ZStack {
                if camera.running {
                    LocalPreview(camera:camera)
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                        .aspectRatio(round ? 1:4/3,contentMode:.fit)
                        .clipShape(RoundedRectangle(cornerRadius:round ? 160:14))
                        // It fades in, but it is gone at once when it has to hide.
                        .transition(.asymmetric(insertion:.opacity,removal:.identity))
                } else {
                    LocalMirrorIdle(issue:camera.issue?.label,waits:camera.wanted && slow).transition(.opacity)
                }
            }.frame(maxHeight:.infinity)
            HStack {
                if camera.issue == .permission {
                    WorkButton(orbitText("Ayarlar","Settings"),symbol:"gearshape"){
                        if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"){
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
                WorkButton(camera.wanted ? orbitText("Kapat","Close"):orbitText("Kamerayı aç","Open camera"),
                           camera.wanted ? nil:WorkInk.ice,symbol:camera.wanted ? "video.slash":"video"){
                    if camera.wanted {camera.stop()} else if onScreen {camera.start()}
                }.disabled(!onScreen && !camera.wanted)
            }
        }
        .workSlow(camera.wanted && !camera.running,$slow)
        .workChange(camera.running).workChange(slow).workChange(camera.issue)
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
