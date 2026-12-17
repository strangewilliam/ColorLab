import Foundation
import AppKit
import CoreGraphics

// ColorLab 应用图标生成器：纯 CoreGraphics 矢量绘制，输出 .iconset 目录，再由 iconutil 转 .icns。
// 用法：swiftc make_icon.swift -o make_icon && ./make_icon <输出.iconset路径>

func hsv(_ h: Double, _ s: Double, _ v: Double) -> CGColor {
    let c = v * s
    let hp = h.truncatingRemainder(dividingBy: 360) / 60
    let x = c * (1 - abs(hp.truncatingRemainder(dividingBy: 2) - 1))
    let m = v - c
    let r: Double, g: Double, b: Double
    switch Int(hp) {
    case 0: (r, g, b) = (c, x, 0)
    case 1: (r, g, b) = (x, c, 0)
    case 2: (r, g, b) = (0, c, x)
    case 3: (r, g, b) = (0, x, c)
    case 4: (r, g, b) = (x, 0, c)
    default: (r, g, b) = (c, 0, x)
    }
    return CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(),
                   components: [r + m, g + m, b + m, 1])!
}

func roundedRect(_ r: CGRect, radius: CGFloat) -> CGPath {
    let p = CGMutablePath()
    let rr = min(radius, min(r.width, r.height) / 2)
    p.move(to: CGPoint(x: r.minX + rr, y: r.minY))
    p.addLine(to: CGPoint(x: r.maxX - rr, y: r.minY))
    p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY),
             tangent2End: CGPoint(x: r.maxX, y: r.minY + rr), radius: rr)
    p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - rr))
    p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY),
             tangent2End: CGPoint(x: r.maxX - rr, y: r.maxY), radius: rr)
    p.addLine(to: CGPoint(x: r.minX + rr, y: r.maxY))
    p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY),
             tangent2End: CGPoint(x: r.minX, y: r.maxY - rr), radius: rr)
    p.addLine(to: CGPoint(x: r.minX, y: r.minY + rr))
    p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY),
             tangent2End: CGPoint(x: r.minX + rr, y: r.minY), radius: rr)
    p.closeSubpath()
    return p
}

func drawIcon(size: Int) -> CGImage {
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                              bytesPerRow: 0, space: cs,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        fatalError("context")
    }
    let s = CGFloat(size)

    // 圆角方形底板（macOS 图标惯例）
    let board = CGRect(x: s * 0.06, y: s * 0.06, width: s * 0.88, height: s * 0.88)
    let boardPath = roundedRect(board, radius: s * 0.20)
    ctx.saveGState()
    ctx.addPath(boardPath)
    ctx.clip()
    if let grad = CGGradient(colorsSpace: cs,
                             colors: [hsv(215, 0.28, 0.16), hsv(225, 0.35, 0.08)] as CFArray,
                             locations: [0, 1]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s),
                               end: CGPoint(x: s, y: 0), options: [])
    }
    // 顶部柔光
    if let glow = CGGradient(colorsSpace: cs,
                             colors: [CGColor(colorSpace: cs, components: [1, 1, 1, 0.10])!,
                                      CGColor(colorSpace: cs, components: [1, 1, 1, 0])!] as CFArray,
                             locations: [0, 1]) {
        ctx.drawLinearGradient(glow, start: CGPoint(x: s * 0.5, y: s),
                               end: CGPoint(x: s * 0.5, y: s * 0.35), options: [])
    }
    ctx.restoreGState()

    let cx = s / 2, cy = s / 2
    let outer = s * 0.34
    let inner = s * 0.20

    // 色相环：逐段填充，模拟 macOS 色轮的连续渐变
    let steps = 720
    for i in 0..<steps {
        let a0 = Double(i) / Double(steps) * 360
        let a1 = Double(i + 1) / Double(steps) * 360 + 0.6
        let path = CGMutablePath()
        path.addArc(center: CGPoint(x: cx, y: cy), radius: outer,
                    startAngle: a0 * .pi / 180, endAngle: a1 * .pi / 180, clockwise: false)
        path.addArc(center: CGPoint(x: cx, y: cy), radius: inner,
                    startAngle: a1 * .pi / 180, endAngle: a0 * .pi / 180, clockwise: true)
        path.closeSubpath()
        ctx.setFillColor(hsv(a0, 0.92, 1))
        ctx.addPath(path)
        ctx.fillPath()
    }

    // 环内外细描边
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0, 0, 0, 0.25])!)
    ctx.setLineWidth(s * 0.006)
    ctx.addArc(center: CGPoint(x: cx, y: cy), radius: outer + s * 0.003,
               startAngle: 0, endAngle: 2 * .pi, clockwise: false)
    ctx.strokePath()

    // 中央暗盘
    ctx.setFillColor(hsv(220, 0.30, 0.11))
    ctx.fillEllipse(in: CGRect(x: cx - inner, y: cy - inner,
                               width: inner * 2, height: inner * 2))

    // 中央选中的青色色块（呼应工具主题色）
    let core = s * 0.115
    ctx.setFillColor(hsv(192, 0.72, 0.72))
    ctx.fillEllipse(in: CGRect(x: cx - core, y: cy - core,
                               width: core * 2, height: core * 2))
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.9])!)
    ctx.setLineWidth(s * 0.010)
    ctx.strokeEllipse(in: CGRect(x: cx - core, y: cy - core,
                                 width: core * 2, height: core * 2))

    // 准星十字
    let arm = s * 0.155
    let tick = s * 0.007
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.96])!)
    ctx.setLineCap(.round)
    ctx.setLineWidth(tick)
    let cross = CGMutablePath()
    cross.move(to: CGPoint(x: cx - arm, y: cy))
    cross.addLine(to: CGPoint(x: cx - core * 0.55, y: cy))
    cross.move(to: CGPoint(x: cx + core * 0.55, y: cy))
    cross.addLine(to: CGPoint(x: cx + arm, y: cy))
    cross.move(to: CGPoint(x: cx, y: cy - arm))
    cross.addLine(to: CGPoint(x: cx, y: cy - core * 0.55))
    cross.move(to: CGPoint(x: cx, y: cy + core * 0.55))
    cross.addLine(to: CGPoint(x: cx, y: cy + arm))
    ctx.addPath(cross)
    ctx.strokePath()

    return ctx.makeImage()!
}

let args = CommandLine.arguments
guard args.count > 1 else { fatalError("usage: make_icon <output.iconset>") }
let outDir = URL(fileURLWithPath: args[1])
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let spec: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
]
for (name, px) in spec {
    let img = drawIcon(size: px)
    let rep = NSBitmapImageRep(cgImage: img)
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("png \(name)") }
    try png.write(to: outDir.appendingPathComponent(name))
}
print("iconset 已生成: \(outDir.path)")
