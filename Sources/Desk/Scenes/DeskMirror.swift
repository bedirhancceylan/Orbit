import AppKit
import CoreImage
import ScreenCaptureKit
import SwiftUI

/// The picture lives in exactly the same coordinates as the painted LCD.
/// macOS window frames have a bottom-left origin. The video has a top-left origin.
enum DeskProjection {
    static let screen = CGRect(x:3, y:3, width:94, height:62)
    static let lid = CGAffineTransform(a:0.88, b:-0.408, c:0.325, d:0.815, tx:30, ty:63)
    static func fit(_ size:CGSize) -> CGRect {
        guard size.width.isFinite, size.height.isFinite, size.width >= 1, size.height >= 1 else { return .zero }
        let scale = min(screen.width / size.width, screen.height / size.height)
        let w = size.width * scale, h = size.height * scale
        return CGRect(x:screen.midX-w/2, y:screen.midY-h/2, width:w, height:h)
    }

    static func configuration(for size:CGSize, economize:Bool) -> SCStreamConfiguration? {
        let config = SCStreamConfiguration()
        let fit = DeskProjection.fit(size)
        guard !fit.isEmpty else { return nil }
        config.width = max(2,Int((fit.width * 2).rounded()) * 2)
        config.height = max(2,Int((fit.height * 2).rounded()) * 2)
        config.scalesToFit = true
        config.preservesAspectRatio = true
        config.minimumFrameInterval = CMTime(value:1, timescale:economize ? 3 : 8)
        config.queueDepth = 3
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = true
        config.ignoreShadowsSingleWindow = true
        config.capturesAudio = false
        config.captureMicrophone = false
        config.streamName = "Orbit · Desk"
        return config
    }

    static func mask(window:CGRect, display:CGRect, primaryTop:CGFloat, video:CGRect) -> CGRect? {
        guard display.width > 0, display.height > 0, !video.isEmpty else { return nil }
        let lcd = screen.applying(lid).insetBy(dx:-3,dy:-3)
        let region = CGRect(x:window.minX + lcd.minX * window.width/252,
                            y:primaryTop - window.maxY + lcd.minY * window.height/252,
                            width:lcd.width * window.width/252, height:lcd.height * window.height/252)
            .intersection(display)
        guard !region.isEmpty else { return nil }
        return CGRect(x:video.minX + (region.minX-display.minX) * video.width / display.width,
                      y:video.minY + (region.minY-display.minY) * video.height / display.height,
                      width:region.width * video.width/display.width,
                      height:region.height * video.height/display.height).insetBy(dx:-0.5, dy:-0.5)
    }
}

struct DeskPicture {
    let image: CGImage
    let frame: CGRect
    let mask: CGRect?
}

/// Only the small LCD observes updates. The table, keyboard, shadows, battery
/// gauge, inspector and controls do not invalidate on each frame.
@MainActor final class DeskLCD: ObservableObject {
    @Published fileprivate(set) var picture:DeskPicture?
}

@MainActor final class DeskMirrorSession: NSObject, ObservableObject {
    enum Phase { case idle, choosing, connecting, active }
    private(set) static weak var owner:DeskMirrorSession?
    @Published private(set) var phase:Phase = .idle
    @Published private(set) var message:String?
    let lcd = DeskLCD()
    private weak var host:NSWindow?
    private var receiver:DeskVideoReceiver?
    private var stream:SCStream?
    private var display:CGRect?
    private var deadline:Task<Void, Never>?
    private var previousConfiguration:SCContentSharingPickerConfiguration?
    private var previousLimit:Int?
    private var generation = UUID()
    var inUse:Bool { phase != .idle }

    func attach(_ window:NSWindow) {
        if host !== window {
            stop()
            host = window
        }
    }
    func detach(_ window:NSWindow) {
        guard host === window else { return }
        stop()
        host = nil
    }

