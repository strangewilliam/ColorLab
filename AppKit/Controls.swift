import Foundation
import AppKit
import CoreGraphics

// MARK: - 布局辅助

extension NSView {
    func place(_ view: NSView, x: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat, parentHeight: CGFloat) {
        view.frame = NSRect(x: x, y: parentHeight - top - height, width: width, height: height)
    }
}

// MARK: - 色轮

final class WheelNSView: NSView {
    var color: ColorModel { didSet { rebuild(); needsDisplay = true } }
    /// 需要标注在色轮上的渐变色标（用其色相/饱和度定位）
    var markers: [ColorModel] = [] { didSet { needsDisplay = true } }
    var onColor: ((ColorModel) -> Void)?

    private var disk: CGImage?
    private var lastBrightness = -1

    init(color: ColorModel) {
        self.color = color
        super.init(frame: .zero)
        rebuild()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) unavailable") }

    private func rebuild() {
        let v = Int((color.hsv.v * 100).rounded())
        if v != lastBrightness {
            disk = WheelRenderer.image(size: 420, brightness: Double(v) / 100)
            lastBrightness = v
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let side = min(bounds.width, bounds.height)
        let rect = CGRect(x: (bounds.width - side) / 2, y: (bounds.height - side) / 2,
                          width: side, height: side)
        if let disk {
            ctx.saveGState()
            ctx.addPath(CGPath(ellipseIn: rect, transform: nil))
            ctx.clip()
            ctx.draw(disk, in: rect)
            ctx.restoreGState()
        }
        ctx.setStrokeColor(NSColor.separatorColor.cgColor)
        ctx.setLineWidth(1)
        ctx.addPath(CGPath(ellipseIn: rect, transform: nil))
        ctx.strokePath()

        // 渐变色标位置标记：白色描边小圆 + 对应色的内圈，箭头从圆心指向它
        for (i, marker) in markers.enumerated() {
            let mh = marker.hsv
            let ma = mh.h * Double.pi / 180
            let mr = side / 2 * 0.99 * mh.s
            let mp = CGPoint(x: rect.midX + cos(ma) * mr, y: rect.midY + sin(ma) * mr)
            let dotR: CGFloat = 6
            let dot = CGRect(x: mp.x - dotR, y: mp.y - dotR, width: dotR * 2, height: dotR * 2)
            ctx.setFillColor(marker.nsColor.cgColor)
            ctx.fillEllipse(in: dot)
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(2)
            ctx.strokeEllipse(in: dot)
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.5).cgColor)
            ctx.setLineWidth(0.6)
            ctx.strokeEllipse(in: dot)
            // 序号
            let num = "\(i + 1)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 8),
                .foregroundColor: marker.hsv.v > 0.6 ? NSColor.black : NSColor.white
            ]
            let ts = num.size(withAttributes: attrs)
            num.draw(at: CGPoint(x: mp.x - ts.width / 2, y: mp.y - ts.height / 2), withAttributes: attrs)
        }

        let hsv = color.hsv
        let a = hsv.h * Double.pi / 180
        let radius = side / 2 * 0.99 * hsv.s
        let p = CGPoint(x: rect.midX + cos(a) * radius, y: rect.midY + sin(a) * radius)

        let path = CGMutablePath()
        path.move(to: CGPoint(x: p.x - 9, y: p.y))
        path.addLine(to: CGPoint(x: p.x + 9, y: p.y))
        path.move(to: CGPoint(x: p.x, y: p.y - 9))
        path.addLine(to: CGPoint(x: p.x, y: p.y + 9))
        ctx.setLineWidth(3)
        ctx.setStrokeColor(NSColor.black.cgColor)
        ctx.addPath(path)
        ctx.strokePath()
        ctx.setLineWidth(1.2)
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.addPath(path)
        ctx.strokePath()
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7))
    }

    override func mouseDown(with event: NSEvent) { pick(event) }
    override func mouseDragged(with event: NSEvent) { pick(event) }

    private func pick(_ event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let side = min(bounds.width, bounds.height)
        let rmax = side / 2 * 0.99
        let dx = p.x - bounds.midX
        let dy = p.y - bounds.midY
        let s = min(max(hypot(dx, dy) / rmax, 0), 1)
        var h = atan2(dy, dx) * 180 / Double.pi
        if h < 0 { h += 360 }
        let model = ColorModel(hsv: HSV(h: h, s: s, v: color.hsv.v), alpha: color.alpha)
        color = model
        onColor?(model)
    }
}

// MARK: - 通用渐变滑块

final class ValueSliderNSView: NSView {
    var value: Double { didSet { needsDisplay = true } }
    var fromColor: NSColor { didSet { needsDisplay = true } }
    var toColor: NSColor { didSet { needsDisplay = true } }
    var showsCheckerboard: Bool { didSet { needsDisplay = true } }
    var onChange: ((Double) -> Void)?

    init(value: Double, from: NSColor, to: NSColor, checkerboard: Bool = false) {
        self.value = value
        self.fromColor = from
        self.toColor = to
        self.showsCheckerboard = checkerboard
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) unavailable") }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let rect = bounds.insetBy(dx: 0, dy: 1)
        ctx.saveGState()
        ctx.addPath(colorlabRoundedPath(rect, radius: 5))
        ctx.clip()
        if showsCheckerboard { colorlabCheckerboard(ctx, rect) }
        if let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [fromColor.cgColor, toColor.cgColor] as CFArray,
            locations: [0, 1]
        ) {
            ctx.drawLinearGradient(gradient,
                                   start: CGPoint(x: rect.minX, y: rect.midY),
                                   end: CGPoint(x: rect.maxX, y: rect.midY),
                                   options: [])
        }
        ctx.restoreGState()

        let knobX = rect.minX + value * rect.width
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: CGRect(x: knobX - 8, y: bounds.midY - 8, width: 16, height: 16))
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.3).cgColor)
        ctx.setLineWidth(1)
        ctx.strokeEllipse(in: CGRect(x: knobX - 8, y: bounds.midY - 8, width: 16, height: 16))

        ctx.setStrokeColor(NSColor.separatorColor.cgColor)
        ctx.addPath(colorlabRoundedPath(rect, radius: 5))
        ctx.strokePath()
    }

    override func mouseDown(with event: NSEvent) { update(event) }
    override func mouseDragged(with event: NSEvent) { update(event) }

    private func update(_ event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        value = min(max((p.x - bounds.minX) / max(bounds.width, 1), 0), 1)
        onChange?(value)
    }
}

// MARK: - CIE 色度图

