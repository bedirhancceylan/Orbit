import AVFoundation
// frames MOVIE: how many pictures of each second differ from the one before, without the menu bar.
let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
let gate = DispatchSemaphore(value: 0)
Task {
    defer { gate.signal() }
    guard let track = try? await asset.loadTracks(withMediaType: .video).first, let reader = try? AVAssetReader(asset: asset) else { print("no movie"); return }
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    reader.add(output)
    reader.startReading()
    var last: [UInt8]?, counts = [Int: Int](), all = 0, gaps = [Double](), moved: Double?
    while let sample = output.copyNextSampleBuffer() {
        guard let image = CMSampleBufferGetImageBuffer(sample) else { continue }
        let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        CVPixelBufferLockBaseAddress(image, .readOnly)
        let base = CVPixelBufferGetBaseAddress(image)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRow(image)
        let width = CVPixelBufferGetWidth(image), height = CVPixelBufferGetHeight(image)
        var now = [UInt8]()
        now.reserveCapacity(width * height / 9)
        for y in stride(from: 60, to: height, by: 3) { for x in stride(from: 0, to: width, by: 3) { now.append(base[y * row + x * 4 + 1]) } }
        CVPixelBufferUnlockBaseAddress(image, .readOnly)
        all += 1
        if let last, last.count == now.count {
            var different = 0
            for i in now.indices where abs(Int(now[i]) - Int(last[i])) > 2 { different += 1 }
            if different > 3 { counts[Int(time), default: 0] += 1; if let moved { gaps.append(time - moved) }; moved = time }
        }
        last = now
    }
    let seconds = (0..<(counts.keys.max() ?? 0)).map { counts[$0] ?? 0 }
    print("pictures \(all), changed in each second:", seconds.map(String.init).joined(separator: " "))
    print("longest pause \(String(format: "%.0f", (gaps.max() ?? 0) * 1000)) ms")
}
gate.wait()
