import Foundation

// MARK: - 色域定义

/// CIE 1931 xy 色度图中的 RGB 色域三角形
enum ColorSpaceGamut: String, CaseIterable, Identifiable {
    case srgb
    case displayP3
    case adobeRGB
    case rec2020

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .srgb: return "sRGB"
        case .displayP3: return "Display P3"
        case .adobeRGB: return "Adobe RGB"
        case .rec2020: return "Rec.2020"
        }
    }

    var red: xyPoint {
        switch self {
        case .srgb: return xyPoint(x: 0.6400, y: 0.3300)
        case .displayP3: return xyPoint(x: 0.6800, y: 0.3200)
        case .adobeRGB: return xyPoint(x: 0.6400, y: 0.3300)
        case .rec2020: return xyPoint(x: 0.7080, y: 0.2920)
        }
    }

    var green: xyPoint {
        switch self {
        case .srgb: return xyPoint(x: 0.3000, y: 0.6000)
        case .displayP3: return xyPoint(x: 0.2650, y: 0.6900)
        case .adobeRGB: return xyPoint(x: 0.2100, y: 0.7100)
        case .rec2020: return xyPoint(x: 0.1700, y: 0.7970)
        }
    }

    var blue: xyPoint {
        switch self {
        case .srgb: return xyPoint(x: 0.1500, y: 0.0600)
        case .displayP3: return xyPoint(x: 0.1500, y: 0.0600)
        case .adobeRGB: return xyPoint(x: 0.1500, y: 0.0600)
        case .rec2020: return xyPoint(x: 0.1310, y: 0.0460)
        }
    }

    var white: xyPoint { ColorScience.d65 }

    var triangle: [xyPoint] { [red, green, blue] }
}

// MARK: - 光谱轨迹与色度图工具

struct SpectralSample {
    let nm: Int
    let x: Double
    let y: Double
}

enum ColorScience {

    static let d65 = xyPoint(x: 0.3127, y: 0.3290)

    /// CIE 1931 2° 标准观察者，380nm - 780nm，5nm 间隔
    static let spectralLocus: [SpectralSample] = [
        SpectralSample(nm: 380, x: 0.1741, y: 0.0050),
        SpectralSample(nm: 385, x: 0.1740, y: 0.0050),
        SpectralSample(nm: 390, x: 0.1738, y: 0.0049),
        SpectralSample(nm: 395, x: 0.1736, y: 0.0049),
        SpectralSample(nm: 400, x: 0.1733, y: 0.0048),
        SpectralSample(nm: 405, x: 0.1730, y: 0.0048),
        SpectralSample(nm: 410, x: 0.1726, y: 0.0048),
        SpectralSample(nm: 415, x: 0.1721, y: 0.0048),
        SpectralSample(nm: 420, x: 0.1714, y: 0.0051),
        SpectralSample(nm: 425, x: 0.1703, y: 0.0058),
        SpectralSample(nm: 430, x: 0.1689, y: 0.0069),
        SpectralSample(nm: 435, x: 0.1669, y: 0.0086),
        SpectralSample(nm: 440, x: 0.1644, y: 0.0109),
        SpectralSample(nm: 445, x: 0.1611, y: 0.0138),
        SpectralSample(nm: 450, x: 0.1566, y: 0.0177),
        SpectralSample(nm: 455, x: 0.1510, y: 0.0227),
        SpectralSample(nm: 460, x: 0.1440, y: 0.0297),
        SpectralSample(nm: 465, x: 0.1355, y: 0.0399),
        SpectralSample(nm: 470, x: 0.1241, y: 0.0578),
        SpectralSample(nm: 475, x: 0.1096, y: 0.0868),
        SpectralSample(nm: 480, x: 0.0913, y: 0.1327),
        SpectralSample(nm: 485, x: 0.0687, y: 0.2007),
        SpectralSample(nm: 490, x: 0.0454, y: 0.2950),
        SpectralSample(nm: 495, x: 0.0235, y: 0.4127),
        SpectralSample(nm: 500, x: 0.0082, y: 0.5384),
        SpectralSample(nm: 505, x: 0.0039, y: 0.6548),
        SpectralSample(nm: 510, x: 0.0139, y: 0.7502),
        SpectralSample(nm: 515, x: 0.0389, y: 0.8120),
        SpectralSample(nm: 520, x: 0.0743, y: 0.8338),
        SpectralSample(nm: 525, x: 0.1142, y: 0.8262),
        SpectralSample(nm: 530, x: 0.1547, y: 0.8059),
        SpectralSample(nm: 535, x: 0.1929, y: 0.7816),
        SpectralSample(nm: 540, x: 0.2296, y: 0.7543),
        SpectralSample(nm: 545, x: 0.2658, y: 0.7243),
        SpectralSample(nm: 550, x: 0.3016, y: 0.6923),
        SpectralSample(nm: 555, x: 0.3373, y: 0.6589),
        SpectralSample(nm: 560, x: 0.3731, y: 0.6245),
        SpectralSample(nm: 565, x: 0.4087, y: 0.5896),
        SpectralSample(nm: 570, x: 0.4441, y: 0.5547),
        SpectralSample(nm: 575, x: 0.4788, y: 0.5202),
        SpectralSample(nm: 580, x: 0.5125, y: 0.4866),
        SpectralSample(nm: 585, x: 0.5448, y: 0.4544),
        SpectralSample(nm: 590, x: 0.5752, y: 0.4242),
        SpectralSample(nm: 595, x: 0.6029, y: 0.3965),
        SpectralSample(nm: 600, x: 0.6270, y: 0.3725),
        SpectralSample(nm: 605, x: 0.6482, y: 0.3514),
        SpectralSample(nm: 610, x: 0.6658, y: 0.3340),
        SpectralSample(nm: 615, x: 0.6801, y: 0.3197),
        SpectralSample(nm: 620, x: 0.6915, y: 0.3083),
        SpectralSample(nm: 625, x: 0.7006, y: 0.2993),
        SpectralSample(nm: 630, x: 0.7079, y: 0.2920),
        SpectralSample(nm: 635, x: 0.7140, y: 0.2859),
        SpectralSample(nm: 640, x: 0.7190, y: 0.2809),
        SpectralSample(nm: 645, x: 0.7230, y: 0.2770),
        SpectralSample(nm: 650, x: 0.7260, y: 0.2740),
        SpectralSample(nm: 655, x: 0.7283, y: 0.2717),
        SpectralSample(nm: 660, x: 0.7300, y: 0.2700),
        SpectralSample(nm: 665, x: 0.7311, y: 0.2689),
        SpectralSample(nm: 670, x: 0.7320, y: 0.2680),
        SpectralSample(nm: 675, x: 0.7327, y: 0.2673),
        SpectralSample(nm: 680, x: 0.7334, y: 0.2666),
        SpectralSample(nm: 685, x: 0.7340, y: 0.2660),
        SpectralSample(nm: 690, x: 0.7344, y: 0.2656),
        SpectralSample(nm: 695, x: 0.7346, y: 0.2654),
        SpectralSample(nm: 700, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 705, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 710, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 715, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 720, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 725, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 730, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 735, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 740, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 745, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 750, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 755, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 760, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 765, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 770, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 775, x: 0.7347, y: 0.2653),
        SpectralSample(nm: 780, x: 0.7347, y: 0.2653)
    ]