final class GamutNSView: NSView {
    var color: ColorModel { didSet { needsDisplay = true } }
    var gamut: ColorSpaceGamut = .srgb { didSet { needsDisplay = true } }
    var kelvin: Double = 6500 { didSet { needsDisplay = true } }
    var duv: Double = 0 { didSet { needsDisplay = true } }
    /// 取色时光标处的精确 xy。绘制标记点用它，避免 xy→RGB→xy 往返误差导致圆圈偏离光标。
    /// 由外部改色（hex/色轮/滑块）时置 nil，回退到 color.chromaticity。
    var markerXY: xyPoint? { didSet { needsDisplay = true } }
    /// 渐变各色标在色度图上的位置（带序号显示）
    var stopMarkers: [ColorModel] = [] { didSet { needsDisplay = true } }
    /// 各序号圆点的精确 xy（拖动时记录光标坐标，避免颜色反算的往返误差）；nil 表示回退到色标颜色反算
    private var stopXYs: [xyPoint?] = []
    private var draggingStop = false
    /// 拖动序号圆点：回调下标、颜色、精确 xy
    var onStopDrag: ((Int, ColorModel, xyPoint) -> Void)?
    var onColor: ((ColorModel, xyPoint) -> Void)?

    /// 用渐变色标刷新标记；非拖动状态下重置精确 xy（外部改色时圆点回到颜色对应的色度位置）
    func setStopMarkers(_ colors: [ColorModel]) {
        if colors.count != stopXYs.count || !draggingStop {
            stopXYs = Array(repeating: nil, count: colors.count)
        }
        stopMarkers = colors
    }

    // 缩放与平移（归一化坐标）。zoom=1 显示完整马蹄图，可放大到 12 倍。
    var zoom: CGFloat = 1 { didSet { needsDisplay = true } }
    var pan: CGPoint = .zero { didSet { needsDisplay = true } }

    private var background: CGImage?
    private var whitePoint: xyPoint {
        ColorTemperature.whitePoint(kelvin: kelvin, duv: duv)
    }

    init(color: ColorModel) {
        self.color = color
        super.init(frame: .zero)
        background = DiagramRenderer.image(size: 1200)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) unavailable") }

    /// 绘制区域：在视图内保持正方形的马蹄图，随窗口自适应
    private var plotRect: CGRect {
        let side = min(bounds.width, bounds.height)
        return CGRect(x: (bounds.width - side) / 2, y: (bounds.height - side) / 2,
                      width: side, height: side)
    }

    /// xy -> 归一化 [0,1]，再应用缩放/平移
    private func normalized(_ p: xyPoint) -> CGPoint {
        CGPoint(
            x: (p.x - DiagramRenderer.minX) / (DiagramRenderer.maxX - DiagramRenderer.minX),
            y: (p.y - DiagramRenderer.minY) / (DiagramRenderer.maxY - DiagramRenderer.minY)
        )
    }

    private func point(_ p: xyPoint) -> CGPoint {
        let n = normalized(p)
        let r = plotRect
        let sx = (n.x - 0.5 - pan.x) * zoom + 0.5
        let sy = (n.y - 0.5 - pan.y) * zoom + 0.5
        return CGPoint(x: r.minX + sx * r.width, y: r.minY + sy * r.height)
    }

    /// 视图坐标 -> xy（point 的逆变换）
    private func xy(from viewPoint: CGPoint) -> xyPoint {
        let r = plotRect
        let sx = (viewPoint.x - r.minX) / max(r.width, 1)
        let sy = (viewPoint.y - r.minY) / max(r.height, 1)
        let nx = (sx - 0.5) / zoom + 0.5 + pan.x
        let ny = (sy - 0.5) / zoom + 0.5 + pan.y
        return xyPoint(
            x: DiagramRenderer.minX + nx * (DiagramRenderer.maxX - DiagramRenderer.minX),
            y: DiagramRenderer.minY + ny * (DiagramRenderer.maxY - DiagramRenderer.minY)
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let r = plotRect
        // 底图：随缩放/平移绘制，超出裁剪
        if let background {
            ctx.saveGState()
            ctx.addPath(CGPath(rect: r, transform: nil))
            ctx.clip()
            let topLeft = point(xyPoint(x: DiagramRenderer.minX, y: DiagramRenderer.maxY))
            let bottomRight = point(xyPoint(x: DiagramRenderer.maxX, y: DiagramRenderer.minY))
            ctx.draw(background, in: CGRect(x: topLeft.x, y: bottomRight.y,
                                            width: bottomRight.x - topLeft.x,
                                            height: topLeft.y - bottomRight.y))
            ctx.restoreGState()
        }

        // 网格
        let grid = CGMutablePath()
        for v in stride(from: 0.1, through: 0.8, by: 0.1) {
            let px = point(xyPoint(x: v, y: 0)).x
            grid.move(to: CGPoint(x: px, y: r.minY))
            grid.addLine(to: CGPoint(x: px, y: r.maxY))
            let py = point(xyPoint(x: 0, y: v)).y
            grid.move(to: CGPoint(x: r.minX, y: py))
            grid.addLine(to: CGPoint(x: r.maxX, y: py))
        }
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.14).cgColor)
        ctx.setLineWidth(0.5)
        ctx.addPath(grid)
        ctx.strokePath()

