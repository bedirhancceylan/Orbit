#!/usr/bin/env swift
// swift Scripts/QA/Measure.swift
// Reads only generated review PNGs. Coordinates in design pixels, origin top left.
// The reference numbers are independent of the renderers, from sections 5–7 and 9.
// These are geometry and contrast probes, not a similarity score or OCR.
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/Review")
var issues = 0
func warning(_ message: String) { issues += 1; print("  ! \(message)") }
func f(_ value: Double) -> String { String(format: "%.1f", value) }

struct RGB {
    let r, g, b: Int
    var blue: Bool { b > 140 && b - r > 85 && g - r > 15 && b - g > 50 }
    var green: Bool { g > 145 && g - r > 55 && g - b > 30 }
    var white: Bool { min(r, g, b) >= 175 }
    var hex: String { String(format: "#%02X%02X%02X", r, g, b) }
}

struct Box {
    let x, y, w, h: Int
    init(_ x: Int, _ y: Int, _ w: Int, _ h: Int) { self.x = x; self.y = y; self.w = w; self.h = h }
    var xs: Range<Int> { x..<(x+w) }
    var ys: Range<Int> { y..<(y+h) }
    var cx: Double { Double(x) + Double(w)/2 }
    var cy: Double { Double(y) + Double(h)/2 }
    var description: String { "[\(x),\(y) \(w)×\(h)]" }
}

struct Mask {
    var points: [CGPoint] = []
    var box: Box? {
        guard let first = points.first else { return nil }
        var minX = Int(first.x), minY = Int(first.y)
        var maxX = minX, maxY = minY
        for point in points.dropFirst() {
            let x = Int(point.x), y = Int(point.y)
            minX = min(minX, x)
            minY = min(minY, y)
            maxX = max(maxX, x)
            maxY = max(maxY, y)
        }
        return Box(minX, minY, maxX - minX + 1, maxY - minY + 1)
    }

    // Centered algebraic circle fit. Partial battery arcs cannot use their bbox center.
    func circle() -> (x: Double, y: Double, diameter: Double, thickness: Double)? {
        let n = Double(points.count)
        guard n >= 50 else { return nil }
        let mx = points.map(\.x).reduce(0,+)/n, my = points.map(\.y).reduce(0,+)/n
        var xx = 0.0, xy = 0.0, yy = 0.0, xr = 0.0, yr = 0.0
        for p in points {
            let x = p.x - mx, y = p.y - my, r = x*x + y*y
            xx += x*x; yy += y*y; xy += x*y; xr += x*r; yr += y*r
        }
        let d = 2 * (xx*yy - xy*xy)
        guard d > 0 else { return nil }
        let x = mx + (yy*xr - xy*yr)/d, y = my + (xx*yr - xy*xr)/d
        let radii = points.map { hypot($0.x - x, $0.y - y) }.sorted()
        // Robust outer and inner edge estimates, excluding antialiasing outliers.
        let low = radii[Int(n*0.025)], high = radii[Int(n*0.975)]
        let stroke = (high-low)/0.95
        return (x, y, low + high + stroke, stroke)
    }
}

struct Raster {
    let pixels: [UInt8]
    let width: Int

