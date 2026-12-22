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
        let size = NSSize(width: 720, height: 920)
        let root = RootView(frame: NSRect(origin: .zero, size: size))
        root.autoresizingMask = [.width, .height]
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "ColorLab"
        window.minSize = NSSize(width: 640, height: 920)
        // 高度固定、宽度可自由拉伸，避免纵向裁切
        window.maxSize = NSSize(width: 2400, height: 920)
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

    private let modeSegment = NSSegmentedControl(
        labels: ["色轮", "滑块", "色度图", "色环"], trackingMode: .selectOne, target: nil, action: nil)
    private let expandButton = NSButton(title: "放大", target: nil, action: nil)
    private let eyedropperButton = NSButton(title: "吸管", target: nil, action: nil)
    private let hexLabel = NSTextField(labelWithString: "十六进制")
    private let hexField = NSTextField()
    private let hexNote = NSTextField(labelWithString: "")

    private let wheel: WheelNSView
    private let gamut: GamutNSView
    private let harmony: HarmonyNSView
    private let harmonySchemePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let harmonyNote = NSTextField(labelWithString: "")
    private let harmonySwatches: HarmonySwatchNSView
    private var customHarmonyColors: [ColorModel] = ColorModel.loadCustomHarmony()
    private var isSyncingHarmonyGradient = false
    /// 预设方案中被点选的节点；之后调明度只作用于该节点，避免层层重算基准色
    private var selectedHarmonyNode: Int?
    /// 预设方案逐节点覆盖：拖动节点或单独调明度后，该节点脱离公式独立存在
    private var harmonyNodeOverrides: [ColorModel?] = []

    /// 当前色环上显示的配色（预设方案按基准色算，自由方案用自选列表）
    private var activeHarmonyColors: [ColorModel] {
        if harmony.scheme == .custom { return customHarmonyColors }
        var colors = ColorHarmony.colors(for: harmony.base, scheme: harmony.scheme)
        for i in colors.indices where i < harmonyNodeOverrides.count {
            if let override = harmonyNodeOverrides[i] { colors[i] = override }
        }
        return colors
    }

    private func harmonyNodeCount() -> Int {
        ColorHarmony.colors(for: harmony.base, scheme: harmony.scheme).count
    }

    /// 基准色变化后按方案重新生成，清掉逐节点手工修改
    private func resetHarmonyNodeOverrides() {
        harmonyNodeOverrides = Array(repeating: nil, count: harmonyNodeCount())
    }

    /// 拖动节点前先把当前整组配色固化，保证只动被拖的那一个
    private func freezeHarmonyNodeOverrides() {
        if harmonyNodeOverrides.count != harmonyNodeCount() {
            harmonyNodeOverrides = activeHarmonyColors.map { Optional($0) }
        }
    }
    private let harmonyAddButton = NSButton(title: "＋ 加入当前色", target: nil, action: nil)
    private let harmonyClearButton = NSButton(title: "清空", target: nil, action: nil)
    private let channelSliders: [ValueSliderNSView]
    private let channelFields: [NSTextField]
    private let channelLabels: [NSTextField]
    private let brightnessSlider: ValueSliderNSView
    private let brightnessLabel = NSTextField(labelWithString: "明度")
    private let brightnessValue = NSTextField()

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
    private let opacityValue = NSTextField()
    private let opacitySlider: ValueSliderNSView

    private let gradientView: GradientNSView

    private let swatchTitle = NSTextField(labelWithString: "色板")
    private let swatchAdd = NSButton(title: "+ 收藏当前色", target: nil, action: nil)
    private let swatchClear = NSButton(title: "清空全部", target: nil, action: nil)
    private let swatches: SwatchNSView
    private let swatchScroll = NSScrollView()

    private let metricLabels: [NSTextField]
    private let copyHexButton = NSButton(title: "复制 HEX", target: nil, action: nil)
    private let copyCssButton = NSButton(title: "复制 CSS", target: nil, action: nil)
    private let sampler = AppKitScreenSampler()

    override init(frame frameRect: NSRect) {
        wheel = WheelNSView(color: current)
        gamut = GamutNSView(color: current)
        harmony = HarmonyNSView(base: current)
        harmonySwatches = HarmonySwatchNSView()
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
        swatchScroll.documentView = swatches
        swatchScroll.hasVerticalScroller = true
        swatchScroll.autohidesScrollers = true
        swatchScroll.drawsBackground = false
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
        gamut.onStopDrag = { [weak self] index, color, xy in
            guard let self else { return }
            self.gradientView.setStopColor(at: index, color: color)
            self.apply(color, markerXY: xy)
        }
        addSubview(gamut)

        // 色环：方案选择、说明、配色环、配色色块
        harmonySchemePopup.addItems(withTitles: HarmonyScheme.allCases.map { $0.displayName })
        harmonySchemePopup.target = self
        harmonySchemePopup.action = #selector(harmonySchemeChanged)
        for (i, s) in HarmonyScheme.allCases.enumerated() {
            harmonySchemePopup.item(at: i)?.toolTip = s.note
        }
        addSubview(harmonySchemePopup)
        harmonyNote.font = .systemFont(ofSize: 11)
        harmonyNote.textColor = .secondaryLabelColor
        harmonyNote.lineBreakMode = .byWordWrapping
        harmonyNote.maximumNumberOfLines = 2
        addSubview(harmonyNote)
        harmony.onPick = { [weak self] index, color in
            self?.selectHarmonyNode(index, color: color)
        }
        harmony.onNodeDrag = { [weak self] index, color in
            guard let self, self.harmony.scheme == .custom,
                  index < self.customHarmonyColors.count else { return }
            self.customHarmonyColors[index] = color
            ColorModel.saveCustomHarmony(self.customHarmonyColors)
            self.apply(color, syncSelectedStop: false, syncHarmonyBase: false)
        }
        harmony.onBaseChange = { [weak self] index, color in
            self?.rotateHarmonyBase(to: color, draggedIndex: index)
        }
        addSubview(harmony)

        // 自由配色：加入当前色 / 清空
        for b in [harmonyAddButton, harmonyClearButton] {
            b.bezelStyle = .rounded
            b.font = .systemFont(ofSize: 11)
            b.target = self
        }
        harmonyAddButton.action = #selector(addCustomHarmonyColor)
        harmonyClearButton.action = #selector(clearCustomHarmony)
        addSubview(harmonyAddButton)
        addSubview(harmonyClearButton)

        harmonySwatches.onPick = { [weak self] index, color in
            self?.selectHarmonyNode(index, color: color)
        }
        harmonySwatches.onFavorite = { [weak self] color in self?.favoriteColor(color) }
        addSubview(harmonySwatches)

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
        brightnessValue.font = .systemFont(ofSize: 11)
        brightnessValue.alignment = .right
        brightnessValue.delegate = self
        brightnessValue.target = self
        brightnessValue.action = #selector(brightnessValueChanged)
        brightnessValue.toolTip = "明度 0–100%，可直接输入"
        addSubview(brightnessValue)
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
        opacityValue.delegate = self
        opacityValue.target = self
        opacityValue.action = #selector(opacityValueChanged)
        opacityValue.toolTip = "不透明度 0–100%，可直接输入"
        addSubview(opacityValue)
        opacitySlider.onChange = { [weak self] value in
            guard let self = self else { return }
            self.apply(self.current.withAlpha(value))
        }
        addSubview(opacitySlider)

        gradientView.onCurrent = { [weak self] color in
            self?.apply(color, syncHarmonyBase: false)
        }
        gradientView.onStopsChanged = { [weak self] in
            guard let self else { return }
            self.stops = self.gradientView.stops
            if self.mode == 3, !self.isSyncingHarmonyGradient {
                let colors = self.stops.map { $0.color }
                if self.harmony.scheme == .custom {
                    // 自由配色：渐变增删或改色标，色环节点同步跟随
                    if colors != self.customHarmonyColors {
                        self.customHarmonyColors = colors
                        ColorModel.saveCustomHarmony(colors)
                        self.refreshHarmony()
                    }
                } else if colors != self.activeHarmonyColors {
                    // 预设方案：配色由基准色唯一决定，渐变改色后拉回与色环一致
                    self.syncGradientToHarmony()
                }
            }
            self.syncWheelMarkers()
            self.syncGamutMarkers()
        }
        addSubview(gradientView)

        swatchTitle.font = .boldSystemFont(ofSize: 13)
        addSubview(swatchTitle)
        swatchAdd.bezelStyle = .rounded
        swatchAdd.target = self
        swatchAdd.action = #selector(addFavorite)
        addSubview(swatchAdd)
        swatchClear.bezelStyle = .rounded
        swatchClear.target = self
        swatchClear.action = #selector(clearAllFavorites)
        swatchClear.toolTip = "清空全部收藏色（收藏数量无上限）"
        addSubview(swatchClear)
        swatches.onPick = { [weak self] color in self?.apply(color) }
        swatches.onRemoveMany = { [weak self] indices in self?.removeFavorites(at: indices) }
        swatches.onMove = { [weak self] from, to in self?.moveFavorite(from: from, to: to) }
        swatches.onClearAll = { [weak self] in self?.clearAllFavorites() }
        addSubview(swatchScroll)

        for label in metricLabels {
            label.font = .systemFont(ofSize: 11)
            label.textColor = .secondaryLabelColor
            addSubview(label)
        }

        copyHexButton.bezelStyle = .rounded
        copyHexButton.target = self
        copyHexButton.action = #selector(copyHex)
        copyHexButton.toolTip = "复制当前颜色到剪贴板"
        addSubview(copyHexButton)
        copyCssButton.bezelStyle = .rounded
        copyCssButton.target = self
        copyCssButton.action = #selector(copyCss)
        copyCssButton.toolTip = "复制当前渐变的 CSS"
        copyCssButton.keyEquivalent = "\r"
        addSubview(copyCssButton)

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
        let pad: CGFloat = 14
        let w = max(320, bounds.width - 2 * pad)

        // 顶部工具栏
        place(modeSegment, x: 0, top: 8, width: 252, height: 22, parentHeight: h)
        place(expandButton, x: 258, top: 8, width: 52, height: 22, parentHeight: h)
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
        // 色环模式：环在左侧，右侧放方案选择与说明，下方配色色块行
        harmony.frame = NSRect(x: 0, y: h - visualTop - 320, width: 320, height: 320)
        place(harmonySchemePopup, x: 330, top: 96, width: w - 340, height: 24, parentHeight: h)
        place(harmonyNote, x: 330, top: 126, width: w - 340, height: 34, parentHeight: h)
        place(harmonyAddButton, x: 330, top: 232, width: w - 415, height: 22, parentHeight: h)
        place(harmonyClearButton, x: w - 80, top: 232, width: 80, height: 22, parentHeight: h)
        harmonySwatches.frame = NSRect(x: 0, y: h - 410 - 34, width: w, height: 34)

        // 滑块模式：RGB 三通道 + 明度（放在主视觉区内）
        for i in 0..<3 {
            let top: CGFloat = 92 + CGFloat(i) * 54
            place(channelLabels[i], x: 0, top: top, width: 40, height: 22, parentHeight: h)
            place(channelSliders[i], x: 44, top: top, width: w - 118, height: 22, parentHeight: h)
            place(channelFields[i], x: w - 66, top: top, width: 58, height: 22, parentHeight: h)
        }
        // 明度条：色轮模式放色轮下方整条，滑块模式放 RGB 下方，色环模式放右侧控制区
        if mode == 0 {
            place(brightnessLabel, x: 0, top: 360, width: 70, height: 20, parentHeight: h)
            place(brightnessValue, x: w - 60, top: 360, width: 60, height: 20, parentHeight: h)
            place(brightnessSlider, x: 0, top: 380, width: w, height: 22, parentHeight: h)
        } else if mode == 3 {
            place(brightnessLabel, x: 330, top: 178, width: 70, height: 20, parentHeight: h)
            place(brightnessValue, x: w - 60, top: 178, width: 60, height: 20, parentHeight: h)
            place(brightnessSlider, x: 330, top: 202, width: w - 340, height: 22, parentHeight: h)
        } else if mode == 2 {
            // 色度图模式：明度条放右侧控制区底部（色温/Duv/提示之下）
            let bx: CGFloat = 320 + 10
            let bw: CGFloat = w - bx
            place(brightnessLabel, x: bx, top: 350, width: 70, height: 18, parentHeight: h)
            place(brightnessValue, x: w - 56, top: 350, width: 56, height: 18, parentHeight: h)
            place(brightnessSlider, x: bx, top: 370, width: bw, height: 20, parentHeight: h)
        } else {
            place(brightnessLabel, x: 0, top: 254, width: 40, height: 22, parentHeight: h)
            place(brightnessValue, x: w - 66, top: 254, width: 58, height: 22, parentHeight: h)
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

        // 渐变编辑器（预留两行 CSS 预览高度）
        gradientView.frame = NSRect(x: 0, y: h - 456 - 212, width: w, height: 212)

        // 色板：固定可视高度，内容超出时滚动（收藏数量无上限）
        place(swatchTitle, x: 0, top: 678, width: 180, height: 18, parentHeight: h)
        place(swatchAdd, x: w - 210, top: 676, width: 120, height: 20, parentHeight: h)
        place(swatchClear, x: w - 82, top: 676, width: 82, height: 20, parentHeight: h)
        swatchScroll.frame = NSRect(x: 0, y: h - 702 - 100, width: w, height: 100)
        swatches.frame = NSRect(x: 0, y: 0, width: w - 12,
                                height: max(100, swatches.contentHeight))

        // 数值面板：两行 × 4 项（标签 + 值成对），idx 最大 7 不越界
        let metricTop: CGFloat = 814
        for row in 0..<2 {
            for col in 0..<2 {
                let idx = row * 4 + col * 2
                let x: CGFloat = col == 0 ? 0 : w / 2
                let y = metricTop + CGFloat(row) * 20
                place(metricLabels[idx], x: x, top: y, width: 42, height: 16, parentHeight: h)
                place(metricLabels[idx + 1], x: x + 46, top: y, width: w / 2 - 46, height: 16, parentHeight: h)
            }
        }

        place(copyHexButton, x: w - 236, top: 888, width: 100, height: 24, parentHeight: h)
        place(copyCssButton, x: w - 128, top: 888, width: 128, height: 24, parentHeight: h)

        // 统一左右留白：所有视图在 0..w 内布局后整体右移 pad，避免贴边裁字
        for v in subviews { v.frame.origin.x += pad }
    }

    // MARK: - 状态同步

    private func apply(_ model: ColorModel, syncHex: Bool = true, markerXY: xyPoint? = nil,
                       syncSelectedStop: Bool = true, syncHarmonyBase: Bool = true) {
        current = model
        wheel.color = model
        syncWheelMarkers()
        syncGamutMarkers()
        // 点选渐变色标只作为当前色，不把它当成色环的基准色/序号①
        if syncHarmonyBase {
            harmony.base = model
            resetHarmonyNodeOverrides()
        }
        refreshHarmony()
        // 色环模式下，渐变始终镜像当前色环上的配色
        if mode == 3 { syncGradientToHarmony() }
        gamut.color = model
        // 色度图取色传入精确 xy（圆圈紧贴光标）；其它入口改色传 nil（回退到颜色反算的色度坐标）
        gamut.markerXY = markerXY
        bigGamut?.color = model
        bigGamut?.markerXY = markerXY
        // 色环模式下渐变始终镜像当前配色，不能再把当前色写进选中色标（否则点选节点会篡改 1 号位）
        if syncSelectedStop && mode != 3 { gradientView.current = model }
        swatches.current = model
        updateChannelSliders()
        updateBrightnessSlider()
        opacitySlider.value = model.alpha
        if window?.firstResponder !== opacityValue {
            opacityValue.stringValue = "\(Int((model.alpha * 100).rounded()))%"
        }
        // 只有当 Hex 框没有键盘焦点时才回写，避免打断用户输入；其它控件改色时实时同步显示
        if syncHex && window?.firstResponder !== hexField { hexField.stringValue = model.hex }
        syncGamutStatus()
        updateMetrics()
    }

    /// 预设配色整体旋转：被拖节点停在指针处，其它节点按方案角度关系同步移动。
    /// 已单独调过明度的节点随同样角度旋转，保留各自的明度修改。
    private func rotateHarmonyBase(to newBase: ColorModel, draggedIndex: Int) {
        let oldHue = harmony.base.hsv.h
        let newHue = newBase.hsv.h
        var delta = (newHue - oldHue).truncatingRemainder(dividingBy: 360)
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }

        harmony.base = newBase
        for i in harmonyNodeOverrides.indices {
            guard let c = harmonyNodeOverrides[i] else { continue }
            let hsv = c.hsv
            var h = (hsv.h + delta).truncatingRemainder(dividingBy: 360)
            if h < 0 { h += 360 }
            harmonyNodeOverrides[i] = ColorModel(hsv: HSV(h: h, s: hsv.s, v: hsv.v), alpha: c.alpha)
        }

        selectedHarmonyNode = draggedIndex
        let colors = activeHarmonyColors
        let picked = draggedIndex < colors.count ? colors[draggedIndex] : newBase
        // 不再让 apply 改基准或写节点明度覆盖，旋转结果已直接写入
        apply(picked, syncSelectedStop: false, syncHarmonyBase: false)
    }

    private func syncUI() {
        hexField.stringValue = current.hex
        hexNote.stringValue = "RGBA / HEX"
        syncWheelMarkers()
        syncGamutMarkers()
        harmony.base = current
        harmony.customColors = customHarmonyColors
        refreshHarmony()
        gamutSegment.selectedSegment = gamut.gamut.rawIndex
        kelvinSlider.doubleValue = gamut.kelvin
        kelvinLabel.stringValue = "\(Int(gamut.kelvin))K"
        duvSlider.doubleValue = gamut.duv
        duvLabel.stringValue = String(format: "%+.3f", gamut.duv)
        updateChannelSliders()
        updateBrightnessSlider()
        opacitySlider.value = current.alpha
        if window?.firstResponder !== opacityValue {
            opacityValue.stringValue = "\(Int((current.alpha * 100).rounded()))%"
        }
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
        if window?.firstResponder !== brightnessValue {
            brightnessValue.stringValue = "\(Int((hsv.v * 100).rounded()))%"
        }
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
        let showBrightness = mode == 0 || mode == 1 || mode == 2 || mode == 3
        brightnessLabel.isHidden = !showBrightness
        brightnessValue.isHidden = !showBrightness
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

        // 色环模式
        let isHarmony = mode == 3
        harmony.isHidden = !isHarmony
        harmonySchemePopup.isHidden = !isHarmony
        harmonyNote.isHidden = !isHarmony
        harmonySwatches.isHidden = !isHarmony
        // 自由配色按钮只在自由模式下显示
        let isCustom = isHarmony && harmony.scheme == .custom
        harmonyAddButton.isHidden = !isCustom
        harmonyClearButton.isHidden = !isCustom
        if isHarmony { syncGradientToHarmony() }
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
        let model = ColorModel(hsv: HSV(h: hsv.h, s: hsv.s, v: value), alpha: current.alpha)
        // 只有明度控件在选中序号 > 0 时单独调该节点，其它入口照常更新基准色
        if mode == 3, harmony.scheme != .custom,
           let idx = selectedHarmonyNode, idx > 0 {
            freezeHarmonyNodeOverrides()
            if idx < harmonyNodeOverrides.count {
                let node = harmonyNodeOverrides[idx] ?? activeHarmonyColors[idx]
                let nh = node.hsv
                harmonyNodeOverrides[idx] = ColorModel(
                    hsv: HSV(h: nh.h, s: nh.s, v: value), alpha: node.alpha)
                apply(model, syncSelectedStop: false, syncHarmonyBase: false)
                return
            }
        }
        apply(model)
    }

    /// 把当前渐变的各色标位置标注到色轮上
    private func syncWheelMarkers() {
        wheel.markers = gradientView.stops.map { $0.color }
    }

    /// 把当前渐变的各色标位置标注到色度图上（主图 + 放大图）
    private func syncGamutMarkers() {
        let colors = gradientView.stops.map { $0.color }
        gamut.setStopMarkers(colors)
        bigGamut?.setStopMarkers(colors)
    }

    /// 解析百分比输入（支持 0–100，可带 %），越界夹到 0–1，非法返回 nil
    private func parsePercent(_ text: String) -> Double? {
        let raw = text.trimmingCharacters(in: .whitespaces)
        let number = raw.hasSuffix("%") ? String(raw.dropLast()) : raw
        guard let pct = Double(number) else { return nil }
        return min(max(pct / 100, 0), 1)
    }

    /// 明度数值输入：实时预览，失焦/回车归一化
    @objc private func brightnessValueChanged() {
        guard let v = parsePercent(brightnessValue.stringValue) else { return }
        setBrightness(v)
    }

    /// 不透明度数值输入：实时预览，失焦/回车归一化
    @objc private func opacityValueChanged() {
        guard let a = parsePercent(opacityValue.stringValue) else { return }
        apply(ColorModel(red: current.rgb.r, green: current.rgb.g,
                         blue: current.rgb.b, alpha: a))
    }

    @objc private func modeChanged() {
        mode = modeSegment.selectedSegment
        if mode != 3 {
            selectedHarmonyNode = nil
            resetHarmonyNodeOverrides()
            refreshHarmony()
        }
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
        guard let field = obj.object as? NSTextField else { return }
        if field == hexField { hexChanged() }
        else if field == brightnessValue { brightnessValueChanged() }
        else if field == opacityValue { opacityValueChanged() }
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        guard let field = obj.object as? NSTextField else { return }
        // 失焦时归一化为整数百分比
        if field == brightnessValue {
            brightnessValue.stringValue = "\(Int((current.hsv.v * 100).rounded()))%"
        } else if field == opacityValue {
            opacityValue.stringValue = "\(Int((current.alpha * 100).rounded()))%"
        }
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

    @objc private func harmonySchemeChanged() {
        let idx = harmonySchemePopup.indexOfSelectedItem
        guard idx >= 0, idx < HarmonyScheme.allCases.count else { return }
        let scheme = HarmonyScheme.allCases[idx]
        harmony.scheme = scheme
        selectedHarmonyNode = nil
        resetHarmonyNodeOverrides()
        harmony.customColors = customHarmonyColors
        refreshHarmony()
        updateMode()
    }

    /// 点按色环节点/色块：只选中并取色，绝不把该色当成基准色重算整套方案。
    private func selectHarmonyNode(_ index: Int, color: ColorModel) {
        if harmony.scheme == .custom {
            selectedHarmonyNode = nil
            apply(color, syncSelectedStop: false)
        } else {
            selectedHarmonyNode = index
            apply(color, syncSelectedStop: false, syncHarmonyBase: false)
        }
    }

    /// 刷新色环的方案说明与配色色块
    private func refreshHarmony() {
        let scheme = harmony.scheme
        let colors = activeHarmonyColors
        if scheme == .custom {
            harmony.customColors = colors
            harmonyNote.stringValue = customHarmonyColors.isEmpty
                ? "自由配色 · 点「加入当前色」开始，拖动节点改色"
                : "自由配色 · 共 \(colors.count) 色，拖动节点改色并同步渐变"
        } else {
            harmonyNote.stringValue = selectedHarmonyNode.map {
                "\(scheme.displayName) · 已选序号 \($0 + 1)，拖动任意序号整体旋转、明度只调该色；点①恢复整体"
            } ?? "\(scheme.displayName) · \(scheme.note) · 拖动任意序号整体旋转"
        }
        harmony.displayColors = colors
        harmonySwatches.colors = colors
        // 点选节点优先；否则只有当前色精确等于某个节点才高亮
        harmonySwatches.activeIndex = selectedHarmonyNode ?? colors.firstIndex(where: { $0.hex == current.hex })
    }

    /// 色环与渐变严格一一对应：所有方案下，节点 i 对应色标 i，颜色种类与数量完全一致。
    /// 数量一致时只改颜色、保留用户调过的色标位置；数量变化才均匀重排位置。
    private func syncGradientToHarmony() {
        guard mode == 3 else { return }
        let colors = activeHarmonyColors
        guard !colors.isEmpty else { return }
        isSyncingHarmonyGradient = true
        defer { isSyncingHarmonyGradient = false }

        let count = colors.count
        if gradientView.stops.count == count {
            gradientView.setStopColors(colors)
        } else {
            let newStops = colors.enumerated().map { i, color -> GradientStop in
                GradientStop(position: count == 1 ? 0 : Double(i) / Double(count - 1),
                             color: color)
            }
            gradientView.replaceStops(newStops)
        }
        stops = gradientView.stops
        syncWheelMarkers()
        syncGamutMarkers()
    }

    @objc private func addCustomHarmonyColor() {
        if customHarmonyColors.contains(current) {
            flashSwatchHint("此色已在自由配色中")
            return
        }
        customHarmonyColors.append(current)
        ColorModel.saveCustomHarmony(customHarmonyColors)
        refreshHarmony()
        syncGradientToHarmony()
        flashSwatchHint("已加入自由配色 · 共 \(customHarmonyColors.count) 色")
    }

    @objc private func clearCustomHarmony() {
        guard !customHarmonyColors.isEmpty else { return }
        let count = customHarmonyColors.count
        customHarmonyColors.removeAll()
        ColorModel.saveCustomHarmony(customHarmonyColors)
        refreshHarmony()
        flashSwatchHint("已清空 \(count) 个自由配色")
    }

    /// 收藏单个配色（复用收藏逻辑）
    private func favoriteColor(_ color: ColorModel) {
        if favorites.contains(color) {
            flashSwatchHint("此色已在收藏中")
            return
        }
        favorites.insert(color, at: 0)
        persistFavorites()
        flashSwatchHint("已收藏 · 共 \(favorites.count) 个")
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
        // 收藏数量无上限
        favorites.insert(current, at: 0)
        persistFavorites()
        flashSwatchHint("已收藏 · 共 \(favorites.count) 个")
    }

    /// 批量删除收藏色（右键多选后触发）
    private func removeFavorites(at indices: Set<Int>) {
        let valid = indices.filter { $0 >= 0 && $0 < favorites.count }.sorted(by: >)
        guard !valid.isEmpty else { return }
        for i in valid { favorites.remove(at: i) }
        persistFavorites()
        flashSwatchHint("已删除 \(valid.count) 个 · 共 \(favorites.count) 个")
    }

    /// 拖拽移动收藏色排序
    private func moveFavorite(from: Int, to: Int) {
        guard from >= 0, from < favorites.count, to >= 0, to < favorites.count, from != to else { return }
        let color = favorites.remove(at: from)
        favorites.insert(color, at: to)
        persistFavorites()
        flashSwatchHint("已移动 · 共 \(favorites.count) 个")
    }

    /// 清空全部收藏
    @objc private func clearAllFavorites() {
        guard !favorites.isEmpty else {
            flashSwatchHint("收藏列表已是空的")
            return
        }
        let count = favorites.count
        favorites.removeAll()
        persistFavorites()
        flashSwatchHint("已清空 \(count) 个收藏")
    }

    /// 统一持久化并刷新色板视图与选中状态
    private func persistFavorites() {
        ColorModel.saveFavorites(favorites)
        swatches.favorites = favorites
        swatches.resetSelection()
        needsLayout = true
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
        big.setStopMarkers(gamut.stopMarkers)
        // 自适应铺满整个内容区，窗口缩放时图跟随
        big.frame = win.contentView!.bounds
        big.autoresizingMask = [.width, .height]
        big.onColor = { [weak self] color, xy in self?.apply(color, markerXY: xy) }
        big.onStopDrag = { [weak self] index, color, xy in
            guard let self else { return }
            self.gradientView.setStopColor(at: index, color: color)
            self.apply(color, markerXY: xy)
        }
        win.contentView?.addSubview(big)
        win.center()
        win.makeKeyAndOrderFront(nil)
        gamutWindow = win
        bigGamut = big
    }

    /// 复制当前颜色 Hex 到剪贴板
    @objc private func copyHex() {
        copyToPasteboard(current.hex)
        flashCopyHint("已复制 \(current.hex)")
    }

    /// 复制当前渐变 CSS 到剪贴板
    @objc private func copyCss() {
        copyToPasteboard(gradientView.cssString)
        flashCopyHint("已复制渐变 CSS")
    }

    private func copyToPasteboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    /// 在复制按钮处短暂显示反馈
    private func flashCopyHint(_ text: String) {
        let original = copyCssButton.title
        copyCssButton.title = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            self?.copyCssButton.title = original
        }
    }
}

extension ColorSpaceGamut {
    var rawIndex: Int { ColorSpaceGamut.allCases.firstIndex(of: self) ?? 0 }
}
