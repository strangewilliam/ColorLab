import SwiftUI
import AppKit

enum ColorMode: String, CaseIterable, Identifiable {
    case wheel
    case sliders
    case gamut

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .wheel: return "circle"
        case .sliders: return "slider.horizontal.3"
        case .gamut: return "chart.xyaxis.line"
        }
    }

    var title: String {
        switch self {
        case .wheel: return "色轮"
        case .sliders: return "滑块"
        case .gamut: return "色度图"
        }
    }
}

struct ContentView: View {
    @State private var current: ColorModel = ColorModel(hex: "#156082")!
    @State private var stops: [GradientStop] = [
        GradientStop(position: 0, color: ColorModel(hex: "#156082")!),
        GradientStop(position: 0.55, color: ColorModel(hex: "#2A9D8F")!),
        GradientStop(position: 1, color: ColorModel(hex: "#F4A261")!)
    ]
    @State private var favorites: [ColorModel] = ColorModel.presets
    @State private var mode: ColorMode = .wheel
    @State private var hexText = "#156082"
    @State private var hexInvalid = false
    @State private var showGamutSheet = false
    @State private var sampler = ScreenSampler()

    private let initialColor = ColorModel(hex: "#156082")!

    var body: some View {
        VStack(spacing: 12) {
            toolbar

            HStack(spacing: 8) {
                Text("十六进制")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HexField(text: $hexText, isInvalid: hexInvalid)
                Spacer()
                Text("RGBA")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Group {
                switch mode {
                case .wheel:
                    WheelView(color: $current)
                case .sliders:
                    RGBSlidersView(color: $current)
                case .gamut:
                    GamutDiagramView(color: $current, diagramSize: 258)
                }
            }
            .frame(height: mode == .gamut ? 420 : 262)

            opacitySection

            Divider()

            GradientEditorView(stops: $stops, current: $current)

            Divider()

            SwatchGridView(current: $current, favorites: $favorites)

            metrics

            HStack(spacing: 10) {
                Spacer()
                Button("取消") { reset() }
                    .keyboardShortcut(.cancelAction)
                Button("好") { closeWindow() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(14)
        .frame(width: 440)
        .sheet(isPresented: $showGamutSheet) {
            VStack(spacing: 8) {
                Text("CIE 1931 色度图").font(.headline)
                GamutDiagramView(color: $current, diagramSize: 360)
            }
            .padding(16)
            .frame(width: 430, height: 630)
        }
        .onAppear {
            sampler.onSample = { nsColor in
                guard let srgb = nsColor.usingColorSpace(.sRGB) else { return }
                apply(ColorModel(
                    red: Double(srgb.redComponent),
                    green: Double(srgb.greenComponent),
                    blue: Double(srgb.blueComponent),
                    alpha: Double(srgb.alphaComponent)
                ))
            }
        }
        .onChange(of: hexText) { _, newValue in
            if let model = ColorModel(hex: newValue) {
                apply(model)
                hexInvalid = false
            } else {
                hexInvalid = true
            }
        }
        .onChange(of: current) { _, newValue in
            hexText = newValue.hex
            hexInvalid = false
        }
    }

    // MARK: - 子视图

    private var toolbar: some View {
        HStack {
            Picker("", selection: $mode) {
                ForEach(ColorMode.allCases) { mode in
                    Image(systemName: mode.icon)
                        .help(mode.title)
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 190)

            Spacer()

            if mode == .gamut {
                Button {
                    showGamutSheet = true
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
                .help("放大色度图")
                .buttonStyle(.borderless)
            }

            EyedropperButton { sampler.sample() }
        }
    }

    private var opacitySection: some View {
        VStack(spacing: 4) {
            HStack {
                Text("不透明度")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int((current.alpha * 100).rounded()))%")
                    .font(.caption)
                    .monospacedDigit()
            }
            OpacitySlider(
                value: Binding(
                    get: { current.alpha },
                    set: { current.alpha = $0 }
                ),
                color: current
            )
        }
    }

    private var metrics: some View {
        Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 2) {
            GridRow {
                Text("RGB").font(.caption2).foregroundStyle(.secondary)
                Text(current.rgbText).font(.caption2).monospacedDigit()
                Text("HSB").font(.caption2).foregroundStyle(.secondary)
                Text(current.hsbText).font(.caption2).monospacedDigit()
            }
            GridRow {
                Text("Lab").font(.caption2).foregroundStyle(.secondary)
                Text(current.labText).font(.caption2).monospacedDigit()
                Text("OKLCH").font(.caption2).foregroundStyle(.secondary)
                Text(current.oklchText).font(.caption2).monospacedDigit()
            }
            GridRow {
                Text("xy").font(.caption2).foregroundStyle(.secondary)
                Text(current.xyText).font(.caption2).monospacedDigit()
                Text("Hex").font(.caption2).foregroundStyle(.secondary)
                Text(current.hex).font(.caption2).monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 动作

    private func apply(_ model: ColorModel) {
        current = model
    }

    private func reset() {
        current = initialColor
        stops = [
            GradientStop(position: 0, color: initialColor),
            GradientStop(position: 0.55, color: ColorModel(hex: "#2A9D8F")!),
            GradientStop(position: 1, color: ColorModel(hex: "#F4A261")!)
        ]
        closeWindow()
    }

    private func closeWindow() {
        NSApplication.shared.keyWindow?.close()
    }
}
