import Foundation
import AppKit
import CoreGraphics

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow!

    // 显式启动：不依赖 nib / Info.plist 的 NSMainNibFile，确保 delegate 挂到运行循环
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let size = NSSize(width: 600, height: 920)
        let root = RootView(frame: NSRect(origin: .zero, size: size))
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "ColorLab"
        window.contentView = root
        // 用 CGMainDisplayID 明确锁定主屏：NSScreen.main 在双屏机器上可能返回副屏，
        // 导致窗口开到用户看不到的屏幕上。主屏的 CG frame 与 AppKit frame 数值一致。
        let display = CGDisplayBounds(CGMainDisplayID())
        let frame = window.frame
        let x = display.origin.x + (display.width - frame.width) / 2
        let y = display.origin.y + (display.height - frame.height) / 2
        window.setFrame(NSRect(x: x, y: y, width: frame.width, height: frame.height), display: true)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

// MARK: - 主视图

final class RootView: NSView, NSTextFieldDelegate {
    private var current: ColorModel = ColorModel(hex: "#156082")!
    private var stops: [GradientStop] = [
        GradientStop(position: 0, color: ColorModel(hex: "#156082")!),
        GradientStop(position: 0.55, color: ColorModel(hex: "#2A9D8F")!),
        GradientStop(position: 1, color: ColorModel(hex: "#F4A261")!)
    ]
    private var favorites: [ColorModel] = ColorModel.loadFavorites()
    private var mode = 0

    private let initialColor = ColorModel(hex: "#156082")!

    private let modeSegment = NSSegmentedControl(
        labels: ["色轮", "滑块", "色度图"], trackingMode: .selectOne, target: nil, action: nil)
    private let expandButton = NSButton(title: "放大", target: nil, action: nil)
    private let eyedropperButton = NSButton(title: "吸管", target: nil, action: nil)
    private let hexLabel = NSTextField(labelWithString: "十六进制")
    private let hexField = NSTextField()
    private let hexNote = NSTextField(labelWithString: "")

    private let wheel: WheelNSView
    private let gamut: GamutNSView
    private let channelSliders: [ValueSliderNSView]
    private let channelFields: [NSTextField]
    private let channelLabels: [NSTextField]
    private let brightnessSlider: ValueSliderNSView
    private let brightnessLabel = NSTextField(labelWithString: "明度")

    private let gamutSegment: NSSegmentedControl = {
        let seg = NSSegmentedControl(labels: ["sRGB", "P3", "Adobe", "2020"],
                                     trackingMode: .selectOne, target: nil, action: nil)
        for (i, space) in ColorSpaceGamut.allCases.enumerated() {
            seg.setToolTip(space.displayName, forSegment: i)
        }
        return seg
    }()
    private let gamutSectionLabel = NSTextField(labelWithString: "目标色域")
    private let kelvinTitle = NSTextField(labelWithString: "色温 (K)")
    private let kelvinSlider = NSSlider(value: 6500, minValue: 2000, maxValue: 10000, target: nil, action: nil)
    private let kelvinLabel = NSTextField(labelWithString: "6500K")
    private let kelvinWarm = NSTextField(labelWithString: "2000 暖")
    private let kelvinCool = NSTextField(labelWithString: "冷 10000")
    private let duvTitle = NSTextField(labelWithString: "色调 (Duv)")
    private let duvSlider = NSSlider(value: 0, minValue: -0.08, maxValue: 0.08, target: nil, action: nil)
    private let duvLabel = NSTextField(labelWithString: "+0.000")
    private let duvGreen = NSTextField(labelWithString: "偏绿 −")
    private let duvMagenta = NSTextField(labelWithString: "+ 品红")
    private let gamutStatus = NSTextField(labelWithString: "")
    private let xyLabel = NSTextField(labelWithString: "")
    private let gamutHint = NSTextField(labelWithString: "滚轮缩放 · ⌥拖拽平移 · 点击取色")

    private let opacityLabel = NSTextField(labelWithString: "不透明度")
    private let opacityValue = NSTextField(labelWithString: "100%")
    private let opacitySlider: ValueSliderNSView

    private let gradientView: GradientNSView

    private let swatchTitle = NSTextField(labelWithString: "色板")
    private let swatchAdd = NSButton(title: "+ 收藏当前色", target: nil, action: nil)
    private let swatches: SwatchNSView

    private let metricLabels: [NSTextField]
    private let cancelButton = NSButton(title: "取消", target: nil, action: nil)
    private let okButton = NSButton(title: "好", target: nil, action: nil)
    private let sampler = AppKitScreenSampler()

