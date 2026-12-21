import Foundation

/// 配色方案（色环上的和谐色关系）
enum HarmonyScheme: String, CaseIterable, Identifiable {
    case complementary      // 互补：基准 + 对侧 180°
    case splitComplementary // 分裂互补：对侧 ±30°
    case analogous          // 类似：基准 ±30°
    case triadic            // 三分色：基准 ±120°
    case tetradic           // 四分矩形：基准 + 60° + 180° + 240°
    case square             // 正方形：基准每 90°
    case monochromatic      // 单色：同色相，不同饱和度/明度
    case custom             // 自由配色：用户自己挑选的颜色，不按公式

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .complementary: return "互补色"
        case .splitComplementary: return "分裂互补"
        case .analogous: return "类似色"
        case .triadic: return "三分色"
        case .tetradic: return "四分色"
        case .square: return "正方形"
        case .monochromatic: return "单色系"
        case .custom: return "自由配色"
        }
    }

    var note: String {
        switch self {
        case .complementary: return "色环对侧 180°，对比最强"
        case .splitComplementary: return "对侧 ±30°，对比柔和"
        case .analogous: return "相邻 ±30°，和谐统一"
        case .triadic: return "三等分 120°，均衡鲜明"
        case .tetradic: return "矩形两组互补，层次丰富"
        case .square: return "四等分 90°，对称平衡"
        case .monochromatic: return "同色相，靠明度/饱和度区分"
        case .custom: return "自选颜色自由组合，添加后拖动节点可改色"
        }
    }

    /// 相对于基准色相的角度偏移（度）；单色系单列处理
    var hueOffsets: [Double] {
        switch self {
        case .complementary: return [0, 180]
        case .splitComplementary: return [0, 150, 210]
        case .analogous: return [-30, 0, 30]
        case .triadic: return [0, 120, 240]
        case .tetradic: return [0, 60, 180, 240]
        case .square: return [0, 90, 180, 270]
        case .monochromatic: return [0, 0, 0, 0]
        case .custom: return []
        }
    }
}

/// 基于基准色计算和谐配色
enum ColorHarmony {
    /// 第一项永远是基准色本身，其余按色环顺序返回
    static func colors(for base: ColorModel, scheme: HarmonyScheme) -> [ColorModel] {
        let hsv = base.hsv
        if scheme == .monochromatic {
            // 同色相：基准 + 三种明度/饱和度变体
            let variants: [(Double, Double)] = [
                (min(1, hsv.v * 0.55 + 0.12), hsv.s),                       // 更深
                (hsv.v, max(0, hsv.s * 0.45)),                               // 更灰
                (min(1, hsv.v * 0.55 + 0.42), max(0, hsv.s * 0.75))          // 更浅柔和
            ]
            return [base] + variants.map {
                ColorModel(hsv: HSV(h: hsv.h, s: $0.1, v: $0.0), alpha: base.alpha)
            }
        }
        return scheme.hueOffsets.map { off in
            let h = (hsv.h + off).truncatingRemainder(dividingBy: 360)
            let hue = h < 0 ? h + 360 : h
            return ColorModel(hsv: HSV(h: hue, s: hsv.s, v: hsv.v), alpha: base.alpha)
        }
    }

    /// 每个配色相对基准的色相角（供色环绘制；单色系全为基准角，用饱和度/明度区分）
    static func hueAngles(for base: ColorModel, scheme: HarmonyScheme) -> [Double] {
        let h = base.hsv.h
        return scheme.hueOffsets.map { off in
            let a = (h + off).truncatingRemainder(dividingBy: 360)
            return a < 0 ? a + 360 : a
        }
    }
}