        // 黑体轨迹
        let locusPath = CGMutablePath()
        var first = true
        for k in stride(from: 2000, through: 15000, by: 100) {
            let p = point(ColorTemperature.planckianLocus(Double(k)))
            if first { locusPath.move(to: p); first = false } else { locusPath.addLine(to: p) }
        }
        // 先画浅色托底，再画黑色实线，保证在任何底图上都看得清
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.45).cgColor)
        ctx.setLineWidth(3.2)
        ctx.setLineDash(phase: 0, lengths: [4, 3])
        ctx.addPath(locusPath)
        ctx.strokePath()
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.9).cgColor)
        ctx.setLineWidth(1.4)
        ctx.addPath(locusPath)
        ctx.strokePath()
        ctx.setLineDash(phase: 0, lengths: [])

        // 色域三角形
        let vertices = gamut.triangle.map { point($0) }
        let tri = CGMutablePath()
        tri.move(to: vertices[0])
        tri.addLine(to: vertices[1])
        tri.addLine(to: vertices[2])
        tri.closeSubpath()
        ctx.setFillColor(NSColor.controlAccentColor.withAlphaComponent(0.09).cgColor)
        ctx.addPath(tri)
        ctx.fillPath()
        ctx.setStrokeColor(NSColor.controlAccentColor.cgColor)
        ctx.setLineWidth(1.6)
        ctx.addPath(tri)
        ctx.strokePath()

        let names = ["R", "G", "B"]
        for (i, v) in vertices.enumerated() {
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: CGRect(x: v.x - 2.5, y: v.y - 2.5, width: 5, height: 5))
            NSString(string: names[i]).draw(
                at: CGPoint(x: v.x + 5, y: v.y - 12),
                withAttributes: [.font: NSFont.boldSystemFont(ofSize: 9), .foregroundColor: NSColor.white]
            )
        }

        // 白点到当前色的径向线：标记点优先用取色时的原始 xy
        let wp = point(whitePoint)
        let cp = point(markerXY ?? color.chromaticity)
        let radial = CGMutablePath()
        radial.move(to: wp)
        radial.addLine(to: cp)
        ctx.setStrokeColor(color.nsColor.withAlphaComponent(0.9).cgColor)
        ctx.setLineWidth(1.2)
        ctx.setLineDash(phase: 0, lengths: [3, 2])
        ctx.addPath(radial)
        ctx.strokePath()
        ctx.setLineDash(phase: 0, lengths: [])

        // 白点
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: CGRect(x: wp.x - 4, y: wp.y - 4, width: 8, height: 8))
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.75).cgColor)
        ctx.setLineWidth(1)
        ctx.strokeEllipse(in: CGRect(x: wp.x - 4, y: wp.y - 4, width: 8, height: 8))

        // 当前色
        ctx.setFillColor(color.nsColor.cgColor)
        ctx.fillEllipse(in: CGRect(x: cp.x - 6, y: cp.y - 6, width: 12, height: 12))
        ctx.setStrokeColor(color.contrastNSColor.cgColor)
        ctx.setLineWidth(2)
        ctx.strokeEllipse(in: CGRect(x: cp.x - 6, y: cp.y - 6, width: 12, height: 12))

        // 渐变各色标：带序号的小圆点，直观显示过渡路径经过的色度位置
        for (i, stop) in stopMarkers.enumerated() {
            let xy = stopXYs[i] ?? stop.chromaticity
            let sp = point(xy)
            let r: CGFloat = 7
            let dot = CGRect(x: sp.x - r, y: sp.y - r, width: r * 2, height: r * 2)
            ctx.setFillColor(stop.nsColor.cgColor)
            ctx.fillEllipse(in: dot)
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: dot)
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.5).cgColor)
            ctx.setLineWidth(0.6)
            ctx.strokeEllipse(in: dot)
            let num = "\(i + 1)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 8),
                .foregroundColor: stop.contrastNSColor
            ]
            let ts = num.size(withAttributes: attrs)
            num.draw(at: CGPoint(x: sp.x - ts.width / 2, y: sp.y - ts.height / 2), withAttributes: attrs)
        }
    }

    private var dragStart: NSPoint?
    private var panStart: CGPoint?
    private var dragStopIndex: Int?

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        dragStart = p
        // 按住 Option 或 Command 拖拽平移；否则命中序号圆点则进入拖动
        if event.modifierFlags.contains(.option) || event.modifierFlags.contains(.command) {
            panStart = pan
        } else if let hit = hitStop(at: p) {
            dragStopIndex = hit.index
            draggingStop = true
            // 圆点中心立即对齐光标（精确 xy），实现"跟手"
            let target = xy(from: p)
            stopXYs[hit.index] = target
            markerXY = target
            color = hit.color
            onColor?(hit.color, target)
            onStopDrag?(hit.index, hit.color, target)
            needsDisplay = true
        } else {
            pick(p)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if panStart != nil {
            let r = plotRect
            pan = CGPoint(x: panStart!.x + (p.x - dragStart!.x) / max(r.width, 1) / zoom,
                          y: panStart!.y + (p.y - dragStart!.y) / max(r.height, 1) / zoom)
        } else if let idx = dragStopIndex {
            // 序号圆点跟随光标，实时改写对应渐变色标颜色
            let target = xy(from: p)
            stopXYs[idx] = target
            let model = ColorModel(rgb: ColorScience.xyToDisplayRGB(target), alpha: stopMarkers[idx].alpha)
            color = model
            markerXY = target
            onColor?(model, target)
            onStopDrag?(idx, model, target)
            needsDisplay = true
        } else {
            pick(p)
        }
    }

    override func mouseUp(with event: NSEvent) {
        if dragStopIndex != nil {
            draggingStop = false
            dragStopIndex = nil
        }
        dragStart = nil
        panStart = nil
    }

    override func scrollWheel(with event: NSEvent) {
        // 以鼠标位置为锚点缩放
        let p = convert(event.locationInWindow, from: nil)
        let before = normalized(xy(from: p))
        let factor: CGFloat = event.deltaY > 0 ? 1.12 : (event.deltaY < 0 ? 1 / 1.12 : 1)
        zoom = min(max(zoom * factor, 1), 16)
        let after = normalized(xy(from: p))
        pan = CGPoint(x: pan.x + (before.x - after.x), y: pan.y + (before.y - after.y))
    }

    /// 命中渐变色标圆点（视图坐标），返回下标、颜色与当前精确 xy
    private func hitStop(at p: NSPoint) -> (index: Int, color: ColorModel, xy: xyPoint)? {
        for (i, stop) in stopMarkers.enumerated() {
            let xy = stopXYs[i] ?? stop.chromaticity
            let sp = point(xy)
            if hypot(p.x - sp.x, p.y - sp.y) < 10 {
                return (i, stop, xy)
            }
        }
        return nil
    }

    private func pick(_ p: NSPoint) {
        let target = xy(from: p)
        let model = ColorModel(rgb: ColorScience.xyToDisplayRGB(target), alpha: color.alpha)
        markerXY = target
        color = model
        onColor?(model, target)
    }
}

// MARK: - 渐变编辑器

final class GradientNSView: NSView, NSTextFieldDelegate {
    var stops: [GradientStop] { didSet { rebuildPreview() } }
    var current: ColorModel {
        didSet {
            if let id = selectedID, let idx = stops.firstIndex(where: { $0.id == id }) {
                stops[idx].color = current
                rebuildPreview()
            }
        }
    }

    var onCurrent: ((ColorModel) -> Void)?
    var onStopsChanged: (() -> Void)?

    /// 当前渐变对应的 CSS（供外部复制）
    var cssString: String {
        GradientEngine.css(stops: stops, angle: angle, kind: kind, space: interpolation)
    }