    override init(frame frameRect: NSRect) {
        wheel = WheelNSView(color: current)
        gamut = GamutNSView(color: current)
        channelSliders = (0..<3).map { _ in
            ValueSliderNSView(value: 0.5, from: .black, to: .white)
        }
        channelFields = (0..<3).map { _ in NSTextField() }
        channelLabels = ["红色", "绿色", "蓝色"].map { NSTextField(labelWithString: $0) }
        brightnessSlider = ValueSliderNSView(value: 1, from: .black, to: .white)
        opacitySlider = ValueSliderNSView(value: 1, from: .clear, to: .black, checkerboard: true)
        gradientView = GradientNSView(stops: stops, current: current)
        swatches = SwatchNSView(current: current, favorites: favorites)
        metricLabels = (0..<8).map { _ in NSTextField(labelWithString: "") }
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) unavailable") }

    private func setup() {
        modeSegment.selectedSegment = 0
        modeSegment.target = self
        modeSegment.action = #selector(modeChanged)
        addSubview(modeSegment)

        expandButton.bezelStyle = .rounded
        expandButton.target = self
        expandButton.action = #selector(expandGamut)
        addSubview(expandButton)

        eyedropperButton.bezelStyle = .rounded
        eyedropperButton.target = self
        eyedropperButton.action = #selector(pickScreen)
        eyedropperButton.toolTip = "从屏幕吸取颜色"
        addSubview(eyedropperButton)

        hexLabel.font = .systemFont(ofSize: 11)
        hexLabel.textColor = .secondaryLabelColor
        addSubview(hexLabel)

        hexField.font = .systemFont(ofSize: 12)
        hexField.delegate = self
        hexField.target = self
        hexField.action = #selector(hexChanged)
        addSubview(hexField)

        hexNote.font = .systemFont(ofSize: 11)
        hexNote.textColor = .secondaryLabelColor
        hexNote.alignment = .right
        addSubview(hexNote)

        wheel.onColor = { [weak self] color in self?.apply(color) }
        addSubview(wheel)

        gamut.onColor = { [weak self] color, xy in self?.apply(color, markerXY: xy) }
        addSubview(gamut)

        for (i, label) in channelLabels.enumerated() {
            label.font = .systemFont(ofSize: 11)
            addSubview(label)
            channelSliders[i].onChange = { [weak self] value in self?.setChannel(i, value) }
            addSubview(channelSliders[i])
            channelFields[i].font = .systemFont(ofSize: 11)
            channelFields[i].alignment = .center
            channelFields[i].target = self
            channelFields[i].action = #selector(channelFieldChanged)
            addSubview(channelFields[i])
        }

        brightnessLabel.font = .systemFont(ofSize: 11)
        brightnessLabel.textColor = .secondaryLabelColor
        addSubview(brightnessLabel)
        brightnessSlider.onChange = { [weak self] value in self?.setBrightness(value) }
        addSubview(brightnessSlider)

        gamutSegment.target = self
        gamutSegment.action = #selector(gamutChanged)
        gamutSegment.font = .systemFont(ofSize: 10)
        addSubview(gamutSegment)

        func caption(_ f: NSTextField, size: CGFloat = 11, secondary: Bool = true) {
            f.font = .systemFont(ofSize: size)
            f.textColor = secondary ? .secondaryLabelColor : .labelColor
            addSubview(f)
        }
        caption(gamutSectionLabel, size: 11, secondary: false)
        caption(kelvinTitle, size: 11, secondary: false)
        caption(kelvinWarm)
        caption(kelvinCool)
        caption(duvTitle, size: 11, secondary: false)
        caption(duvGreen)
        caption(duvMagenta)

        kelvinSlider.target = self
        kelvinSlider.action = #selector(kelvinChanged)
        addSubview(kelvinSlider)
        kelvinLabel.font = .boldSystemFont(ofSize: 11)
        kelvinLabel.alignment = .right
        addSubview(kelvinLabel)

        duvSlider.target = self
        duvSlider.action = #selector(duvChanged)
        addSubview(duvSlider)
        duvLabel.font = .boldSystemFont(ofSize: 11)
        duvLabel.alignment = .right
        addSubview(duvLabel)

        gamutStatus.font = .systemFont(ofSize: 11)
        addSubview(gamutStatus)
        xyLabel.font = .systemFont(ofSize: 11)
        xyLabel.textColor = .secondaryLabelColor
        addSubview(xyLabel)
        gamutHint.font = .systemFont(ofSize: 11)
        gamutHint.textColor = .tertiaryLabelColor
        addSubview(gamutHint)

        opacityLabel.font = .systemFont(ofSize: 11)
        opacityLabel.textColor = .secondaryLabelColor
        addSubview(opacityLabel)
        opacityValue.font = .systemFont(ofSize: 11)
        opacityValue.alignment = .right
        addSubview(opacityValue)
        opacitySlider.onChange = { [weak self] value in
            guard let self = self else { return }
            self.apply(self.current.withAlpha(value))
        }
        addSubview(opacitySlider)

        gradientView.onCurrent = { [weak self] color in self?.apply(color) }
        gradientView.onStopsChanged = { [weak self] in self?.stops = self!.gradientView.stops }
        addSubview(gradientView)

        swatchTitle.font = .boldSystemFont(ofSize: 13)
        addSubview(swatchTitle)
        swatchAdd.bezelStyle = .rounded
        swatchAdd.target = self
        swatchAdd.action = #selector(addFavorite)
        addSubview(swatchAdd)
        swatches.onPick = { [weak self] color in self?.apply(color) }
        swatches.onRemove = { [weak self] index in self?.removeFavorite(at: index) }
        addSubview(swatches)

        for label in metricLabels {
            label.font = .systemFont(ofSize: 11)
            label.textColor = .secondaryLabelColor
            addSubview(label)
        }

        cancelButton.bezelStyle = .rounded
        cancelButton.target = self
        cancelButton.action = #selector(cancel)
        addSubview(cancelButton)
        okButton.bezelStyle = .rounded
        okButton.target = self
        okButton.action = #selector(ok)
        okButton.keyEquivalent = "\r"
        addSubview(okButton)

        sampler.onSample = { [weak self] nsColor in
            guard let srgb = nsColor.usingColorSpace(.sRGB) else { return }
            self?.apply(ColorModel(
                red: Double(srgb.redComponent),
                green: Double(srgb.greenComponent),
                blue: Double(srgb.blueComponent),
                alpha: Double(srgb.alphaComponent)
            ))
        }

        syncUI()
        updateMode()
    }

