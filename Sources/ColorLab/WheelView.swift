import SwiftUI
import AppKit

/// 圆形色相/饱和度色轮：角度 = 色相，半径 = 饱和度，下方明度滑块
struct WheelView: View {
    @Binding var color: ColorModel
    @State private var disk: CGImage?

    private let imageSize = 512

    private var brightness: Double { color.hsv.v }
    private var quantizedBrightness: Int { Int((brightness * 100).rounded()) }

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                let rect = CGRect(
                    x: (geo.size.width - side) / 2,
                    y: (geo.size.height - side) / 2,
                    width: side,
                    height: side
                )
                ZStack {
                    if let disk {
                        Canvas { context, _ in
                            context.draw(disk, in: rect)
                        }
                        .overlay(
                            Circle()
                                .stroke(Color.secondary.opacity(0.35), lineWidth: 1)
                                .frame(width: side, height: side)
                        )
                    }

                    Canvas { context, _ in
                        let hsv = color.hsv
                        let angle = hsv.h * Double.pi / 180
                        let radius = rect.width / 2 * 0.99 * hsv.s
                        let p = CGPoint(
                            x: rect.midX + cos(angle) * radius,
                            y: rect.midY - sin(angle) * radius
                        )
                        let cross = Path { path in
                            path.move(to: CGPoint(x: p.x - 9, y: p.y))
                            path.addLine(to: CGPoint(x: p.x + 9, y: p.y))
                            path.move(to: CGPoint(x: p.x, y: p.y - 9))
                            path.addLine(to: CGPoint(x: p.x, y: p.y + 9))
                        }
                        context.stroke(cross, with: .color(.black), lineWidth: 3)
                        context.stroke(cross, with: .color(.white), lineWidth: 1.2)
                        context.fill(
                            Circle().path(in: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)),
                            with: .color(.white)
                        )
                    }
                    .allowsHitTesting(false)

                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0).onChanged { value in
                                pick(from: value.location, in: geo.size)
                            }
                        )
                }
            }
            .frame(height: 232)

            HStack(spacing: 8) {
                Text("明度")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 32, alignment: .leading)
                brightnessSlider
                Text("\(Int((brightness * 100).rounded()))%")
                    .font(.caption)
                    .monospacedDigit()
                    .frame(width: 34, alignment: .trailing)
            }
        }
        .task(id: quantizedBrightness) {
            disk = WheelRenderer.image(
                size: imageSize,
                brightness: Double(quantizedBrightness) / 100
            )
        }
    }

    private func pick(from point: CGPoint, in size: CGSize) {
        let cx = size.width / 2
        let cy = size.height / 2
        let rmax = min(size.width, size.height) / 2 * 0.99
        let dx = point.x - cx
        let dy = cy - point.y
        let s = min(max(hypot(dx, dy) / rmax, 0), 1)
        var h = atan2(dy, dx) * 180 / Double.pi
        if h < 0 { h += 360 }
        color = ColorModel(hsv: HSV(h: h, s: s, v: brightness), alpha: color.alpha)
    }

    private var brightnessSlider: some View {
        let hsv = color.hsv
        let pure = ColorModel(hsv: HSV(h: hsv.h, s: hsv.s, v: 1)).swiftColor
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                LinearGradient(colors: [.black, pure], startPoint: .leading, endPoint: .trailing)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                Circle()
                    .fill(.white)
                    .frame(width: 14, height: 14)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .offset(x: geo.size.width * brightness - 7)
            }
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(.separator, lineWidth: 0.5))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { g in
                    let v = min(max(g.location.x / max(geo.size.width, 1), 0), 1)
                    color = ColorModel(
                        hsv: HSV(h: hsv.h, s: hsv.s, v: v),
                        alpha: color.alpha
                    )
                }
            )
        }
        .frame(height: 16)
    }
}

/// 预渲染色轮位图：仅在明度变化时生成，避免拖拽时每帧重算
private enum WheelRenderer {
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
                let index = (y * size + x) * 4
                bytes[index] = UInt8((rgb.r * 255).rounded())
                bytes[index + 1] = UInt8((rgb.g * 255).rounded())
                bytes[index + 2] = UInt8((rgb.b * 255).rounded())
                bytes[index + 3] = 255
            }
        }

        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = bytes.withUnsafeMutableBytes({ raw -> CGContext? in
            guard let base = raw.baseAddress else { return nil }
            return CGContext(
                bitmapData: base,
                bytesPerRow: size * 4,
                width: size,
                height: size,
                bitsPerComponent: 8,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: info
            )
        }) else { return nil }
        return context.makeImage()
    }
}