    /// 由色度图拖动序号圆点触发：改写指定下标色标的颜色并刷新预览
    func setStopColor(at index: Int, color: ColorModel) {
        guard index >= 0, index < stops.count else { return }
        stops[index].color = color
        if selectedID == stops[index].id {
            hexField.stringValue = color.hex
        }
        rebuildPreview()
        onStopsChanged?()
    }

    /// 整体换一组色标（自由配色节点增减时调用），选中项落在第一个
    func replaceStops(_ newStops: [GradientStop]) {
        selectedID = newStops.first?.id
        stops = newStops
    }

    /// 按序写入多个色标颜色，保留各自位置；数量须一致
    func setStopColors(_ colors: [ColorModel]) {
        guard colors.count == stops.count else { return }
        for i in colors.indices { stops[i].color = colors[i] }
        rebuildPreview()
        onStopsChanged?()
    }

    private var selectedID: UUID?
    private var angle: Double = 135
    private var interpolation: InterpolationSpace = .oklab
    private var kind: GradientKind = .linear
    private var preview: CGImage?

    private let titleLabel = NSTextField(labelWithString: "渐变")
    private let kindSegment = NSSegmentedControl(labels: ["线性", "径向"], trackingMode: .selectOne, target: nil, action: nil)
    private let addButton = NSButton(title: "+", target: nil, action: nil)
    private let removeButton = NSButton(title: "−", target: nil, action: nil)
    private let angleLabel = NSTextField(labelWithString: "角度")
    private let angleSlider = NSSlider(value: 135, minValue: 0, maxValue: 360, target: nil, action: nil)
    private let angleField = NSTextField(string: "135°")
    private let spaceLabel = NSTextField(labelWithString: "插值")
    private let spacePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let formulaLabel = NSTextField(labelWithString: "")
    private let hexField = NSTextField()
    private let posField = NSTextField(string: "0%")
    private let posSlider = NSSlider(value: 0, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let cssLabel = NSTextField(labelWithString: "")
    private let copyButton = NSButton(title: "复制 CSS", target: nil, action: nil)

    init(stops: [GradientStop], current: ColorModel) {
        self.stops = stops
        self.current = current
        super.init(frame: .zero)
        selectedID = stops.first?.id
        setupControls()
        rebuildPreview()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) unavailable") }

    private func setupControls() {
        titleLabel.font = .boldSystemFont(ofSize: 13)
        addSubview(titleLabel)

        kindSegment.selectedSegment = 0
        kindSegment.target = self
        kindSegment.action = #selector(kindChanged)
        addSubview(kindSegment)

        addButton.bezelStyle = .smallSquare
        addButton.target = self
        addButton.action = #selector(addStopFromButton)
        addButton.toolTip = "添加色标（最多 8 个）"
        addSubview(addButton)

        removeButton.bezelStyle = .smallSquare
        removeButton.target = self
        removeButton.action = #selector(removeStop)
        removeButton.toolTip = "删除选中色标（至少保留 2 个）"
        addSubview(removeButton)

        angleLabel.font = .systemFont(ofSize: 11)
        angleLabel.textColor = .secondaryLabelColor
        addSubview(angleLabel)

        angleSlider.target = self
        angleSlider.action = #selector(angleChanged)
        addSubview(angleSlider)

        angleField.font = .systemFont(ofSize: 11)
        angleField.alignment = .right
        angleField.delegate = self
        angleField.target = self
        angleField.action = #selector(angleFieldChanged)
        angleField.toolTip = "渐变角度 0–360°，可直接输入"
        addSubview(angleField)

        spaceLabel.font = .systemFont(ofSize: 11)
        spaceLabel.textColor = .secondaryLabelColor
        addSubview(spaceLabel)

        spacePopup.addItems(withTitles: InterpolationSpace.allCases.map { $0.displayName })
        for (i, space) in InterpolationSpace.allCases.enumerated() {
            spacePopup.item(at: i)?.toolTip = "\(space.displayName)\n公式：\(space.formula)\n\(space.note)"
        }
        spacePopup.selectItem(at: InterpolationSpace.allCases.firstIndex(of: .oklab) ?? 0)
        spacePopup.target = self
        spacePopup.action = #selector(spaceChanged)
        addSubview(spacePopup)

        formulaLabel.font = .systemFont(ofSize: 11)
        formulaLabel.textColor = .secondaryLabelColor
        formulaLabel.lineBreakMode = .byTruncatingTail
        formulaLabel.toolTip = InterpolationSpace.srgbInverseNote
        addSubview(formulaLabel)

        hexField.font = .systemFont(ofSize: 12)
        hexField.delegate = self
        hexField.target = self
        hexField.action = #selector(hexChanged)
        addSubview(hexField)

        posField.font = .systemFont(ofSize: 12)
        posField.alignment = .right
        posField.delegate = self
        posField.target = self
        posField.action = #selector(posFieldChanged)
        posField.toolTip = "色标位置 0–100%，可直接输入"
        addSubview(posField)

        posSlider.target = self
        posSlider.action = #selector(positionChanged)
        addSubview(posSlider)

        cssLabel.font = .systemFont(ofSize: 12)
        cssLabel.textColor = .secondaryLabelColor
        cssLabel.lineBreakMode = .byWordWrapping
        cssLabel.maximumNumberOfLines = 3
        addSubview(cssLabel)

        copyButton.bezelStyle = .rounded
        copyButton.target = self
        copyButton.action = #selector(copyCSS)
        addSubview(copyButton)

        refreshFields()
    }

    override func layout() {
        super.layout()
        let h = bounds.height
        let w = bounds.width
        place(titleLabel, x: 0, top: 0, width: 60, height: 18, parentHeight: h)
        // 右侧工具按钮贴右对齐，随宽度伸展
        place(removeButton, x: w - 24, top: -1, width: 24, height: 20, parentHeight: h)
        place(addButton, x: w - 52, top: -1, width: 24, height: 20, parentHeight: h)
        place(kindSegment, x: w - 134, top: -1, width: 82, height: 20, parentHeight: h)
        place(angleLabel, x: 0, top: 88, width: 34, height: 18, parentHeight: h)
        place(angleField, x: w - 54, top: 87, width: 54, height: 20, parentHeight: h)
        place(angleSlider, x: 38, top: 88, width: max(60, w - 104), height: 18, parentHeight: h)
        place(spaceLabel, x: 0, top: 112, width: 34, height: 18, parentHeight: h)
        place(spacePopup, x: 38, top: 110, width: 140, height: 20, parentHeight: h)
        place(formulaLabel, x: 184, top: 112, width: max(60, w - 190), height: 18, parentHeight: h)
        place(hexField, x: 0, top: 138, width: 90, height: 20, parentHeight: h)
        place(posField, x: 92, top: 137, width: 50, height: 20, parentHeight: h)
        place(posSlider, x: 146, top: 138, width: max(60, w - 152), height: 20, parentHeight: h)
        // CSS 预览占满左侧可用宽度，最多两行换行；复制按钮贴右
        place(copyButton, x: w - 92, top: 164, width: 92, height: 20, parentHeight: h)
        place(cssLabel, x: 0, top: 160, width: max(60, w - 100), height: 46, parentHeight: h)
    }

    private func rebuildPreview() {
        let w = Int(max(bounds.width, 400))
        preview = GradientRenderer.image(width: w, height: 28, stops: stops, angle: angle,
                                         kind: kind, space: interpolation)
        refreshFields()
        needsDisplay = true
    }

    private func refreshFields() {
        guard let selected = stops.first(where: { $0.id == selectedID }) else { return }
        hexField.stringValue = selected.color.hex
        posField.stringValue = String(format: "%.0f%%", selected.position * 100)
        posSlider.doubleValue = selected.position
        angleField.stringValue = "\(Int(angle))°"
        cssLabel.stringValue = GradientEngine.css(stops: stops, angle: angle, kind: kind, space: interpolation)
        cssLabel.toolTip = cssLabel.stringValue
        formulaLabel.stringValue = interpolation.shortFormula
        formulaLabel.toolTip = "公式：\(interpolation.formula)\n\(interpolation.note)"
        angleSlider.isEnabled = kind == .linear
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        if let preview {
            ctx.draw(preview, in: CGRect(x: 0, y: bounds.height - 76, width: bounds.width, height: 28))
        }
        let track = NSRect(x: 0, y: bounds.height - 52, width: bounds.width, height: 20)
        ctx.saveGState()
        ctx.addPath(colorlabRoundedPath(track, radius: 5))
        ctx.clip()
        colorlabCheckerboard(ctx, track)
        ctx.restoreGState()

        for (i, stop) in stops.enumerated() {
            // 两端色标往里收半个半径，否则序号和圆点会被视图边缘裁掉
            let x = min(max(bounds.minX + stop.position * bounds.width, bounds.minX + 7),
                        bounds.maxX - 7)
            let rect = CGRect(x: x - 7, y: track.minY + 3, width: 14, height: 14)
            ctx.setFillColor(stop.color.nsColor.cgColor)
            ctx.fillEllipse(in: rect)
            ctx.setStrokeColor(stop.id == selectedID
                ? NSColor.controlAccentColor.cgColor
                : NSColor.secondaryLabelColor.cgColor)
            ctx.setLineWidth(stop.id == selectedID ? 2.5 : 1)
            ctx.strokeEllipse(in: rect)
            // 色标序号：与色环/色度图上的节点编号一致（自由配色下即节点 i+1）
            let label = "\(i + 1)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 8),
                .foregroundColor: stop.color.contrastNSColor
            ]
            let ts = label.size(withAttributes: attrs)
            label.draw(at: CGPoint(x: rect.midX - ts.width / 2, y: rect.midY - ts.height / 2),
                       withAttributes: attrs)
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        // track 绘制在 y = bounds.height-52，高 20，即 [h-52, h-32]
        // 命中区域必须与绘制区域对称，否则点击位置与色标显示位置错位
        let trackMinY = bounds.height - 52
        let trackMaxY = trackMinY + 20
        guard p.y >= trackMinY - 8 && p.y <= trackMaxY + 8 else { return }
        let position = min(max(p.x / max(bounds.width, 1), 0), 1)

        if let hit = stops.first(where: { abs($0.position - position) < 0.035 }) {
            selectedID = hit.id
            hexField.stringValue = hit.color.hex
            posField.stringValue = String(format: "%.0f%%", hit.position * 100)
            posSlider.doubleValue = hit.position
            // 同步到主界面：顶部 Hex 框、色轮、RGB 滑块、色度图圆点都跟随选中色标
            onCurrent?(hit.color)
            needsDisplay = true
            return
        }
        addStop(at: position)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let id = selectedID, let idx = stops.firstIndex(where: { $0.id == id }) else { return }
        let p = convert(event.locationInWindow, from: nil)
        stops[idx].position = min(max(p.x / max(bounds.width, 1), 0), 1)
        refreshFields()
        needsDisplay = true
        onStopsChanged?()
    }

    @objc private func kindChanged() {
        kind = kindSegment.selectedSegment == 0 ? .linear : .radial
        rebuildPreview()
    }

    @objc private func angleChanged() {
        angle = angleSlider.doubleValue
        rebuildPreview()
    }

    @objc private func spaceChanged() {
        interpolation = InterpolationSpace.allCases[spacePopup.indexOfSelectedItem]
        rebuildPreview()
    }

    @objc private func hexChanged() {
        guard let id = selectedID,
              let model = ColorModel(hex: hexField.stringValue),
              let idx = stops.firstIndex(where: { $0.id == id }) else { return }
        stops[idx].color = model
        rebuildPreview()
        onStopsChanged?()
    }

    @objc private func positionChanged() {
        guard let id = selectedID, let idx = stops.firstIndex(where: { $0.id == id }) else { return }
        stops[idx].position = posSlider.doubleValue
        posField.stringValue = String(format: "%.0f%%", stops[idx].position * 100)
        needsDisplay = true
        onStopsChanged?()
    }

    /// 角度输入框：支持直接输入数字（可带 °），回车/失焦时归一到 0–360
    @objc private func angleFieldChanged() {
        let raw = angleField.stringValue.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "°", with: "")
        guard let value = Double(raw) else { angleField.stringValue = "\(Int(angle))°"; return }
        angle = min(max(value, 0), 360)
        angleSlider.doubleValue = angle
        angleField.stringValue = "\(Int(angle))°"
        rebuildPreview()
    }