    override func layout() {
        super.layout()
        let h = bounds.height
        let w = bounds.width

        // 顶部工具栏
        place(modeSegment, x: 0, top: 8, width: 190, height: 22, parentHeight: h)
        place(expandButton, x: 196, top: 8, width: 52, height: 22, parentHeight: h)
        place(eyedropperButton, x: w - 56, top: 8, width: 56, height: 22, parentHeight: h)

        // Hex 输入
        place(hexLabel, x: 0, top: 42, width: 58, height: 20, parentHeight: h)
        place(hexField, x: 62, top: 40, width: 100, height: 22, parentHeight: h)
        place(hexNote, x: 168, top: 42, width: w - 168, height: 20, parentHeight: h)

        // 主视觉区：色轮模式留空间给明度条，色度图模式用完整 320
        let visualTop: CGFloat = 74
        let wheelSide: CGFloat = (mode == 0) ? 280 : 320
        wheel.frame = NSRect(x: 0, y: h - visualTop - wheelSide, width: w, height: wheelSide)
        gamut.frame = NSRect(x: 0, y: h - visualTop - 320, width: 320, height: 320)

        // 滑块模式：RGB 三通道 + 明度（放在主视觉区内）
        for i in 0..<3 {
            let top: CGFloat = 92 + CGFloat(i) * 54
            place(channelLabels[i], x: 0, top: top, width: 40, height: 22, parentHeight: h)
            place(channelSliders[i], x: 44, top: top, width: w - 118, height: 22, parentHeight: h)
            place(channelFields[i], x: w - 66, top: top, width: 58, height: 22, parentHeight: h)
        }
        // 明度条：色轮模式放色轮下方整条，滑块模式放 RGB 下方
        if mode == 0 {
            place(brightnessLabel, x: 0, top: 360, width: 70, height: 20, parentHeight: h)
            place(brightnessSlider, x: 0, top: 380, width: w, height: 22, parentHeight: h)
        } else {
            place(brightnessLabel, x: 0, top: 254, width: 40, height: 22, parentHeight: h)
            place(brightnessSlider, x: 44, top: 254, width: w - 118, height: 22, parentHeight: h)
        }

        // 色度图模式：正方形图占左侧 320，右侧放控制与标识
        let cx: CGFloat = 320 + 10
        let cw: CGFloat = w - cx
        place(gamutSectionLabel, x: cx, top: 76, width: cw, height: 16, parentHeight: h)
        place(gamutSegment, x: cx, top: 94, width: cw, height: 22, parentHeight: h)

        place(kelvinTitle, x: cx, top: 132, width: 80, height: 16, parentHeight: h)
        place(kelvinLabel, x: cx + 80, top: 132, width: cw - 80, height: 16, parentHeight: h)
        place(kelvinSlider, x: cx, top: 152, width: cw, height: 18, parentHeight: h)
        place(kelvinWarm, x: cx, top: 170, width: cw / 2, height: 14, parentHeight: h)
        place(kelvinCool, x: cx + cw / 2, top: 170, width: cw / 2, height: 14, parentHeight: h)

        place(duvTitle, x: cx, top: 198, width: 80, height: 16, parentHeight: h)
        place(duvLabel, x: cx + 80, top: 198, width: cw - 80, height: 16, parentHeight: h)
        place(duvSlider, x: cx, top: 218, width: cw, height: 18, parentHeight: h)
        place(duvGreen, x: cx, top: 236, width: cw / 2, height: 14, parentHeight: h)
        place(duvMagenta, x: cx + cw / 2, top: 236, width: cw / 2, height: 14, parentHeight: h)

        place(gamutStatus, x: cx, top: 266, width: cw, height: 18, parentHeight: h)
        place(xyLabel, x: cx, top: 288, width: cw, height: 16, parentHeight: h)
        place(gamutHint, x: cx, top: 310, width: cw, height: 32, parentHeight: h)

        // 不透明度
        let opacityTop: CGFloat = 404
        place(opacityLabel, x: 0, top: opacityTop, width: 70, height: 18, parentHeight: h)
        place(opacityValue, x: w - 50, top: opacityTop, width: 50, height: 18, parentHeight: h)
        place(opacitySlider, x: 0, top: opacityTop + 22, width: w, height: 22, parentHeight: h)

        // 渐变编辑器
        gradientView.frame = NSRect(x: 0, y: h - 456 - 196, width: w, height: 196)

        // 色板（高度 100，可容纳当前色 + 36 收藏 = 37 格，4 行 × 12 列）
        place(swatchTitle, x: 0, top: 662, width: 200, height: 18, parentHeight: h)
        place(swatchAdd, x: w - 120, top: 660, width: 120, height: 20, parentHeight: h)
        swatches.frame = NSRect(x: 0, y: h - 686 - 100, width: w, height: 100)

        // 数值面板：两行 × 4 项（标签 + 值成对），idx 最大 7 不越界
        let metricTop: CGFloat = 798
        for row in 0..<2 {
            for col in 0..<2 {
                let idx = row * 4 + col * 2
                let x: CGFloat = col == 0 ? 0 : w / 2
                let y = metricTop + CGFloat(row) * 20
                place(metricLabels[idx], x: x, top: y, width: 42, height: 16, parentHeight: h)
                place(metricLabels[idx + 1], x: x + 46, top: y, width: w / 2 - 46, height: 16, parentHeight: h)
            }
        }

        place(cancelButton, x: w - 156, top: 872, width: 68, height: 24, parentHeight: h)
        place(okButton, x: w - 80, top: 872, width: 80, height: 24, parentHeight: h)
    }

