import Foundation
#if !COLORLAB_APPKIT
import SwiftUI
#endif
import AppKit

/// 应用内统一的颜色值：sRGB + Alpha。所有视图都以它为唯一数据源。
struct ColorModel: Equatable {
    var rgb: RGB
    var alpha: Double

    init(rgb: RGB, alpha: Double = 1.0) {
        self.rgb = rgb.clamped
        self.alpha = min(max(alpha, 0), 1)
    }

    init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.init(rgb: RGB(red, green, blue), alpha: alpha)
    }

    init?(hex: String) {
        guard let parsed = ColorConverter.parseHex(hex) else { return nil }
        self.init(rgb: parsed.rgb, alpha: parsed.alpha)
    }

    init(hsv: HSV, alpha: Double = 1.0) {
        self.init(rgb: ColorConverter.hsvToRGB(hsv), alpha: alpha)
    }

    var hex: String { ColorConverter.hexString(rgb, alpha: alpha) }
    var hexRGB: String { ColorConverter.hexString(rgb) }

    var r255: Int { Int((rgb.r * 255).rounded()) }
    var g255: Int { Int((rgb.g * 255).rounded()) }
    var b255: Int { Int((rgb.b * 255).rounded()) }

    var hsv: HSV { ColorConverter.rgbToHSV(rgb) }
    var hsl: HSL { ColorConverter.rgbToHSL(rgb) }
    var lab: LabValue { ColorConverter.rgbToLab(rgb) }
    var oklch: OKLCHValue { ColorConverter.rgbToOKLCH(rgb) }
    var chromaticity: xyPoint { ColorConverter.xy(from: ColorConverter.rgbToXYZ(rgb)) }

    var nsColor: NSColor {
        NSColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: alpha)
    }

    #if !COLORLAB_APPKIT
    var swiftColor: Color { Color(nsColor: nsColor) }

    /// 用于文字/描边的对比色
    var contrastingColor: Color {
        ColorConverter.relativeLuminance(rgb) > 0.35 ? .black : .white
    }
    #endif

    /// AppKit 版描边对比色
    var contrastNSColor: NSColor {
        ColorConverter.relativeLuminance(rgb) > 0.35 ? .black : .white
    }

    var rgbText: String { "\(r255), \(g255), \(b255)" }

    var hsbText: String {
        String(format: "%.0f° / %.0f%% / %.0f%%", hsv.h, hsv.s * 100, hsv.v * 100)
    }

    var labText: String {
        String(format: "L%.1f  a%.1f  b%.1f", lab.L, lab.a, lab.b)
    }

    var oklchText: String {
        String(format: "L%.3f  C%.3f  H%.0f°", oklch.L, oklch.c, oklch.h)
    }

    var xyText: String {
        String(format: "x %.4f  y %.4f", chromaticity.x, chromaticity.y)
    }

    func withAlpha(_ alpha: Double) -> ColorModel {
        ColorModel(rgb: rgb, alpha: alpha)
    }
}

extension ColorModel {
    /// 常用预设色板（第一格为当前色时由视图层注入）
    static let presets: [ColorModel] = [
        ColorModel(hex: "#156082")!,
        ColorModel(hex: "#1D3557")!,
        ColorModel(hex: "#2A9D8F")!,
        ColorModel(hex: "#E9C46A")!,
        ColorModel(hex: "#F4A261")!,
        ColorModel(hex: "#E76F51")!,
        ColorModel(hex: "#606C38")!,
        ColorModel(hex: "#8E7DBE")!,
        ColorModel(hex: "#D81159")!,
        ColorModel(hex: "#08D9D6")!,
        ColorModel(hex: "#252A34")!,
        ColorModel(hex: "#FF2E63")!,
        ColorModel(hex: "#8338EC")!,
        ColorModel(hex: "#3A86FF")!,
        ColorModel(hex: "#06D6A0")!,
        ColorModel(hex: "#FFD166")!,
        ColorModel(hex: "#EF476F")!,
        ColorModel(hex: "#118AB2")!,
        ColorModel(hex: "#073B4C")!,
        ColorModel(hex: "#FFFFFF")!,
        ColorModel(hex: "#BFBFBF")!,
        ColorModel(hex: "#808080")!,
        ColorModel(hex: "#404040")!,
        ColorModel(hex: "#000000")!
    ]

    // MARK: - 收藏持久化（UserDefaults，跨启动保留）

    static let favoritesKey = "ColorLab.favorites.v1"

    /// 读取收藏；首次运行用预设色板初始化，之后用用户保存的列表。数量不设上限。
    static func loadFavorites() -> [ColorModel] {
        let defaults = UserDefaults.standard
        guard let hexes = defaults.array(forKey: favoritesKey) as? [String] else {
            return presets
        }
        let list = hexes.compactMap { ColorModel(hex: $0) }
        return list.isEmpty ? presets : list
    }

    static func saveFavorites(_ list: [ColorModel]) {
        UserDefaults.standard.set(list.map { $0.hex }, forKey: favoritesKey)
    }

    // MARK: - 自由配色持久化（UserDefaults，跨启动保留）

    static let customHarmonyKey = "ColorLab.CustomHarmony.v1"

    /// 读取自由配色；首次运行为空，之后用用户保存的列表
    static func loadCustomHarmony() -> [ColorModel] {
        let defaults = UserDefaults.standard
        guard let hexes = defaults.array(forKey: customHarmonyKey) as? [String] else { return [] }
        return hexes.compactMap { ColorModel(hex: $0) }
    }

    static func saveCustomHarmony(_ list: [ColorModel]) {
        UserDefaults.standard.set(list.map { $0.hex }, forKey: customHarmonyKey)
    }
}
