import Foundation
import AppKit
import CoreGraphics

// MARK: - 位图工具

func colorlabImage(from bytes: [UInt8], width: Int, height: Int) -> CGImage? {
    var mutable = bytes
    let info = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = mutable.withUnsafeMutableBytes({ raw -> CGContext? in
        guard let base = raw.baseAddress else { return nil }
        return CGContext(
            data: base,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: info
        )
    }) else { return nil }
    return ctx.makeImage()
}

func colorlabCheckerboard(_ ctx: CGContext, _ rect: CGRect, cell: CGFloat = 7) {
    ctx.saveGState()
    ctx.clip(to: rect)
    var row = 0
    var y = rect.minY
    while y < rect.maxY {
        var col = 0
        var x = rect.minX
        while x < rect.maxX {
            let r = CGRect(x: x, y: y, width: cell, height: cell)
            ctx.setFillColor((row + col) % 2 == 0
                ? NSColor.gray.withAlphaComponent(0.32).cgColor
                : NSColor.white.cgColor)
            ctx.fill(r)
            x += cell
            col += 1
        }
        y += cell
        row += 1
    }
    ctx.restoreGState()
}

func colorlabRoundedPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
    let r = min(radius, min(rect.width, rect.height) / 2)
    let path = CGMutablePath()
    path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
    path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY),
                tangent2End: CGPoint(x: rect.maxX, y: rect.minY + r), radius: r)
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
    path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
                tangent2End: CGPoint(x: rect.maxX - r, y: rect.maxY), radius: r)
    path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
    path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
                tangent2End: CGPoint(x: rect.minX, y: rect.maxY - r), radius: r)
    path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
    path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY),
                tangent2End: CGPoint(x: rect.minX + r, y: rect.minY), radius: r)
    path.closeSubpath()
    return path
}

// MARK: - 色轮底图

enum WheelRenderer {
    static func image(size: Int, brightness: Double) -> CGImage? {
        guard size > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        let cx = Double(size) / 2
        let cy = Double(size) / 2
        let radius = cx * 0.99

        for y in 0..<size {
            for x in 0..<size {
                let dx = Double(x) + 0.5 - cx
                let dy = cy - (Double(y) + 0.5)
                let r = hypot(dx, dy)
                guard r <= radius else { continue }
                var h = atan2(dy, dx) * 180 / Double.pi
                if h < 0 { h += 360 }
                let s = min(max(r / radius, 0), 1)
                let rgb = ColorConverter.hsvToRGB(HSV(h: h, s: s, v: brightness))
                let i = (y * size + x) * 4
                bytes[i] = UInt8((rgb.r * 255).rounded())
                bytes[i + 1] = UInt8((rgb.g * 255).rounded())
                bytes[i + 2] = UInt8((rgb.b * 255).rounded())
                bytes[i + 3] = 255
            }
        }
        return colorlabImage(from: bytes, width: size, height: size)
    }

    /// 色相环底图：环形（甜甜圈），角度=色相，内外半径之间为实色，其余透明
    static func hueRing(size: Int, saturation: Double = 1, brightness: Double = 1) -> CGImage? {
        guard size > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        let cx = Double(size) / 2
        let cy = Double(size) / 2
        let outer = cx * 0.98
        let inner = outer * 0.62

        for y in 0..<size {
            for x in 0..<size {
                let dx = Double(x) + 0.5 - cx
                let dy = cy - (Double(y) + 0.5)
                let r = hypot(dx, dy)
                guard r <= outer, r >= inner else { continue }
                var h = atan2(dy, dx) * 180 / Double.pi
                if h < 0 { h += 360 }
                let rgb = ColorConverter.hsvToRGB(HSV(h: h, s: saturation, v: brightness))
                let i = (y * size + x) * 4
                bytes[i] = UInt8((rgb.r * 255).rounded())
                bytes[i + 1] = UInt8((rgb.g * 255).rounded())
                bytes[i + 2] = UInt8((rgb.b * 255).rounded())
                bytes[i + 3] = 255
            }
        }
        return colorlabImage(from: bytes, width: size, height: size)
    }
}

// MARK: - CIE 色度图底图

enum DiagramRenderer {
    static let minX = 0.0
    static let maxX = 0.85
    static let minY = 0.0
    static let maxY = 0.85

    static func image(size: Int) -> CGImage? {
        guard size > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        let polygon = ColorScience.locusPolygon

        for py in 0..<size {
            for px in 0..<size {
                let x = minX + (Double(px) / Double(size)) * (maxX - minX)
                let y = maxY - (Double(py) / Double(size)) * (maxY - minY)
                guard ColorScience.isInsidePolygon(xyPoint(x: x, y: y), polygon: polygon) else { continue }
                let rgb = ColorScience.xyToDisplayRGB(xyPoint(x: x, y: y))
                let i = (py * size + px) * 4
                bytes[i] = UInt8((rgb.r * 255).rounded())
                bytes[i + 1] = UInt8((rgb.g * 255).rounded())
                bytes[i + 2] = UInt8((rgb.b * 255).rounded())
                bytes[i + 3] = 255
            }
        }
        return colorlabImage(from: bytes, width: size, height: size)
    }
}

// MARK: - 渐变预览位图

enum GradientRenderer {
    static func image(width: Int, height: Int, stops: [GradientStop], angle: Double,
                      kind: GradientKind, space: InterpolationSpace) -> CGImage? {
        guard width > 0, height > 0, !stops.isEmpty else { return nil }
        let sorted = stops.sorted { $0.position < $1.position }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let rad = angle * Double.pi / 180
        let dx = cos(rad), dy = sin(rad)

        for y in 0..<height {
            for x in 0..<width {
                let nx = (Double(x) + 0.5) / Double(width)
                let ny = 1.0 - (Double(y) + 0.5) / Double(height)
                let t: Double
                if kind == .linear {
                    t = 0.5 + (nx - 0.5) * dx + (ny - 0.5) * dy
                } else {
                    let aspect = Double(height) / Double(width)
                    t = hypot(nx - 0.5, (ny - 0.5) * aspect) * 2
                }
                let c = GradientEngine.color(at: min(max(t, 0), 1), stops: sorted, space: space)
                let i = (y * width + x) * 4
                bytes[i] = UInt8((c.rgb.r * 255).rounded())
                bytes[i + 1] = UInt8((c.rgb.g * 255).rounded())
                bytes[i + 2] = UInt8((c.rgb.b * 255).rounded())
                bytes[i + 3] = 255
            }
        }
        return colorlabImage(from: bytes, width: width, height: height)
    }
}

// MARK: - 屏幕吸管

final class AppKitScreenSampler: NSObject {
    var onSample: ((NSColor) -> Void)?
    private var sampler: NSColorSampler?

    func sample() {
        let s = NSColorSampler()
        sampler = s
        s.show(selectionHandler: { [weak self] color in
            guard let color else { return }
            DispatchQueue.main.async { self?.onSample?(color) }
        })
    }
}
