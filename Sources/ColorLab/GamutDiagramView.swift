import SwiftUI
import AppKit

/// CIE 1931 xy 色度图：马蹄形光谱轨迹 + 色域三角形 + 黑体轨迹 + 白点 + 当前颜色
struct GamutDiagramView: View {
    @Binding var color: ColorModel
    @State var gamut: ColorSpaceGamut = .srgb
    @State var kelvin: Double = 6500
    @State var duv: Double = 0.0
    @State private var background: CGImage?

    var diagramSize: CGFloat = 300

    private static let minX = 0.0
    private static let maxX = 0.85
    private static let minY = 0.0
    private static let maxY = 0.85

    private var whitePoint: xyPoint {
        ColorTemperature.whitePoint(kelvin: kelvin, duv: duv)
    }

    private var currentPoint: xyPoint { color.chromaticity }

    private var outOfGamut: Bool {
        !ColorScience.isInsideTriangle(currentPoint, triangle: gamut.triangle)
    }

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .controlBackgroundColor))

                if let background {
                    Canvas { context, _ in
                        context.draw(
                            background,
                            in: CGRect(x: 0, y: 0, width: diagramSize, height: diagramSize)
                        )
                    }
                    .allowsHitTesting(false)
                }

                Canvas { context, size in
                    drawGrid(&context, size)
                    drawLocus(&context, size)
                    drawTriangle(&context, size)
                    drawRadial(&context, size)
                    drawWhitePoint(&context, size)
                    drawCurrentPoint(&context, size)
                }
                .allowsHitTesting(false)

                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0).onChanged { value in
                            pick(from: value.location, in: CGSize(width: diagramSize, height: diagramSize))
                        }
                    )
            }
            .frame(width: diagramSize, height: diagramSize)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator, lineWidth: 0.5))

            controls
        }
        .task {
            if background == nil {
                background = DiagramRenderer.image(size: 700)
            }
        }
    }

    // MARK: - 控件

    private var controls: some View {
        VStack(spacing: 8) {
            HStack {
                Text("色彩空间").font(.caption).foregroundStyle(.secondary)
                Picker("", selection: $gamut) {
                    ForEach(ColorSpaceGamut.allCases) { space in
                        Text(space.displayName).tag(space)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            HStack(spacing: 8) {
                Text("色温").font(.caption).foregroundStyle(.secondary).frame(width: 34)
                Slider(value: $kelvin, in: 2000...10000, step: 50)
                Text("\(Int(kelvin))K").font(.caption).monospacedDigit().frame(width: 46, alignment: .trailing)
            }

            HStack(spacing: 8) {
                Text("色调").font(.caption).foregroundStyle(.secondary).frame(width: 34)
                Slider(value: $duv, in: -0.08...0.08, step: 0.002)
                Text(String(format: "%+.3f", duv))
                    .font(.caption).monospacedDigit().frame(width: 46, alignment: .trailing)
            }

            HStack(spacing: 6) {
                Text(String(format: "白点  x %.4f  y %.4f", whitePoint.x, whitePoint.y))
                Spacer()
                if outOfGamut {
                    Label("超出色域", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else {
                    Label("色域内", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }
            .font(.caption)

            Text("当前色  " + color.xyText + "   ·   拖动画布可直接取点")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - 绘制

    private func cgPoint(_ p: xyPoint, _ size: CGSize) -> CGPoint {
        CGPoint(
            x: (p.x - Self.minX) / (Self.maxX - Self.minX) * size.width,
            y: (Self.maxY - p.y) / (Self.maxY - Self.minY) * size.height
        )
    }

    private func drawGrid(_ ctx: inout GraphicsContext, _ size: CGSize) {
        var path = Path()
        for v in stride(from: 0.1, through: 0.8, by: 0.1) {
            let px = cgPoint(xyPoint(x: v, y: 0), size).x
            path.move(to: CGPoint(x: px, y: 0))
            path.addLine(to: CGPoint(x: px, y: size.height))
            let py = cgPoint(xyPoint(x: 0, y: v), size).y
            path.move(to: CGPoint(x: 0, y: py))
            path.addLine(to: CGPoint(x: size.width, y: py))
        }
        ctx.stroke(path, with: .color(.white.opacity(0.12)), lineWidth: 0.5)
    }

    private func drawLocus(_ ctx: inout GraphicsContext, _ size: CGSize) {
        var path = Path()
        var first = true
        for k in stride(from: 2000, through: 15000, by: 100) {
            let p = cgPoint(ColorTemperature.planckianLocus(Double(k)), size)
            if first { path.move(to: p); first = false } else { path.addLine(to: p) }
        }
        ctx.stroke(
            path,
            with: .color(.white.opacity(0.75)),
            style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])
        )
    }

    private func drawTriangle(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let vertices = gamut.triangle.map { cgPoint($0, size) }
        var path = Path()
        path.move(to: vertices[0])
        path.addLine(to: vertices[1])
        path.addLine(to: vertices[2])
        path.closePath()

        ctx.fill(path, with: .color(Color.accentColor.opacity(0.07)))
        ctx.stroke(path, with: .color(Color.accentColor), lineWidth: 1.6)

        let names = ["R", "G", "B"]
        for (index, vertex) in vertices.enumerated() {
            ctx.fill(
                Circle().path(in: CGRect(x: vertex.x - 2.5, y: vertex.y - 2.5, width: 5, height: 5)),
                with: .color(.white)
            )
            ctx.stroke(
                Circle().path(in: CGRect(x: vertex.x - 2.5, y: vertex.y - 2.5, width: 5, height: 5)),
                with: .color(.black.opacity(0.6)),
                lineWidth: 0.8
            )
            ctx.draw(
                Text(names[index]).font(.system(size: 9, weight: .bold)).foregroundStyle(.white),
                at: CGPoint(x: vertex.x + 5, y: vertex.y - 9),
                anchor: .topLeading
            )
        }
    }

    private func drawRadial(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let a = cgPoint(whitePoint, size)
        let b = cgPoint(currentPoint, size)
        var path = Path()
        path.move(to: a)
        path.addLine(to: b)
        ctx.stroke(
            path,
            with: .color(color.swiftColor.opacity(0.9)),
            style: StrokeStyle(lineWidth: 1.2, dash: [3, 2])
        )
    }

    private func drawWhitePoint(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let p = cgPoint(whitePoint, size)
        ctx.fill(
            Circle().path(in: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)),
            with: .color(.white)
        )
        ctx.stroke(
            Circle().path(in: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)),
            with: .color(.black.opacity(0.75)),
            lineWidth: 1
        )
    }

    private func drawCurrentPoint(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let p = cgPoint(currentPoint, size)
        let rect = CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)
        ctx.fill(Circle().path(in: rect), with: .color(color.swiftColor))
        ctx.stroke(Circle().path(in: rect), with: .color(color.contrastingColor), lineWidth: 2)
    }

    private func pick(from point: CGPoint, in size: CGSize) {
        let x = Self.minX + point.x / max(size.width, 1) * (Self.maxX - Self.minX)
        let y = Self.maxY - point.y / max(size.height, 1) * (Self.maxY - Self.minY)
        let rgb = ColorScience.xyToDisplayRGB(xyPoint(x: x, y: y))
        color = ColorModel(rgb: rgb, alpha: color.alpha)
    }
}

/// 色度图静态彩色背景，只生成一次
private enum DiagramRenderer {
    static func image(size: Int) -> CGImage? {
        guard size > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        let polygon = ColorScience.locusPolygon
        let minX = 0.0, maxX = 0.85, minY = 0.0, maxY = 0.85

        for py in 0..<size {
            for px in 0..<size {
                let x = minX + (Double(px) / Double(size)) * (maxX - minX)
                let y = maxY - (Double(py) / Double(size)) * (maxY - minY)
                guard ColorScience.isInsidePolygon(xyPoint(x: x, y: y), polygon: polygon) else { continue }
                let rgb = ColorScience.xyToDisplayRGB(xyPoint(x: x, y: y))
                let index = (py * size + px) * 4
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