    /// 位置输入框：支持直接输入百分比（可带 %），归一到 0–100%
    @objc private func posFieldChanged() {
        let raw = posField.stringValue.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "%", with: "")
        guard let value = Double(raw),
              let id = selectedID,
              let idx = stops.firstIndex(where: { $0.id == id }) else {
            posField.stringValue = String(format: "%.0f%%", (stops.first(where: { $0.id == selectedID })?.position ?? 0) * 100)
            return
        }
        stops[idx].position = min(max(value / 100, 0), 1)
        posSlider.doubleValue = stops[idx].position
        posField.stringValue = String(format: "%.0f%%", stops[idx].position * 100)
        needsDisplay = true
        onStopsChanged?()
    }

    @objc private func copyCSS() {
        let css = GradientEngine.css(stops: stops, angle: angle, kind: kind, space: interpolation)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(css, forType: .string)
        copyButton.title = "已复制"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.copyButton.title = "复制 CSS"
        }
    }

    @objc private func addStopFromButton() { addStop(at: 0.5) }

    private func addStop(at position: Double) {
        // 色标数量不设上限：自由配色下必须与色环节点一一对应
        let color = GradientEngine.color(at: position, stops: stops, space: interpolation)
        let stop = GradientStop(position: position, color: color)
        stops.append(stop)
        selectedID = stop.id
        rebuildPreview()
        onStopsChanged?()
    }

    @objc private func removeStop() {
        guard let id = selectedID, stops.count > 2,
              let idx = stops.firstIndex(where: { $0.id == id }) else { return }
        stops.remove(at: idx)
        selectedID = stops.first?.id
        rebuildPreview()
        onStopsChanged?()
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let field = obj.object as? NSTextField else { return }
        if field == hexField { hexChanged(); return }
        // 实时解析，但不回写正在编辑的字段（避免光标跳动）；回车/失焦时再归一化
        if field == angleField {
            let raw = field.stringValue.replacingOccurrences(of: "°", with: "")
            if let value = Double(raw) {
                angle = min(max(value, 0), 360)
                angleSlider.doubleValue = angle
                rebuildPreviewNoRefresh()
            }
        } else if field == posField {
            let raw = field.stringValue.replacingOccurrences(of: "%", with: "")
            if let value = Double(raw), let id = selectedID,
               let idx = stops.firstIndex(where: { $0.id == id }) {
                stops[idx].position = min(max(value / 100, 0), 1)
                posSlider.doubleValue = stops[idx].position
                needsDisplay = true
                onStopsChanged?()
            }
        }
    }

    /// 重建预览与 CSS，但不刷新输入框文本（实时输入时用）
    private func rebuildPreviewNoRefresh() {
        let w = Int(max(bounds.width, 400))
        preview = GradientRenderer.image(width: w, height: 28, stops: stops, angle: angle,
                                         kind: kind, space: interpolation)
        cssLabel.stringValue = GradientEngine.css(stops: stops, angle: angle, kind: kind, space: interpolation)
        cssLabel.toolTip = cssLabel.stringValue
        needsDisplay = true
    }
}

