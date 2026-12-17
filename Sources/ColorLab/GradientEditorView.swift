import SwiftUI
import AppKit

/// 多色标渐变编辑器：色标可增删改拖拽，支持线性/径向与多种插值空间
struct GradientEditorView: View {
    @Binding var stops: [GradientStop]
    @Binding var current: ColorModel
    @State private var selectedID: UUID?
    @State private var angle: Double = 135
    @State private var interpolation: InterpolationSpace = .oklab
    @State private var kind: GradientKind = .linear
    @State private var copied = false
    @State private var stopHex = ""

    private var selectedStop: GradientStop? {
        stops.first { $0.id == selectedID }
    }

    private var sortedStops: [GradientStop] {
        stops.sorted { $0.position < $1.position }
    }

    private var gradient: Gradient {
        Gradient(stops: sortedStops.map {
            Gradient.Stop(color: $0.color.swiftColor, location: $0.position)
        })
    }

    private var startPoint: UnitPoint {
        let rad = angle * Double.pi / 180
        return UnitPoint(x: 0.5 - cos(rad) / 2, y: 0.5 - sin(rad) / 2)
    }

    private var endPoint: UnitPoint {
        let rad = angle * Double.pi / 180
        return UnitPoint(x: 0.5 + cos(rad) / 2, y: 0.5 + sin(rad) / 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("渐变").font(.headline)
                Spacer()
                Picker("", selection: $kind) {
                    ForEach(GradientKind.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 96)

                Button {
                    addStop(at: 0.5)
                } label: {
                    Image(systemName: "plus").frame(width: 18)
                }
                .disabled(stops.count >= 8)
                .help("添加色标（最多 8 个）")

                Button {
                    removeSelected()
                } label: {
                    Image(systemName: "minus").frame(width: 18)
                }
                .disabled(selectedStop == nil || stops.count <= 2)
                .help("删除选中色标（至少保留 2 个）")
            }
            .buttonStyle(.borderless)

            ZStack {
                CheckerboardView()
                if kind == .linear {
                    LinearGradient(gradient: gradient, startPoint: startPoint, endPoint: endPoint)
                } else {
                    RadialGradient(gradient: gradient, center: .center, startRadius: 0, endRadius: 170)
                }
            }
            .frame(height: 28)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(.separator, lineWidth: 0.5))

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color(nsColor: .controlBackgroundColor))
                    CheckerboardView()
                        .clipShape(RoundedRectangle(cornerRadius: 5))

                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            addStop(at: Double(location.x / max(geo.size.width, 1)))
                        }

                    ForEach(stops) { stop in
                        Circle()
                            .fill(stop.color.swiftColor)
                            .frame(width: 16, height: 16)
                            .overlay(
                                Circle().stroke(
                                    stop.id == selectedID ? Color.accentColor : Color.primary.opacity(0.55),
                                    lineWidth: stop.id == selectedID ? 2.5 : 1
                                )
                            )
                            .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
                            .offset(x: stop.position * Double(max(geo.size.width - 16, 1)) - 8)
                            .gesture(
                                DragGesture(minimumDistance: 0).onChanged { value in
                                    selectedID = stop.id
                                    let p = (Double(value.location.x) - 8) / Double(max(geo.size.width - 16, 1))
                                    updateStop(id: stop.id) { $0.position = min(max(p, 0), 1) }
                                }
                            )
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(.separator, lineWidth: 0.5))
            }
            .frame(height: 26)

            HStack(spacing: 8) {
                Text("角度").font(.caption).foregroundStyle(.secondary).frame(width: 30)
                Slider(value: $angle, in: 0...360, step: 1)
                Text("\(Int(angle))°").font(.caption).monospacedDigit().frame(width: 34, alignment: .trailing)
            }
            .disabled(kind == .radial)

            HStack(spacing: 8) {
                Text("插值").font(.caption).foregroundStyle(.secondary).frame(width: 30)
                Picker("", selection: $interpolation) {
                    ForEach(InterpolationSpace.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            if let selected = selectedStop {
                HStack(spacing: 8) {
                    Text("选中色标").font(.caption).foregroundStyle(.secondary)
                    ZStack {
                        CheckerboardView()
                        selected.color.swiftColor
                    }
                    .frame(width: 20, height: 20)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    HexField(text: $stopHex)
                    Text(String(format: "%.0f%%", selected.position * 100))
                        .font(.caption).monospacedDigit()
                    Slider(value: Binding(
                        get: { selected.position },
                        set: { new in updateStop(id: selected.id) { $0.position = new } }
                    ), in: 0...1)
                    .frame(width: 90)
                }
                .onAppear { stopHex = selected.color.hex }
                .onChange(of: selected.id) { _, _ in stopHex = selected.color.hex }
                .onChange(of: stopHex) { _, new in
                    if let model = ColorModel(hex: new) {
                        updateStop(id: selected.id) { $0.color = model }
                    }
                }
            }

            HStack {
                Text("CSS: " + GradientEngine.css(stops: stops, angle: angle, kind: kind, space: interpolation))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                Button {
                    let css = GradientEngine.css(stops: stops, angle: angle, kind: kind, space: interpolation)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(css, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                } label: {
                    Label(copied ? "已复制" : "复制",
                          systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }
        }
        .onAppear {
            if selectedID == nil {
                selectedID = stops.first?.id
                stopHex = stops.first?.color.hex ?? ""
            }
        }
        .onChange(of: current) { _, new in
            // 色轮 / RGB 滑块 / 吸管取到的当前色回填到选中色标
            guard let id = selectedID else { return }
            updateStop(id: id) { $0.color = new }
        }
    }

    private func updateStop(id: UUID, _ transform: (inout GradientStop) -> Void) {
        guard let index = stops.firstIndex(where: { $0.id == id }) else { return }
        transform(&stops[index])
    }

    private func addStop(at position: Double) {
        guard stops.count < 8 else { return }
        let p = min(max(position, 0), 1)
        let color = GradientEngine.color(at: p, stops: stops, space: interpolation)
        let stop = GradientStop(position: p, color: color)
        stops.append(stop)
        selectedID = stop.id
        stopHex = color.hex
    }

    private func removeSelected() {
        guard let id = selectedID, stops.count > 2,
              let index = stops.firstIndex(where: { $0.id == id }) else { return }
        stops.remove(at: index)
        selectedID = stops.first?.id
        if let color = selectedStop?.color { stopHex = color.hex }
    }
}