    // No picker registration, permission request, screen enumeration, or
    // capture occurs until this method is invoked by a user action.
    func choose() {
        guard !inUse else { return }
        guard let host, host.occlusionState.contains(.visible) else {
            message = orbitText("Önce masaüstündeki Desk kartını görünür yapın.","Reveal Desk on your desktop first.")
            return
        }
        guard Self.owner == nil else {
            message = orbitText("Önce diğer Desk kartındaki yansıtmayı durdurun.","Stop mirroring on the other Desk first.")
            return
        }
        let picker = SCContentSharingPicker.shared
        Self.owner = self
        message = nil
        phase = .choosing
        let output = DeskVideoReceiver(session:self, generation:generation)
        receiver = output
        previousConfiguration = picker.defaultConfiguration
        previousLimit = picker.maximumStreamCount
        var options = SCContentSharingPickerConfiguration()
        options.allowedPickerModes = [.singleWindow]
        if #available(macOS 15.2, *) { options.allowedPickerModes.insert(.singleDisplay) }
        if let id = Bundle.main.bundleIdentifier { options.excludedBundleIDs = [id] }
        options.excludedWindowIDs = NSApp.windows.compactMap { $0.windowNumber > 0 ? $0.windowNumber : nil }
        options.allowsChangingSelectedContent = false
        picker.defaultConfiguration = options
        picker.maximumStreamCount = 1
        picker.add(output)
        watchLifecycle(host)
        picker.isActive = true
        picker.present()
        timeout(after:90)
    }

    private func watchLifecycle(_ window:NSWindow) {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self, selector:#selector(stopNow(_:)), name:name, object:nil)
        }
        let center = NotificationCenter.default
        for name in [NSApplication.willTerminateNotification, NSApplication.didChangeScreenParametersNotification] {
            center.addObserver(self, selector:#selector(stopNow(_:)), name:name, object:nil)
        }
        center.addObserver(self, selector:#selector(stopNow(_:)), name:NSWindow.willCloseNotification, object:window)
        DistributedNotificationCenter.default().addObserver(self, selector:#selector(lockScreen(_:)), name:.init("com.apple.screenIsLocked"), object:nil)
    }

    @objc private nonisolated func lockScreen(_ notification:Notification) {
        Task { @MainActor [weak self] in self?.stop() }
    }
    @objc private func stopNow(_ notification:Notification) { stop() }

    func stop() {
        guard inUse else { return }
        generation = UUID()
        phase = .idle
        lcd.picture = nil
        deadline?.cancel()
        deadline = nil
        display = nil
        let picker = SCContentSharingPicker.shared
        if let receiver { picker.remove(receiver) }
        picker.isActive = false
        if let previousConfiguration { picker.defaultConfiguration = previousConfiguration }
        picker.maximumStreamCount = previousLimit
        previousConfiguration = nil
        Self.owner = nil
        if let stream {
            if let receiver { try? stream.removeStreamOutput(receiver, type:.screen) }
            stream.stopCapture(completionHandler:nil)
        }
        stream = nil
        receiver = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }

    func dismissMessage() { message = nil }

    fileprivate func finished(_ id:UUID, failed:Bool) {
        guard id == generation else { return }
        stop()
        if failed {
            message = orbitText("Yansıtma başlatılamadı veya kesildi. Desk görünürken macOS seçicisinden yeniden izin verin. Korumalı içerik boş görünebilir.",
                                "Mirroring failed or was interrupted. Keep Desk visible and select a source again. Protected content may appear blank.")
        }
    }

    private func timeout(after seconds:Int) {
        deadline?.cancel()
        deadline = Task { [weak self, generation] in
            do { try await Task.sleep(for:.seconds(seconds)) } catch { return }
            self?.finished(generation, failed:true)
        }
    }

    fileprivate func selected(_ filter:SCContentFilter, id:UUID) {
        guard generation == id, phase == .choosing, let receiver else { return }
        guard host?.occlusionState.contains(.visible) == true else { stop(); return }
        switch filter.style {
        case .window:
            if #available(macOS 15.2, *), filter.includedWindows.contains(where:{
                $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
            }) { finished(id,failed:true); return }
        case .display:
            guard #available(macOS 15.2, *), let selected = filter.includedDisplays.first else {
                finished(id,failed:true)
                return
            }
            display = CGDisplayBounds(selected.displayID)
        default:
            finished(id,failed:true)
            return
        }
        phase = .connecting
        let constrained = ProcessInfo.processInfo.isLowPowerModeEnabled || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard let config = DeskProjection.configuration(for:filter.contentRect.size, economize:constrained) else {
            finished(id,failed:true)
            return
        }
        let stream = SCStream(filter:filter, configuration:config, delegate:receiver)
        self.stream = stream
        do {
            try stream.addStreamOutput(receiver, type:.screen, sampleHandlerQueue:receiver.queue)
        } catch {
            finished(id,failed:true)
            return
        }
        timeout(after:12)
        Task { @MainActor [weak self] in
            guard self?.generation == id else { return }
            do {
                try await stream.startCapture()
                if self?.generation != id { try? await stream.stopCapture() }
            } catch {
                self?.finished(id,failed:true)
            }
        }
    }

    fileprivate func show(_ image:CGImage, id:UUID) {
        guard id == generation, phase == .connecting || phase == .active else { return }
        guard let host, host.occlusionState.contains(.visible) else { stop(); return }
        if phase != .active {
            deadline?.cancel()
            deadline = nil
            phase = .active
        }
        let frame = DeskProjection.fit(CGSize(width:image.width,height:image.height))
        let mask = display.flatMap {
            DeskProjection.mask(window:host.frame,display:$0,primaryTop:NSScreen.screens.first?.frame.maxY ?? 0,video:frame)
        }
        lcd.picture = DeskPicture(image:image,frame:frame,mask:mask)
    }
}

