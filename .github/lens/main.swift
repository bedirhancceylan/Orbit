import AppKit
import SwiftUI
import Vision

@MainActor func picture() -> CGImage {
    let art = ImageRenderer(content: Text(verbatim: "ORBIT STUDIO 2048").font(.system(size: 72, weight: .bold))
        .foregroundStyle(.black).frame(width: 960, height: 300).background(Color.white))
    return art.cgImage!
}
nonisolated func old(_ image: CGImage, accurate: Bool = true, detect: Bool = true, languages: [String] = [], cpu: Bool = false) throws -> String {
    let handler = VNImageRequestHandler(cgImage: image)
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = accurate ? .accurate : .fast
    request.automaticallyDetectsLanguage = detect
    if !languages.isEmpty { request.recognitionLanguages = languages }
    if cpu, let devices = try? request.supportedComputeStageDevices {
        for (stage, list) in devices { for device in list { if case .cpu = device { request.setComputeDevice(device, for: stage) } } }
    }
    try handler.perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " / ")
}
nonisolated func codes(_ image: CGImage) throws -> String {
    let request = VNDetectBarcodesRequest(); request.symbologies = [.qr]
    try VNImageRequestHandler(cgImage: image).perform([request]); return "\(request.results?.count ?? -1) codes"
}
nonisolated func modern(_ image: CGImage, fast: Bool = false) async throws -> String {
    var request = RecognizeTextRequest(); request.recognitionLevel = fast ? .fast : .accurate; request.automaticallyDetectsLanguage = true
    return try await request.perform(on: image).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " / ")
}
func report(_ name: String, _ work: () async throws -> String) async {
    let start = Date()
    do { let text = try await work(); print("OK   \(name): \(text) (\(Int(Date().timeIntervalSince(start) * 1000)) ms)") }
    catch { print("FAIL \(name): \(String(describing: error).replacingOccurrences(of: "\n", with: " ").prefix(300)) (\(Int(Date().timeIntervalSince(start) * 1000)) ms)") }
}
let image = await picture()
print(ProcessInfo.processInfo.operatingSystemVersionString)
await report("detached task, as Orbit does") { try await Task.detached { try old(image) }.value }
await report("detached task again") { try await Task.detached { try old(image) }.value }
await report("dispatch queue") { try await withCheckedThrowingContinuation { next in DispatchQueue.global(qos: .userInitiated).async { next.resume(with: Result { try old(image) }) } } }
await report("dispatch queue, no language detection") { try await withCheckedThrowingContinuation { next in DispatchQueue.global().async { next.resume(with: Result { try old(image, detect: false) }) } } }
await report("dispatch queue, tr and en") { try await withCheckedThrowingContinuation { next in DispatchQueue.global().async { next.resume(with: Result { try old(image, detect: false, languages: ["tr-TR", "en-US"]) }) } } }
await report("dispatch queue, processor only") { try await withCheckedThrowingContinuation { next in DispatchQueue.global().async { next.resume(with: Result { try old(image, cpu: true) }) } } }
await report("dispatch queue, fast") { try await withCheckedThrowingContinuation { next in DispatchQueue.global().async { next.resume(with: Result { try old(image, accurate: false) }) } } }
await report("detached task, fast") { try await Task.detached { try old(image, accurate: false) }.value }
await report("new request") { try await modern(image) }
await report("new request, fast") { try await modern(image, fast: true) }
await report("qr codes") { try codes(image) }
await report("main thread") { try await MainActor.run { try old(image) } }
await report("detached task at the end") { try await Task.detached { try old(image) }.value }
print("languages", (try? VNRecognizeTextRequest().supportedRecognitionLanguages().count) ?? -1)