    // MARK: - 状态同步

    private func apply(_ model: ColorModel, syncHex: Bool = true, markerXY: xyPoint? = nil) {
        current = model
        wheel.color = model
        gamut.color = model
        // 色度图取色传入精确 xy（圆圈紧贴光标）；其它入口改色传 nil（回退到颜色反算的色度坐标）
        gamut.markerXY = markerXY
        bigGamut?.color = model
        bigGamut?.markerXY = markerXY
        gradientView.current = model
        swatches.current = model
        updateChannelSliders()
        updateBrightnessSlider()
        opacitySlider.value = model.alpha
        opacityValue.stringValue = "\(Int((model.alpha * 100).rounded()))%"
        // 只有当 Hex 框没有键盘焦点时才回写，避免打断用户输入；其它控件改色时实时同步显示
        if syncHex && window?.firstResponder !== hexField { hexField.stringValue = model.hex }
        syncGamutStatus()
        updateMetrics()
    }

    private func syncUI() {
        hexField.stringValue = current.hex
        hexNote.stringValue = "RGBA / HEX"
        gamutSegment.selectedSegment = gamut.gamut.rawIndex
        kelvinSlider.doubleValue = gamut.kelvin
        kelvinLabel.stringValue = "\(Int(gamut.kelvin))K"
        duvSlider.doubleValue = gamut.duv
        duvLabel.stringValue = String(format: "%+.3f", gamut.duv)
        updateChannelSliders()
        updateBrightnessSlider()
        opacitySlider.value = current.alpha
        opacityValue.stringValue = "\(Int((current.alpha * 100).rounded()))%"
        syncGamutStatus()
        updateMetrics()
    }

