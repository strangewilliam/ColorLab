import Foundation

enum InterpolationSpace: String, CaseIterable, Identifiable {
    case srgb
    case linearRGB
    case oklab
    case oklch
    case hsl

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .srgb: return "sRGB"
        case .linearRGB: return "Linear RGB"
        case .oklab: return "OKLab"
        case .oklch: return "OKLCH"
        case .hsl: return "HSL"
        }
    }

    /// CSS Color 4 的插值空间标识
    var cssToken: String {
        switch self {
        case .srgb: return ""
        case .linearRGB: return " in srgb-linear"
        case .oklab: return " in oklab"
        case .oklch: return " in oklch shorter hue"
        case .hsl: return " in hsl shorter hue"
        }
    }

    /// 核心插值公式（t = 相邻色标间的归一化位置 0→1）
    var formula: String {
        switch self {
        case .srgb: return "Cᵢ = Aᵢ + (Bᵢ − Aᵢ)·t   (i = R,G,B，gamma 编码值直接插值)"
        case .linearRGB: return "Cᵢ = sRGB⁻¹(Aᵢ)·(1−t) + sRGB⁻¹(Bᵢ)·t，再编码回 sRGB"
        case .oklab: return "(L,a,b) = (1−t)·OKLab(A) + t·OKLab(B)，再转回 sRGB"
        case .oklch: return "C = (1−t)·Cₐ + t·Cᵦ；L 线性；h = hₐ + Δh·t (Δh ∈ [−180°,180°])，再转回 sRGB"
        case .hsl: return "h = hₐ + Δh·t (Δh ∈ [−180°,180°])；s,l 线性插值"
        }
    }

    /// 空间特性说明（为什么选择它）
    var note: String {
        switch self {
        case .srgb: return "gamma 空间直接混合，快但中间调易发灰、偏暗"
        case .linearRGB: return "线性光混合，物理正确，亮度过渡更均匀"
        case .oklab: return "感知均匀，默认推荐，过渡不发灰、不偏色"
        case .oklch: return "极坐标感知空间，色相走短弧、彩度保持，互补色过渡不发灰"
        case .hsl: return "色相走最短弧，适合绕色相环的颜色过渡"
        }
    }

    /// 界面上显示的精简公式（完整公式见 formula / tooltip）
    var shortFormula: String {
        switch self {
        case .srgb: return "Cᵢ = Aᵢ + (Bᵢ − Aᵢ)·t"
        case .linearRGB: return "Cᵢ = sRGB⁻¹(Aᵢ)·(1−t) + sRGB⁻¹(Bᵢ)·t"
        case .oklab: return "(L,a,b) = (1−t)·Lab(A) + t·Lab(B)"
        case .oklch: return "C,L 线性；h = hₐ + Δh·t"
        case .hsl: return "h = hₐ + Δh·t；s,l 线性"
        }
    }

    /// sRGB 反 gamma（用于备注展示）：u ≤ 0.04045 → u/12.92，否则 ((u+0.055)/1.055)^2.4
    static let srgbInverseNote = "sRGB⁻¹(u) = u≤0.04045 ? u/12.92 : ((u+0.055)/1.055)^2.4"
}

enum GradientKind: String, CaseIterable, Identifiable {
    case linear
    case radial

    var id: String { rawValue }
    var displayName: String { self == .linear ? "线性" : "径向" }
}

struct GradientStop: Identifiable, Equatable {
    let id: UUID
    var position: Double
    var color: ColorModel

    init(id: UUID = UUID(), position: Double, color: ColorModel) {
        self.id = id
        self.position = min(max(position, 0), 1)
        self.color = color
    }
}

enum GradientEngine {

    static func color(at t: Double, stops: [GradientStop], space: InterpolationSpace) -> ColorModel {
        let sorted = stops.sorted { $0.position < $1.position }
        guard let first = sorted.first else { return ColorModel(red: 0, green: 0, blue: 0) }
        if t <= first.position { return first.color }
        guard let last = sorted.last else { return first.color }
        if t >= last.position { return last.color }

        for i in 0..<(sorted.count - 1) {
            let a = sorted[i]
            let b = sorted[i + 1]
            if t >= a.position && t <= b.position {
                let span = b.position - a.position
                let k = span > 0 ? (t - a.position) / span : 0
                return interpolate(a.color, b.color, k, space)
            }
        }
        return first.color
    }

