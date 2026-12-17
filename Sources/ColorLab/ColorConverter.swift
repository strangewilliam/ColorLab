import Foundation

// MARK: - 基础颜色结构

/// 线性数值范围内的 sRGB 分量（0...1），未做 gamma 编码
struct RGB: Equatable {
    var r: Double
    var g: Double
    var b: Double

    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    var clamped: RGB {
        RGB(min(max(r, 0), 1), min(max(g, 0), 1), min(max(b, 0), 1))
    }
}

struct HSV: Equatable {
    var h: Double   // 0...360
    var s: Double   // 0...1
    var v: Double   // 0...1
}

struct HSL: Equatable {
    var h: Double
    var s: Double
    var l: Double
}

struct XYZ: Equatable {
    var x: Double
    var y: Double
    var z: Double
}

/// CIE 1931 色度坐标
struct xyPoint: Equatable {
    var x: Double
    var y: Double
}

struct LabValue: Equatable {
    var L: Double
    var a: Double
    var b: Double
}

struct OKLabValue: Equatable {
    var L: Double
    var a: Double
    var b: Double
}

struct OKLCHValue: Equatable {
    var L: Double
    var c: Double
    var h: Double   // 0...360
}

// MARK: - 色彩转换工具

enum ColorConverter {

    /// sRGB D65 参考白（2° 观察者）
    static let d65 = XYZ(x: 0.95047, y: 1.0, z: 1.08883)

    // MARK: Gamma