    private func updateChannelSliders() {
        let c = current
        let lows = [
            ColorModel(red: 0, green: c.rgb.g, blue: c.rgb.b).nsColor,
            ColorModel(red: c.rgb.r, green: 0, blue: c.rgb.b).nsColor,
            ColorModel(red: c.rgb.r, green: c.rgb.g, blue: 0).nsColor
        ]
        let highs = [
            ColorModel(red: 1, green: c.rgb.g, blue: c.rgb.b).nsColor,
            ColorModel(red: c.rgb.r, green: 1, blue: c.rgb.b).nsColor,
            ColorModel(red: c.rgb.r, green: c.rgb.g, blue: 1).nsColor
        ]
        let values = [c.rgb.r, c.rgb.g, c.rgb.b]
        let texts = ["\(c.r255)", "\(c.g255)", "\(c.b255)"]
        for i in 0..<3 {
            channelSliders[i].fromColor = lows[i]
            channelSliders[i].toColor = highs[i]
            channelSliders[i].value = values[i]
            channelFields[i].stringValue = texts[i]
        }
    }

    private func updateBrightnessSlider() {
        let hsv = current.hsv
        let pure = ColorModel(hsv: HSV(h: hsv.h, s: hsv.s, v: 1)).nsColor
        brightnessSlider.fromColor = .black
        brightnessSlider.toColor = pure
        brightnessSlider.value = hsv.v
    }

    private func syncGamutStatus() {
        let inside = ColorScience.isInsideTriangle(
            current.chromaticity, triangle: gamut.gamut.triangle)
        gamutStatus.stringValue = inside ? "● 色域内" : "⚠ 超出色域"
        gamutStatus.textColor = inside ? .systemGreen : .systemOrange
        xyLabel.stringValue = current.xyText
    }

    private func updateMetrics() {
        let texts = [
            "RGB", current.rgbText, "HSB", current.hsbText,
            "Lab", current.labText, "OKLCH", current.oklchText,
            "xy", current.xyText, "Hex", current.hex
        ]
        for i in 0..<8 { metricLabels[i].stringValue = texts[i] }
    }

    private func updateMode() {
        // 色轮模式：显示色轮 + 明度；滑块模式：RGB + 明度；色度图模式：色度图 + 控制
        wheel.isHidden = mode != 0
        for i in 0..<3 {
            channelLabels[i].isHidden = mode != 1
            channelSliders[i].isHidden = mode != 1
            channelFields[i].isHidden = mode != 1
        }
        let showBrightness = mode == 0 || mode == 1
        brightnessLabel.isHidden = !showBrightness
        brightnessSlider.isHidden = !showBrightness

        let isGamut = mode == 2
        gamut.isHidden = !isGamut
        gamutSectionLabel.isHidden = !isGamut
        gamutSegment.isHidden = !isGamut
        kelvinTitle.isHidden = !isGamut
        kelvinSlider.isHidden = !isGamut
        kelvinLabel.isHidden = !isGamut
        kelvinWarm.isHidden = !isGamut
        kelvinCool.isHidden = !isGamut
        duvTitle.isHidden = !isGamut
        duvSlider.isHidden = !isGamut
        duvLabel.isHidden = !isGamut
        duvGreen.isHidden = !isGamut
        duvMagenta.isHidden = !isGamut
        gamutStatus.isHidden = !isGamut
        xyLabel.isHidden = !isGamut
        gamutHint.isHidden = !isGamut
        expandButton.isHidden = !isGamut
        needsLayout = true
        needsDisplay = true
    }

    // MARK: - 动作

    private func setChannel(_ index: Int, _ value: Double) {
        let c = current
        let model: ColorModel
        switch index {
        case 0: model = ColorModel(red: value, green: c.rgb.g, blue: c.rgb.b, alpha: c.alpha)
        case 1: model = ColorModel(red: c.rgb.r, green: value, blue: c.rgb.b, alpha: c.alpha)
        default: model = ColorModel(red: c.rgb.r, green: c.rgb.g, blue: value, alpha: c.alpha)
        }
        apply(model)
    }