// MARK: - 色板

final class SwatchNSView: NSView {
    var current: ColorModel { didSet { needsDisplay = true } }
    var favorites: [ColorModel] { didSet { needsDisplay = true } }
    var onPick: ((ColorModel) -> Void)?
    /// 批量删除收藏色，参数是 favorites 下标集合
    var onRemoveMany: ((Set<Int>) -> Void)?
    /// 拖拽移动收藏色（favorites 下标）
    var onMove: ((Int, Int) -> Void)?
    /// 清空全部收藏
    var onClearAll: (() -> Void)?

    private var items: [ColorModel] { [current] + favorites }
    private let cell: CGFloat = 20
    private let gap: CGFloat = 4
    private let columns = 12

    /// 选中项（items 下标，0 为当前色，不参与删除/排序）
    private var selected: Set<Int> = []
    private var anchor: Int?
    private var dragFrom: Int?
    private var dragMoved = false

    /// 按收藏数量计算内容高度，供外层 NSScrollView 使用
    var contentHeight: CGFloat {
        let rows = max(1, (items.count + columns - 1) / columns)
        return CGFloat(rows) * (cell + gap) + gap
    }

    init(current: ColorModel, favorites: [ColorModel]) {
        self.current = current
        self.favorites = favorites
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) unavailable") }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let originY = bounds.height - cell
        for (i, item) in items.enumerated() {
            let col = i % columns
            let row = i / columns
            let rect = CGRect(x: CGFloat(col) * (cell + gap),
                              y: originY - CGFloat(row) * (cell + gap),
                              width: cell, height: cell)
            colorlabCheckerboard(ctx, rect, cell: 7)
            ctx.setFillColor(item.nsColor.cgColor)
            ctx.fill(rect)
            if selected.contains(i) {
                ctx.setStrokeColor(NSColor.controlAccentColor.cgColor)
                ctx.setLineWidth(2.4)
            } else if i == 0 {
                ctx.setStrokeColor(NSColor.controlAccentColor.cgColor)
                ctx.setLineWidth(1.6)
            } else {
                ctx.setStrokeColor(NSColor.secondaryLabelColor.withAlphaComponent(0.4).cgColor)
                ctx.setLineWidth(0.5)
            }
            ctx.stroke(rect)
        }
    }

    /// 命中色块索引（items 下标，0 = 当前色）
    private func index(at event: NSEvent) -> Int? {
        let p = convert(event.locationInWindow, from: nil)
        let col = Int(p.x / (cell + gap))
        let row = Int((bounds.height - p.y) / (cell + gap))
        guard col >= 0, col < columns, row >= 0 else { return nil }
        let index = row * columns + col
        return index < items.count ? index : nil
    }

    override func mouseDown(with event: NSEvent) {
        guard let index = index(at: event) else { return }
        let flags = event.modifierFlags
        if flags.contains(.command) {
            if index > 0 {
                if selected.contains(index) { selected.remove(index) } else { selected.insert(index) }
                anchor = index
                needsDisplay = true
            }
            return
        }
        if flags.contains(.shift), let a = anchor {
            let lo = min(a, max(1, index)), hi = max(a, index)
            selected = Set(lo...hi).filter { $0 > 0 && $0 < items.count }
            needsDisplay = true
            return
        }
        // 普通点击：先记为拖拽候选，mouseUp 时若未移动则单选并取色
        dragFrom = index
        dragMoved = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let from = dragFrom, from > 0, let to = index(at: event), to > 0, to != from else { return }
        dragMoved = true
        onMove?(from - 1, to - 1)
        selected = [to]
        anchor = to
        dragFrom = to
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragFrom = nil }
        if dragMoved { return }
        guard let index = index(at: event) else { return }
        if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.shift) { return }
        selected = [index]
        anchor = index
        needsDisplay = true
        onPick?(items[index])
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let index = index(at: event), index > 0 else { return }
        if !selected.contains(index) {
            selected = [index]
            anchor = index
            needsDisplay = true
        }
        let favIndices = selected.filter { $0 > 0 }.map { $0 - 1 }.sorted()
        pendingDelete = Set(favIndices)
        let menu = NSMenu()
        if !favIndices.isEmpty {
            let del = NSMenuItem(title: "删除选中（\(favIndices.count)）", action: #selector(deleteSelected(_:)), keyEquivalent: "")
            del.target = self
            menu.addItem(del)
        }
        let clear = NSMenuItem(title: "清空全部收藏", action: #selector(clearAll(_:)), keyEquivalent: "")
        clear.target = self
        menu.addItem(clear)
        let deselect = NSMenuItem(title: "取消选择", action: #selector(deselectAll(_:)), keyEquivalent: "")
        deselect.target = self
        menu.addItem(deselect)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "取消", action: nil, keyEquivalent: ""))
        let p = convert(event.locationInWindow, from: nil)
        menu.popUp(positioning: nil, at: p, in: self)
    }

    /// 右键菜单把当前选中集合存到 tag，供 action 读取
    private var pendingDelete: Set<Int> = []

    @objc private func deleteSelected(_ item: NSMenuItem) {
        onRemoveMany?(pendingDelete)
    }

    @objc private func clearAll(_ item: NSMenuItem) { onClearAll?() }

    @objc private func deselectAll(_ item: NSMenuItem) {
        selected.removeAll()
        anchor = nil
        needsDisplay = true
    }

    /// 收藏变动后由外部调用，清理已失效的选中下标
    func resetSelection() {
        selected.removeAll()
        anchor = nil
        needsDisplay = true
    }
}