    /// sRGB -> Linear RGB（去 gamma）
    static func toLinear(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    /// Linear RGB -> sRGB（加 gamma）
    static func toSRGB(_ c: Double) -> Double {
        c <= 0.0031308 ? c * 12.92 : 1.055 * pow(max(c, 0), 1.0 / 2.4) - 0.055
    }

    // MARK: Hex

    /// 支持 3 / 4 / 6 / 8 位，可带 #，非法输入返回 nil
    static func parseHex(_ input: String) -> (rgb: RGB, alpha: Double)? {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard [3, 4, 6, 8].contains(s.count),
              s.allSatisfy(\.isHexDigit) else { return nil }

        let full: String
        if s.count <= 4 {
            full = s.map { String(repeating: $0, count: 2) }.joined()
        } else {
            full = s
        }

        let rgb = RGB(byte(full, 0), byte(full, 2), byte(full, 4))
        let alpha = full.count == 8 ? byte(full, 6) : 1.0
        return (rgb, alpha)
    }

    private static func byte(_ s: String, _ at: Int) -> Double {
        let sub = String(s.dropFirst(at).prefix(2))
        return Double(Int(sub, radix: 16) ?? 0) / 255.0
    }

    static func hexString(_ rgb: RGB, alpha: Double = 1.0) -> String {
        let c = rgb.clamped
        let r = Int((c.r * 255).rounded())
        let g = Int((c.g * 255).rounded())
        let b = Int((c.b * 255).rounded())
        if alpha >= 0.999 {
            return String(format: "#%02X%02X%02X", r, g, b)
        }
        let a = Int((min(max(alpha, 0), 1) * 255).rounded())
        return String(format: "#%02X%02X%02X%02X", r, g, b, a)
    }

    // MARK: RGB <-> HSV / HSL

    static func rgbToHSV(_ rgb: RGB) -> HSV {
        let c = rgb.clamped
        let maxV = Swift.max(c.r, c.g, c.b)
        let minV = Swift.min(c.r, c.g, c.b)
        let d = maxV - minV

        var h = 0.0
        if d > 0 {
            if maxV == c.r {
                h = 60 * (((c.g - c.b) / d).truncatingRemainder(dividingBy: 6))
            } else if maxV == c.g {
                h = 60 * ((c.b - c.r) / d + 2)
            } else {
                h = 60 * ((c.r - c.g) / d + 4)
            }
            if h < 0 { h += 360 }
        }
        let s = maxV <= 0 ? 0 : d / maxV
        return HSV(h: h, s: s, v: maxV)
    }

    static func hsvToRGB(_ hsv: HSV) -> RGB {
        let h = ((hsv.h.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        let s = min(max(hsv.s, 0), 1)
        let v = min(max(hsv.v, 0), 1)
        let c = v * s
        let x = c * (1 - abs((h / 60).truncatingRemainder(dividingBy: 2) - 1))
        let m = v - c

        switch h {
        case 0..<60:   return RGB(c + m, x + m, m)
        case 60..<120:  return RGB(x + m, c + m, m)
        case 120..<180: return RGB(m, c + m, x + m)
        case 180..<240: return RGB(m, x + m, c + m)
        case 240..<300: return RGB(x + m, m, c + m)
        default:        return RGB(c + m, m, x + m)
        }
    }

    static func rgbToHSL(_ rgb: RGB) -> HSL {
        let hsv = rgbToHSV(rgb)
        let l = hsv.v * (1 - hsv.s / 2)
        var s = 0.0
        if l > 0 && l < 1 { s = (hsv.v - l) / min(l, 1 - l) }
        return HSL(h: hsv.h, s: s, l: l)
    }

    static func hslToRGB(_ hsl: HSL) -> RGB {
        let s = min(max(hsl.s, 0), 1)
        let l = min(max(hsl.l, 0), 1)
        if s == 0 { return RGB(l, l, l) }
        let v = l + s * min(l, 1 - l)
        guard v > 0 else { return RGB(0, 0, 0) }
        let s2 = 2 * (1 - l / v)
        return hsvToRGB(HSV(h: hsl.h, s: s2, v: v))
    }

    // MARK: RGB <-> XYZ

    /// 关键公式 1：sRGB -> Linear -> XYZ（D65 矩阵）
    static func rgbToXYZ(_ rgb: RGB) -> XYZ {
        let c = rgb.clamped
        let r = toLinear(c.r), g = toLinear(c.g), b = toLinear(c.b)
        return XYZ(
            x: 0.4124564 * r + 0.3575761 * g + 0.1804375 * b,
            y: 0.2126729 * r + 0.7151522 * g + 0.0721750 * b,
            z: 0.0193339 * r + 0.1191920 * g + 0.9503041 * b
        )
    }

    static func xyzToRGB(_ xyz: XYZ) -> RGB {
        let r =  3.2404542 * xyz.x - 1.5371385 * xyz.y - 0.4985314 * xyz.z
        let g = -0.9692660 * xyz.x + 1.8760108 * xyz.y + 0.0415560 * xyz.z
        let b =  0.0556434 * xyz.x - 0.2040259 * xyz.y + 1.0572252 * xyz.z
        return RGB(toSRGB(r), toSRGB(g), toSRGB(b)).clamped
    }

    /// 关键公式 2：XYZ -> CIE 1931 xy 色度坐标
    static func xy(from xyz: XYZ) -> xyPoint {
        let sum = xyz.x + xyz.y + xyz.z
        guard sum > 1e-9 else { return xyPoint(x: 0.3127, y: 0.3290) }
        return xyPoint(x: xyz.x / sum, y: xyz.y / sum)
    }

    // MARK: CIE Lab (D65)

    static let labEpsilon = 216.0 / 24389.0
    static let labKappa = 24389.0 / 27.0

    private static func labF(_ t: Double) -> Double {
        t > labEpsilon ? pow(t, 1.0 / 3.0) : (labKappa * t + 16.0) / 116.0
    }

    static func rgbToLab(_ rgb: RGB) -> LabValue {
        let xyz = rgbToXYZ(rgb)
        let fx = labF(xyz.x / d65.x)
        let fy = labF(xyz.y / d65.y)
        let fz = labF(xyz.z / d65.z)
        return LabValue(L: 116 * fy - 16, a: 500 * (fx - fy), b: 200 * (fy - fz))
    }

    // MARK: OKLab / OKLCH

    /// 关键公式 3：Linear sRGB -> LMS -> OKLab（Björn Ottosson）
    static func rgbToOKLab(_ rgb: RGB) -> OKLabValue {
        let c = rgb.clamped
        let r = toLinear(c.r), g = toLinear(c.g), b = toLinear(c.b)
        let l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
        let m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
        let s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
        let l_ = cbrt(l), m_ = cbrt(m), s_ = cbrt(s)
        return OKLabValue(
            L: 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
            a: 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
            b: 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
        )
    }

    static func okLabToRGB(_ lab: OKLabValue) -> RGB {
        let l_ = lab.L + 0.3963377774 * lab.a + 0.2158037573 * lab.b
        let m_ = lab.L - 0.1055613458 * lab.a - 0.0638541728 * lab.b
        let s_ = lab.L - 0.0894841775 * lab.a - 1.2914855480 * lab.b
        let l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_
        let r =  4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
        let g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
        let b = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        return RGB(toSRGB(r), toSRGB(g), toSRGB(b)).clamped
    }

    static func rgbToOKLCH(_ rgb: RGB) -> OKLCHValue {
        let lab = rgbToOKLab(rgb)
        let c = hypot(lab.a, lab.b)
        var h = atan2(lab.b, lab.a) * 180 / Double.pi
        if h < 0 { h += 360 }
        return OKLCHValue(L: lab.L, c: c, h: h)
    }

    static func okLCHToRGB(_ lch: OKLCHValue) -> RGB {
        let rad = lch.h * Double.pi / 180
        return okLabToRGB(OKLabValue(L: lch.L, a: lch.c * cos(rad), b: lch.c * sin(rad)))
    }

    /// 相对亮度（WCAG）
    static func relativeLuminance(_ rgb: RGB) -> Double {
        let xyz = rgbToXYZ(rgb)
        return xyz.y
    }
}