    private static func interpolate(_ a: ColorModel, _ b: ColorModel, _ k: Double,
                                    _ space: InterpolationSpace) -> ColorModel {
        let alpha = a.alpha + (b.alpha - a.alpha) * k
        switch space {
        case .srgb:
            return ColorModel(
                red: a.rgb.r + (b.rgb.r - a.rgb.r) * k,
                green: a.rgb.g + (b.rgb.g - a.rgb.g) * k,
                blue: a.rgb.b + (b.rgb.b - a.rgb.b) * k,
                alpha: alpha
            )
        case .linearRGB:
            let lin = RGB(
                lerp(ColorConverter.toLinear(a.rgb.r), ColorConverter.toLinear(b.rgb.r), k),
                lerp(ColorConverter.toLinear(a.rgb.g), ColorConverter.toLinear(b.rgb.g), k),
                lerp(ColorConverter.toLinear(a.rgb.b), ColorConverter.toLinear(b.rgb.b), k)
            )
            return ColorModel(
                red: ColorConverter.toSRGB(lin.r),
                green: ColorConverter.toSRGB(lin.g),
                blue: ColorConverter.toSRGB(lin.b),
                alpha: alpha
            )
        case .oklab:
            let la = ColorConverter.rgbToOKLab(a.rgb)
            let lb = ColorConverter.rgbToOKLab(b.rgb)
            let mixed = OKLabValue(
                L: lerp(la.L, lb.L, k),
                a: lerp(la.a, lb.a, k),
                b: lerp(la.b, lb.b, k)
            )
            return ColorModel(rgb: ColorConverter.okLabToRGB(mixed), alpha: alpha)
        case .oklch:
            let ca = ColorConverter.rgbToOKLCH(a.rgb)
            let cb = ColorConverter.rgbToOKLCH(b.rgb)
            // 极低彩度端（灰/黑白）色相无意义，借用另一端，避免无意义的旋转
            let ha = ca.c < 0.001 ? cb.h : ca.h
            let hb = cb.c < 0.001 ? ca.h : cb.h
            let dh = shortestHueDelta(ha, hb)
            let ch = OKLCHValue(
                L: lerp(ca.L, cb.L, k),
                c: lerp(ca.c, cb.c, k),
                h: (ha + dh * k + 360).truncatingRemainder(dividingBy: 360)
            )
            return ColorModel(rgb: ColorConverter.okLCHToRGB(ch), alpha: alpha)
        case .hsl:
            let ha = a.hsl, hb = b.hsl
            let dh = shortestHueDelta(ha.h, hb.h)
            let hsl = HSL(
                h: (ha.h + dh * k + 360).truncatingRemainder(dividingBy: 360),
                s: lerp(ha.s, hb.s, k),
                l: lerp(ha.l, hb.l, k)
            )
            return ColorModel(rgb: ColorConverter.hslToRGB(hsl), alpha: alpha)
        }
    }

    private static func lerp(_ a: Double, _ b: Double, _ k: Double) -> Double {
        a + (b - a) * k
    }

    private static func shortestHueDelta(_ from: Double, _ to: Double) -> Double {
        var d = (to - from).truncatingRemainder(dividingBy: 360)
        if d > 180 { d -= 360 }
        if d < -180 { d += 360 }
        return d
    }

    /// 导出 CSS 渐变代码
    static func css(stops: [GradientStop], angle: Double, kind: GradientKind,
                    space: InterpolationSpace) -> String {
        let sorted = stops.sorted { $0.position < $1.position }
        let body = sorted
            .map { stop -> String in
                "\(stop.color.hex) \((stop.position * 100).rounded().formatted())%"
            }
            .joined(separator: ", ")

        switch kind {
        case .linear:
            return "linear-gradient(\(angle.rounded().formatted())deg\(space.cssToken), \(body))"
        case .radial:
            return "radial-gradient(circle at 50% 50%\(space.cssToken), \(body))"
        }
    }
}