// MARK: - 色环（配色关系）

final class HarmonyNSView: NSView {
    var base: ColorModel { didSet { rebuildRing(); needsDisplay = true } }
    var scheme: HarmonyScheme = .complementary { didSet { needsDisplay = true } }
    /// 自由配色模式下的自选颜色（scheme == .custom 时使用）
    var customColors: [ColorModel] = [] { didSet { needsDisplay = true } }
    /// 外部下发的实际显示颜色（用于预设方案的逐节点明度调整）
    var displayColors: [ColorModel]? { didSet { needsDisplay = true } }
    /// 点按色环节点：(节点下标, 颜色)。点按只选中取色，不直接改配色
    var onPick: ((Int, ColorModel) -> Void)?
    /// 自由配色：拖动某节点只改该节点（色相取指针角度）
    var onNodeDrag: ((Int, ColorModel) -> Void)?
    /// 预设配色：拖动任意节点时整套方案一起旋转，保持方案内角度关系
    var onBaseChange: ((Int, ColorModel) -> Void)?

    private var dragIndex: Int?
    private var dragMoved = false
    private var ring: CGImage?
    private var ringSaturation: Double = 1
    private var ringBrightness: Double = 1

    init(base: ColorModel) {
        self.base = base
        super.init(frame: .zero)
        rebuildRing()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) unavailable") }

    /// 环底图用当前色的饱和度/明度渲染，让色环与实际配色一致
    private func rebuildRing() {
        let hsv = base.hsv
        let s = max(0.45, hsv.s)
        let v = max(0.55, hsv.v)
        if ring == nil || abs(s - ringSaturation) > 0.05 || abs(v - ringBrightness) > 0.05 {
            ring = WheelRenderer.hueRing(size: 480, saturation: s, brightness: v)
            ringSaturation = s
            ringBrightness = v
        }
    }

    private var geometry: (rect: CGRect, outer: CGFloat, inner: CGFloat) {
        let side = min(bounds.width, bounds.height)
        let rect = CGRect(x: (bounds.width - side) / 2, y: (bounds.height - side) / 2,
                          width: side, height: side)
        let outer = side / 2 * 0.92
        let inner = outer * 0.62
        return (rect, outer, inner)
    }

    /// 各和谐色在环上的位置（角度 + 颜色），第 0 个为基准色。
    /// 位置直接取该节点实际颜色的色相，拖动后圆点才能停在指针位置
    private var nodes: [(angle: Double, color: ColorModel)] {
        let colors = displayColors ?? (scheme == .custom
            ? customColors
            : ColorHarmony.colors(for: base, scheme: scheme))
        return colors.map { (angle: $0.hsv.h, color: $0) }
    }

    /// 第 i 个节点在视图中的坐标（单色系用不同半径避免重叠）
    private func nodePoint(_ i: Int, angle: Double, g: (rect: CGRect, outer: CGFloat, inner: CGFloat)) -> CGPoint {
        let cx = g.rect.midX, cy = g.rect.midY
        let mid = (g.outer + g.inner) / 2
        let r = (scheme == .monochromatic)
            ? g.inner + (g.outer - g.inner) * (0.2 + 0.2 * Double(i))
            : mid
        let a = angle * Double.pi / 180
        return CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let g = geometry
        if let ring {
            ctx.draw(ring, in: g.rect)
        }
        // 环内外描边
        ctx.setStrokeColor(NSColor.separatorColor.cgColor)
        ctx.setLineWidth(1)
        ctx.addPath(CGPath(ellipseIn: g.rect.insetBy(dx: g.rect.width / 2 - g.outer,
                                                      dy: g.rect.height / 2 - g.outer), transform: nil))
        ctx.strokePath()
        let innerRect = g.rect.insetBy(dx: g.rect.width / 2 - g.inner,
                                       dy: g.rect.height / 2 - g.inner)
        ctx.addPath(CGPath(ellipseIn: innerRect, transform: nil))
        ctx.strokePath()

        let cx = g.rect.midX, cy = g.rect.midY
        let mid = (g.outer + g.inner) / 2
        let ns = nodes

        // 连接各配色点，形成几何关系
        if ns.count > 1 {
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.85).cgColor)
            ctx.setLineWidth(1.4)
            let path = CGMutablePath()
            for (i, node) in ns.enumerated() {
                let a = node.angle * Double.pi / 180
                let p = CGPoint(x: cx + cos(a) * mid, y: cy + sin(a) * mid)
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            if ns.count > 2 {
                path.closeSubpath()
            }
            ctx.addPath(path)
            ctx.strokePath()
        }