    init?(_ name: String, _ w: Int, _ h: Int) {
        let url = root.appendingPathComponent(name + ".png")
        guard let data = try? Data(contentsOf: url), let bitmap = NSBitmapImageRep(data: data),
              let image = bitmap.cgImage else { warning("Okunamadı  \(url.path)"); return nil }
        guard image.width % w == 0, image.height % h == 0, image.width/w == image.height/h else {
            warning("\(name)  \(image.width)×\(image.height) boyutu \(w)×\(h) ile orantılı değil")
            return nil
        }
        // Decode to a temporary sRGB RGBA buffer, normalizing only integer Retina scales.
        var bytes = [UInt8](repeating: 0, count: w*h*4)
        let decoded = bytes.withUnsafeMutableBytes { ptr -> Bool in
            guard let ctx = CGContext(data: ptr.baseAddress, width: w, height: h, bitsPerComponent: 8,
                bytesPerRow: w*4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
                else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard decoded else { warning("\(name)  sRGB dönüşümü başarısız"); return nil }
        pixels = bytes; width = w
        print("\n\(name)  \(image.width)×\(image.height)   @\(image.width/w)x")
    }

    subscript(_ x: Int, _ y: Int) -> RGB {
        let i = (y*width+x)*4
        return RGB(r: Int(pixels[i]), g: Int(pixels[i+1]), b: Int(pixels[i+2]))
    }

    func mask(_ area: Box, _ match: (RGB) -> Bool) -> Mask {
        var mask = Mask()
        for y in area.ys {
            for x in area.xs where match(self[x,y]) {
                mask.points.append(CGPoint(x: Double(x)+0.5, y: Double(y)+0.5))
            }
        }
        return mask
    }

    func probe(_ label: String, _ area: Box, _ tx: Double, _ ty: Double,
               leading: Bool = false, match: (RGB) -> Bool = { $0.white }) {
        guard let box = mask(area, match).box else { warning("\(label) bulunamadı"); return }
        let x = leading ? Double(box.x) : box.cx
        let dx = x-tx, dy = box.cy-ty
        print("  \(label)  \(box.description)  \(leading ? "sol/orta" : "merkez") \(f(x)),\(f(box.cy))  Δ \(f(dx)),\(f(dy))")
        if max(abs(dx), abs(dy)) > 2 { warning("\(label) konum farkı > 2 px") }
    }

    @discardableResult
    func ring(_ label: String, _ x: Int, _ y: Int, _ diameter: Int, battery: Bool = false) -> CGPoint? {
        let radius = battery ? 40 : diameter/2 + 6
        let area = Box(x-radius, y-radius, radius*2, radius*2)
        var arc = mask(area, { battery ? $0.green : $0.blue })
        if battery { arc.points.removeAll { hypot($0.x-Double(x), $0.y-Double(y)) < 21 } } // lightning
        guard let fit = arc.circle(), let box = arc.box else { warning("\(label) halka bulunamadı"); return nil }
        let dx = fit.x - Double(x), dy = fit.y - Double(y)
        let offset = "  Δ\(battery ? "≈" : "") \(f(dx)),\(f(dy))"
        print("  \(label)  \(box.description)  merkez \(f(fit.x)),\(f(fit.y))\(offset)  Ø≈\(f(fit.diameter))  çizgi≈\(f(fit.thickness))")
        if battery {
            if !(59...65).contains(fit.diameter) || !(4.5...6.5).contains(fit.thickness) || max(abs(dx),abs(dy)) > 2 {
                warning("\(label) boyut ve konumunu gözle kontrol et")
            }
        } else if max(abs(dx),abs(dy)) > 2 || abs(fit.diameter - Double(diameter)) > 3 {
            warning("\(label) halka tolerans dışında")
        }
        return CGPoint(x: fit.x, y: fit.y)
    }

    // Locate faint edges by summing signed green channel jumps over straight segments.
    // This ignores narrow intersections with wallpaper paths or other foreground details.
    func contour(_ target: Box, radius: Int, search: Int) -> Box? {
        func edge(_ near: Int, _ horizontal: Bool) -> Int? {
            let from = (horizontal ? target.x : target.y) + radius
            let to = (horizontal ? target.x + target.w : target.y + target.h) - radius
            var best = 0, position = near
            for i in near-search...near+search {
                var jump = 0
                for j in from..<to {
                    jump += horizontal ? self[j,i].g-self[j,i-1].g : self[i,j].g-self[i-1,j].g
                }
                if abs(jump) > best { best = abs(jump); position = i }
            }
            return best > (to-from)*2 ? position : nil
        }
        guard let x = edge(target.x, false), let y = edge(target.y, true),
              let endX = edge(target.x+target.w, false), let endY = edge(target.y+target.h, true) else { return nil }
        return Box(x, y, endX-x, endY-y)
    }

    func surface(_ target: Box) {
        guard let box = contour(target, radius: 29, search: 5) else { warning("Cam sınırı bulunamadı"); return }
        print("  Cam kenar tepeleri  \(box.description)  hedef \(target.description)")
        if max(abs(box.w-target.w), abs(box.h-target.h)) > 3 || max(abs(box.x-target.x),abs(box.y-target.y)) > 2 {
            warning("Cam sınırını gözle kontrol et")
        }
    }

    func timer() {
        // Local design coordinates given in the brief, translated by (114,142).
        surface(Box(114,142,296,139))
        ring("Halka", 163,192,69)
        probe("Play", Box(145,173,39,37), 165,192)
        probe("5:00", Box(203,157,104,43), 211,182, leading: true)
        probe("of 5 min", Box(203,201,99,25), 211,212, leading: true, match: { $0.g > 145 })
        let reset = Box(358,178,35,35)
        let base = self[358,194]
        probe("Reset", reset, 376,193, match: { $0.g > base.g + 9 && $0.r > base.r + 7 })
        for (i, cx) in [152,206,262,317,371].enumerated() {
            let label = ["1","3","5","10","25"][i]
            let chip = Box(cx-24,234,48,32)
            let box = i == 2 ? mask(Box(cx-27,231,54,38), { $0.blue }).box : contour(chip, radius: 11, search: 3)
            guard let box else { warning("\(label) dk sınırı bulunamadı"); continue }
            print("  \(label) dk\(i == 2 ? " seçili" : "")  \(box.description)  merkez \(f(box.cx)),\(f(box.cy))  Δ \(f(box.cx-Double(cx))),\(f(box.cy-250))")
            if max(abs(box.cx-Double(cx)), abs(box.cy-250)) > 2 || max(abs(box.w-48),abs(box.h-32)) > 3 {
                warning("\(label) dk kapsülünü gözle kontrol et")
            }
        }
        print("  sRGB örnekleri  kenar \(self[250,142].hex)  iç \(self[250,151].hex)  halka \(self[163,159].hex)  seçili dolgu \(self[250,250].hex)")
    }

    func pair() {
        surface(Box(96,46,96,96))
        ring("Kare", 144,94,74)
        probe("5:00", Box(118,67,51,26),144,82)
        probe("Play", Box(132,97,24,19),144,106)
        surface(Box(224,46,204,96))
        ring("Geniş", 258,81,47)
        probe("5:00", Box(286,62,66,23),291,74, leading: true)
        probe("Seçim", Box(302,105,47,30),326,121, match: { $0.blue })
    }

    func panorama() {
        ring("Timer",334,331,59)
        probe("Seçim", Box(391,362,54,38),418,381, match: { $0.blue })
        // B battery centers estimated at x≈2200/2323/2444 in the 3272px-wide
        // supplied image, converted to width 2048. The brief specifies equal spacing.
        let batteries = [1377,1454,1530].enumerated().compactMap { index, x in
            ring("Pil \(index+1)", x,195,63, battery: true)
        }
        if batteries.count == 3 {
            let a = batteries[1].x-batteries[0].x, b = batteries[2].x-batteries[1].x
            print("  Pil aralıkları  \(f(a)), \(f(b))   sRGB \(self[Int(batteries[0].x)+28,195].hex)")
            if abs(a-b) > 2 || abs(batteries[1].x-1454) > 2 || batteries.contains(where: { abs($0.y - 195) > 2 }) {
                warning("Pil hizalamasını gözle kontrol et")
            }
        }
        let temperature = mask(Box(834,379,149,74), { $0.white })
        let weatherX = 827, weatherY = 314
        var divider = 0, best = 0
        for x in 1096...1112 {
            let score = (331..<659).reduce(0) { $0 + (self[x,$1].g - self[x-2,$1].g) }
            if score > best { divider = x; best = score }
        }
        let hours = (0..<5).filter { i in
            mask(Box(845+50*i,531,40,54), { $0.white }).points.count > 50
        }
        let ranges = (0..<7).filter { i in
            mask(Box(1199,352+i*28,66,17), { $0.g > 171 && abs($0.b-$0.r) >= 36 }).points.count > 60
        }
        let temperatureBox = temperature.box
        print("  Weather  28° \(temperatureBox?.description ?? "—")  ayraç x≈\(divider-weatherX)  saat \(hours.count)/5  tahmin \(ranges.count)/7")
        if let t = temperatureBox {
            print("  28° mürekkep sol üstü \(t.x-weatherX),\(t.y-weatherY)  (font kutusu farklıdır)")
        }
        if abs(divider-weatherX-278) > 2 || hours.count != 5 || ranges.count != 7 || temperature.points.count < 500 {
            warning("Weather ayrıntılarını gözle kontrol et")
        }
        // A flat surface or wallpaper alone should not pass. Ignore outer 9px, then
        // count bright, high-contrast edges in green channel (text, bars and lines).
        var counts: [String] = []
        for (index, area) in panels.enumerated() {
            var hits = 0
            let right = min(area.x+area.w-9, width-2)
            for y in (area.y+9)..<(area.y+area.h-9) {
                for x in (area.x+9)..<right {
                    let i = (y*width+x)*4+1
                    let g = Int(pixels[i])
                    if g > 153 && (g-Int(pixels[i-8]) > 36 || g-Int(pixels[i+8]) > 36 ||
                                   g-Int(pixels[i-8*width]) > 36 || g-Int(pixels[i+8*width]) > 36) { hits += 1 }
                }
            }
            counts.append("\(index+1)=\(hits)")
            if hits < 50 { warning("ID \(index+1) düşük kontrast veya boş bölge") }
        }
        print("  Kontrastlı piksel  " + counts.joined(separator: " "))
        print("  CPU yüzey  \(self[1748,448].hex)")
    }
}

// Same 23 independent regions for each surface, including the four partial panels.
let panels = [
    Box(25,21,386,252), Box(426,21,118,252), Box(559,155,252,118),
    Box(25,289,252,118), Box(292,289,252,118), Box(559,289,252,252),
    Box(25,422,252,118), Box(292,422,252,118), Box(25,556,252,118),
    Box(292,556,252,118), Box(559,556,252,118), Box(25,689,252,118),
    Box(827,314,486,361), Box(1328,155,252,118), Box(1328,289,252,118),
    Box(1328,422,252,252), Box(1595,21,252,252), Box(1595,289,252,118),
    Box(1595,422,252,252), Box(1862,21,252,252), Box(1862,289,252,118),
    Box(1862,422,252,252), Box(1862,689,252,118)
]
print("Tasarım pikseli • sol üst başlangıç • [x,y en×boy] renk maskesi • Δ ölçüm − hedef")
Raster("Timer-A",524,422)?.timer()
Raster("Timer-Pair",524,188)?.pair()
if CommandLine.arguments.contains("--windows") {
    Raster("Desktop-Scene",524,422)?.timer()
    Raster("Window-Timer-A",524,422)?.timer()
    Raster("Window-Timer-Pair",524,188)?.pair()
}
for style in ["Clear","Dark","Liquid"] { Raster("B-"+style,2048,824)?.panorama() }
print("\n\(issues) uyarı. Eşikler yaklaşık ölçüm verir. Bölge kontrolü metin veya benzerlik doğrulaması değildir.")
if issues > 0 { exit(1) }