/// A fresh receiver for each explicit click prevents late callbacks from a
/// previous picker/stream from crossing into another session.
private final class DeskVideoReceiver:NSObject, SCContentSharingPickerObserver, SCStreamOutput, SCStreamDelegate {
    weak var session:DeskMirrorSession?
    let generation:UUID
    let queue = DispatchQueue(label:"Orbit.Desk.pixels",qos:.utility)
    private lazy var context = CIContext(options:[.cacheIntermediates:false])
    private let pending = DispatchSemaphore(value:1)
    init(session:DeskMirrorSession, generation:UUID) {
        self.session = session
        self.generation = generation
    }
    func contentSharingPicker(_ picker:SCContentSharingPicker, didUpdateWith filter:SCContentFilter, for stream:SCStream?) {
        guard stream == nil else { return }
        Task { @MainActor [weak session, generation] in session?.selected(filter,id:generation) }
    }
    func contentSharingPicker(_ picker:SCContentSharingPicker, didCancelFor stream:SCStream?) {
        end(false)
    }
    func contentSharingPickerStartDidFailWithError(_ error:Error) { end(true) }
    func stream(_ stream:SCStream,didStopWithError error:Error) {
        end((error as NSError).code != SCStreamError.Code.userStopped.rawValue)
    }
    private func end(_ failed:Bool) {
        Task { @MainActor [weak session, generation] in session?.finished(generation,failed:failed) }
    }
    func stream(_ stream:SCStream, didOutputSampleBuffer sample:CMSampleBuffer, of type:SCStreamOutputType) {
        guard type == .screen, sample.isValid,
              let metadata = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary:false) as? [[SCStreamFrameInfo:Any]],
              let raw = metadata.first?[.status] as? Int, let status = SCFrameStatus(rawValue:raw) else { return }
        switch status {
        case .idle: return
        case .blank, .suspended, .stopped: end(false); return
        case .started, .complete: break
        @unknown default: return
        }
        guard let buffer = sample.imageBuffer, pending.wait(timeout:.now()) == .success else { return }
        let source = CIImage(cvPixelBuffer:buffer)
        guard let frame = context.createCGImage(source,from:source.extent) else {
            pending.signal()
            end(true)
            return
        }
        Task { @MainActor [weak session, generation, pending] in
            defer { pending.signal() }
            session?.show(frame,id:generation)
        }
    }
}