    static var locusPolygon: [xyPoint] {
        spectralLocus.map { xyPoint(x: $0.x, y: $0.y) }
    }

    /// 射线法判断点是否在多边形内（紫红线由首尾自动闭合）
    static func isInsidePolygon(_ p: xyPoint, polygon: [xyPoint]) -> Bool {
        guard polygon.count >= 3 else { return false }
        var inside = false
        var j = polygon.count - 1
        for i in 0..<polygon.count {
            let a = polygon[i]
            let b = polygon[j]
            if (a.y > p.y) != (b.y > p.y) {
                let intersectX = (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x
                if p.x < intersectX { inside.toggle() }
            }
            j = i
        }
        return inside
    }

    static func isInsideTriangle(_ p: xyPoint, triangle: [xyPoint]) -> Bool {
        isInsidePolygon(p, polygon: triangle)
    }

    /// xy -> Linear RGB（取 Y=1，负分量由调用方按需要 clamp）
    static func xyToLinearRGB(_ p: xyPoint) -> RGB {
        guard p.y > 1e-6 else { return RGB(0, 0, 0) }
        let X = p.x / p.y
        let Z = (1 - p.x - p.y) / p.y
        return RGB(
            3.2404542 * X - 1.5371385 - 0.4985314 * Z,
            -0.9692660 * X + 1.8760108 + 0.0415560 * Z,
            0.0556434 * X - 0.2040259 + 1.0572252 * Z
        )
    }

    /// xy -> 可显示的 sRGB（超色域分量截断）
    static func xyToDisplayRGB(_ p: xyPoint) -> RGB {
        let linear = xyToLinearRGB(p).clamped
        return RGB(
            ColorConverter.toSRGB(linear.r),
            ColorConverter.toSRGB(linear.g),
            ColorConverter.toSRGB(linear.b)
        ).clamped
    }
}

// MARK: - 色温 / 白点

enum ColorTemperature {

    /// Krystek 近似：相关色温 (K) -> 黑体轨迹上的 xy 坐标，适用 1000K - 15000K
    static func planckianLocus(_ kelvin: Double) -> xyPoint {
        let t = min(max(kelvin, 1000), 15000)
        let t2 = t * t
        let t3 = t2 * t

        let x: Double
        if t <= 4000 {
            x = -0.2661239e9 / t3 - 0.2343589e6 / t2 + 0.8776956e3 / t + 0.179910
        } else {
            x = -3.0258469e9 / t3 + 2.1070379e6 / t2 + 0.2226347e3 / t + 0.240390
        }

        let y: Double
        if t <= 4000 {
            y = -1.1063814 * pow(x, 3) - 1.34811020 * pow(x, 2) + 2.18555832 * x - 0.20219683
        } else if t <= 7000 {
            y = -0.9549476 * pow(x, 3) - 1.37418593 * pow(x, 2) + 2.09137015 * x - 0.16748867
        } else {
            y = 3.0817580 * pow(x, 3) - 5.87338670 * pow(x, 2) + 3.75112997 * x - 0.37001483
        }
        return xyPoint(x: x, y: y)
    }

    /// 在黑体轨迹法线方向加 Duv 偏移。正值偏绿，负值偏品红。
    /// 注：严格 Duv 定义在 CIE 1960 UCS 空间，这里为 xy 平面内的可视化近似。
    static func whitePoint(kelvin: Double, duv: Double) -> xyPoint {
        let t = min(max(kelvin, 1000), 15000)
        let base = planckianLocus(t)
        let p1 = planckianLocus(t - 1)
        let p2 = planckianLocus(t + 1)
        var tx = p2.x - p1.x
        var ty = p2.y - p1.y
        let len = hypot(tx, ty)
        guard len > 1e-9 else { return base }
        tx /= len
        ty /= len
        // 法线 (ty, -tx) 指向绿色方向
        let scale = 0.4
        return xyPoint(x: base.x + ty * duv * scale,
                       y: base.y - tx * duv * scale)
    }
}