    private func setBrightness(_ value: Double) {
        let hsv = current.hsv
        apply(ColorModel(hsv: HSV(h: hsv.h, s: hsv.s, v: value), alpha: current.alpha))
    }

    @objc private func modeChanged() {
        mode = modeSegment.selectedSegment
        updateMode()
    }

    @objc private func hexChanged() {
        guard let model = ColorModel(hex: hexField.stringValue) else {
            hexNote.stringValue = "输入无效"
            hexNote.textColor = .systemRed
            return
        }
        hexNote.stringValue = "RGBA / HEX"
        hexNote.textColor = .secondaryLabelColor
        apply(model, syncHex: false)
    }

    func controlTextDidChange(_ obj: Notification) {
        if obj.object as? NSTextField == hexField { hexChanged() }
    }

    @objc private func channelFieldChanged() {
        let values = channelFields.compactMap { Int($0.stringValue) }
        guard values.count == 3 else { return }
        apply(ColorModel(
            red: Double(min(max(values[0], 0), 255)) / 255,
            green: Double(min(max(values[1], 0), 255)) / 255,
            blue: Double(min(max(values[2], 0), 255)) / 255,
            alpha: current.alpha
        ))
    }

    @objc private func gamutChanged() {
        gamut.gamut = ColorSpaceGamut.allCases[gamutSegment.selectedSegment]
        syncGamutStatus()
    }

    @objc private func kelvinChanged() {
        gamut.kelvin = kelvinSlider.doubleValue
        kelvinLabel.stringValue = "\(Int(gamut.kelvin))K"
    }

    @objc private func duvChanged() {
        gamut.duv = duvSlider.doubleValue
        duvLabel.stringValue = String(format: "%+.3f", gamut.duv)
    }

    @objc private func pickScreen() { sampler.sample() }

    @objc private func addFavorite() {
        if favorites.contains(current) {
            flashSwatchHint("此色已在收藏中")
            return
        }
        guard favorites.count < ColorModel.favoritesLimit else {
            // 满额时不再静默挤掉旧色，明确提示用户先删除
            flashSwatchHint("收藏已满（上限 \(ColorModel.favoritesLimit)），右键色块可删除")
            return
        }
        favorites.insert(current, at: 0)
        ColorModel.saveFavorites(favorites)
        swatches.favorites = favorites
        flashSwatchHint("已收藏 · 共 \(favorites.count) 个")
    }

    /// 删除指定下标的收藏色（右键菜单触发）
    private func removeFavorite(at index: Int) {
        guard index >= 0, index < favorites.count else { return }
        favorites.remove(at: index)
        ColorModel.saveFavorites(favorites)
        swatches.favorites = favorites
        flashSwatchHint("已删除 · 共 \(favorites.count) 个")
    }

    /// 在色板标题处短暂显示提示
    private func flashSwatchHint(_ text: String) {
        let original = "色板"
        swatchTitle.stringValue = text
        swatchTitle.textColor = .systemOrange
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.swatchTitle.stringValue = original
            self?.swatchTitle.textColor = .labelColor
        }
    }

    private var gamutWindow: NSWindow?
    private weak var bigGamut: GamutNSView?

    @objc private func expandGamut() {
        // 复用已打开的窗口
        if let win = gamutWindow, win.isVisible {
            win.makeKeyAndOrderFront(nil)
            return
        }
        let size = NSSize(width: 900, height: 760)
        let win = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable],
                           backing: .buffered, defer: false)
        win.title = "CIE 1931 色度图 · 滚轮缩放 · ⌥拖拽平移"
        win.minSize = NSSize(width: 380, height: 380)
        let big = GamutNSView(color: current)
        big.gamut = gamut.gamut
        big.kelvin = gamut.kelvin
        big.duv = gamut.duv
        // 自适应铺满整个内容区，窗口缩放时图跟随
        big.frame = win.contentView!.bounds
        big.autoresizingMask = [.width, .height]
        big.onColor = { [weak self] color, xy in self?.apply(color, markerXY: xy) }
        win.contentView?.addSubview(big)
        win.center()
        win.makeKeyAndOrderFront(nil)
        gamutWindow = win
        bigGamut = big
    }

    @objc private func cancel() {
        apply(initialColor)
        window?.close()
    }

    @objc private func ok() { window?.close() }
}

extension ColorSpaceGamut {
    var rawIndex: Int { ColorSpaceGamut.allCases.firstIndex(of: self) ?? 0 }
}
