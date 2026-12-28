import AppKit

// Draw the icon at each native resolution, without external artwork.
@main struct IconMaker {
@MainActor static func main() throws {
for d in [16,32,128,256,512] {
    for scale in [1,2] {
        let width = d * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: width,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let graphics = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = graphics
        graphics.cgContext.scaleBy(x: CGFloat(width)/1024, y: CGFloat(width)/1024)
        OrbitMark.draw(graphics.cgContext,small:d<=32)
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(d)x\(d)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using:.png,properties:[:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(name))
    }
}

}}