        // 各配色节点
        for (i, node) in ns.enumerated() {
            let p = nodePoint(i, angle: node.angle, g: g)
            let dotR: CGFloat = 9
            let dot = CGRect(x: p.x - dotR, y: p.y - dotR, width: dotR * 2, height: dotR * 2)
            ctx.setFillColor(node.color.nsColor.cgColor)
            ctx.fillEllipse(in: dot)
            ctx.setStrokeColor(i == 0 ? NSColor.controlAccentColor.cgColor : NSColor.white.cgColor)
            ctx.setLineWidth(i == 0 ? 3 : 2)
            ctx.strokeEllipse(in: dot)
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.45).cgColor)
            ctx.setLineWidth(0.6)
            ctx.strokeEllipse(in: dot)
            // 序号
            let num = "\(i + 1)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 9),
                .foregroundColor: node.color.contrastNSColor
            ]
            let ts = num.size(withAttributes: attrs)
            num.draw(at: CGPoint(x: p.x - ts.width / 2, y: p.y - ts.height / 2), withAttributes: attrs)
        }

        // 中心当前色
        let centerR = g.inner * 0.72
        let centerRect = CGRect(x: cx - centerR, y: cy - centerR, width: centerR * 2, height: centerR * 2)
        ctx.setFillColor(base.nsColor.cgColor)
        ctx.fillEllipse(in: centerRect)
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(3)
        ctx.strokeEllipse(in: centerRect)
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.4).cgColor)
        ctx.setLineWidth(0.8)
        ctx.strokeEllipse(in: centerRect)
    }

    private func nodeIndex(at event: NSEvent) -> (index: Int, dist: CGFloat)? {
        let p = convert(event.locationInWindow, from: nil)
        let g = geometry
        var best: (index: Int, dist: CGFloat)?
        for (i, node) in nodes.enumerated() {
            let np = nodePoint(i, angle: node.angle, g: g)
            let d = hypot(p.x - np.x, p.y - np.y)
            if best == nil || d < best!.dist { best = (i, d) }
        }
        return best
    }

    override func mouseDown(with event: NSEvent) {
        guard let hit = nodeIndex(at: event), hit.dist < 18 else { return }
        // 所有方案下任意序号都可拖动；点按仍只选中取色
        dragIndex = hit.index
        dragMoved = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let i = dragIndex else { return }
        let colors = displayColors ?? (scheme == .custom ? customColors : ColorHarmony.colors(for: base, scheme: scheme))
        guard i < colors.count else { return }
        let p = convert(event.locationInWindow, from: nil)
        let g = geometry
        let cx = g.rect.midX, cy = g.rect.midY
        var a = atan2(p.y - cy, p.x - cx) * 180 / Double.pi
        if a < 0 { a += 360 }

        dragMoved = true
        let src = colors[i]
        if scheme == .custom {
            // 自由配色：拖动哪个就改哪个
            let hsv = src.hsv
            onNodeDrag?(i, ColorModel(hsv: HSV(h: a, s: hsv.s, v: hsv.v), alpha: src.alpha))
            return
        }

        // 预设方案：整套配色一起旋转，保持方案内角度关系（如互补恒为 180°）。
        // 用被拖节点的实际角度算旋转量，即使它此前被单独调过也能停到指针处。
        var delta = (a - src.hsv.h).truncatingRemainder(dividingBy: 360)
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        var baseHue = (base.hsv.h + delta).truncatingRemainder(dividingBy: 360)
        if baseHue < 0 { baseHue += 360 }
        let bhsv = base.hsv
        let newBase = ColorModel(hsv: HSV(h: baseHue, s: bhsv.s, v: bhsv.v), alpha: base.alpha)
        onBaseChange?(i, newBase)
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            dragIndex = nil
            dragMoved = false
        }
        guard let i = dragIndex, !dragMoved else { return }
        // 点按只选中该节点并取色，不改动配色本身；节点颜色由外部决定
        let colors = displayColors ?? customColors
        guard i < colors.count else { return }
        onPick?(i, colors[i])
    }
}

// MARK: - 色环配色色块行

final class HarmonySwatchNSView: NSView {
    var colors: [ColorModel] = [] { didSet { needsDisplay = true } }
    /// 当前色精确匹配到的节点序号；nil 表示不匹配，不高亮任何节点
    var activeIndex: Int? { didSet { needsDisplay = true } }
    var onPick: ((Int, ColorModel) -> Void)?
    var onFavorite: ((ColorModel) -> Void)?

    private let cellH: CGFloat = 34
    private let gap: CGFloat = 4

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        guard !colors.isEmpty else { return }
        let cw = (bounds.width - gap * CGFloat(colors.count - 1)) / CGFloat(colors.count)
        for (i, color) in colors.enumerated() {
            let rect = CGRect(x: CGFloat(i) * (cw + gap), y: 0, width: cw, height: cellH)
            ctx.saveGState()
            ctx.addPath(colorlabRoundedPath(rect, radius: 5))
            ctx.clip()
            colorlabCheckerboard(ctx, rect, cell: 6)
            ctx.setFillColor(color.nsColor.cgColor)
            ctx.fill(rect)
            ctx.restoreGState()
            let isActive = activeIndex == i
            ctx.setStrokeColor(isActive
                ? NSColor.controlAccentColor.cgColor
                : NSColor.secondaryLabelColor.withAlphaComponent(0.4).cgColor)
            ctx.setLineWidth(isActive ? 2.2 : 0.5)
            ctx.addPath(colorlabRoundedPath(rect, radius: 5))
            ctx.strokePath()
            // 序号与色号
            let label = "\(i + 1)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 10),
                .foregroundColor: color.contrastNSColor
            ]
            let sz = label.size(withAttributes: attrs)
            label.draw(at: CGPoint(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2),
                       withAttributes: attrs)
        }
    }

    private func index(at event: NSEvent) -> Int? {
        guard !colors.isEmpty else { return nil }
        let p = convert(event.locationInWindow, from: nil)
        guard p.y >= 0, p.y <= cellH else { return nil }
        let cw = (bounds.width - gap * CGFloat(colors.count - 1)) / CGFloat(colors.count)
        let i = Int(p.x / (cw + gap))
        return (i >= 0 && i < colors.count) ? i : nil
    }

    override func mouseDown(with event: NSEvent) {
        guard let i = index(at: event) else { return }
        activeIndex = i
        onPick?(i, colors[i])
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let i = index(at: event) else { return }
        let menu = NSMenu()
        let fav = NSMenuItem(title: "收藏此色", action: #selector(favorite(_:)), keyEquivalent: "")
        fav.target = self
        fav.tag = i
        menu.addItem(fav)
        let all = NSMenuItem(title: "收藏全部 \(colors.count) 色", action: #selector(favoriteAll(_:)), keyEquivalent: "")
        all.target = self
        menu.addItem(all)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "取消", action: nil, keyEquivalent: ""))
        let p = convert(event.locationInWindow, from: nil)
        menu.popUp(positioning: nil, at: p, in: self)
    }

    @objc private func favorite(_ item: NSMenuItem) {
        guard item.tag >= 0, item.tag < colors.count else { return }
        onFavorite?(colors[item.tag])
    }

    @objc private func favoriteAll(_ item: NSMenuItem) {
        for color in colors { onFavorite?(color) }
    }
}
