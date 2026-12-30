import AppKit

@main struct IconMaker {
    @MainActor static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        // Adjacent 2x and 1x slots can share a raster. Keep the small artwork distinct.
        var previous: (width: Int, small: Bool, png: Data)?
        for d in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let width = d * scale, small = d <= 32
                let png: Data
                if let cached = previous, cached.width == width, cached.small == small {
                    png = cached.png
                } else {
                    png = try render(width: width, small: small)
                    previous = (width, small, png)
                }
                let name = "icon_\(d)x\(d)" + (scale == 2 ? "@2x" : "") + ".png"
                try png.write(to: folder.appendingPathComponent(name))
            }
        }
    }

    @MainActor private static func render(width: Int, small: Bool) throws -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: width,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let graphics = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = graphics
        graphics.cgContext.scaleBy(x: CGFloat(width)/1024, y: CGFloat(width)/1024)
        OrbitMark.draw(graphics.cgContext,small:small)
        NSGraphicsContext.restoreGraphicsState()
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return png
    }
}
