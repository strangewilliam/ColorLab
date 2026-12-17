import SwiftUI
import AppKit

/// 棋盘格透明背景
struct CheckerboardView: View {
    private let cell: CGFloat = 7
    var body: some View {
        Canvas { context, size in
            var row = 0
            var y: CGFloat = 0
            while y < size.height {
                var col = 0
                var x: CGFloat = 0
                while x < size.width {
                    let rect = CGRect(x: x, y: y, width: cell, height: cell)
                    let color: Color = (row + col) % 2 == 0 ? .gray.opacity(0.32) : .white
                    context.fill(Path(rect), with: .color(color))
                    x += cell
                    col += 1
                }
                y += cell
                row += 1
            }
        }
    }
}

/// macOS 风格不透明度滑块（棋盘格 + 渐变 + 圆形滑块）
struct OpacitySlider: View {
    @Binding var value: Double
    var color: ColorModel

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                CheckerboardView()
                LinearGradient(
                    colors: [color.swiftColor.opacity(0), color.swiftColor],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                Circle()
                    .fill(.white)
                    .frame(width: 16, height: 16)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .offset(x: geo.size.width * value - 8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(.separator, lineWidth: 0.5))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { g in
                    value = min(max(g.location.x / max(geo.size.width, 1), 0), 1)
                }
            )
        }
        .frame(height: 20)
    }
}

/// 可编辑整数输入框，非法输入时回退
struct NumberField: View {
    let value: Int
    let range: ClosedRange<Int>
    let onCommit: (Int) -> Void
    @State private var text: String

    init(value: Int, range: ClosedRange<Int>, onCommit: @escaping (Int) -> Void) {
        self.value = value
        self.range = range
        self.onCommit = onCommit
        _text = State(initialValue: String(value))
    }

    var body: some View {
        TextField("", text: $text)
            .textFieldStyle(.roundedBorder)
            .frame(width: 46)
            .multilineTextAlignment(.center)
            .onChange(of: value) { _, newValue in text = String(newValue) }
            .onSubmit { commit() }
    }

    private func commit() {
        if let n = Int(text), range.contains(n) {
            onCommit(n)
        } else {
            text = String(value)
        }
    }
}

/// 屏幕吸管：封装 NSColorSampler（macOS 10.15+），取消时回调不会触发
final class ScreenSampler: NSObject {
    var onSample: ((NSColor) -> Void)?
    private var sampler: NSColorSampler?

    func sample() {
        let s = NSColorSampler()
        sampler = s
        s.show(selectionHandler: { [weak self] color in
            guard let color else { return }
            DispatchQueue.main.async { self?.onSample?(color) }
        })
    }
}

/// Hex 输入框，非法输入时红框提示
struct HexField: View {
    @Binding var text: String
    var isInvalid: Bool = false

    var body: some View {
        TextField("#156082", text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 12, design: .monospaced))
            .padding(.horizontal, 8)
            .frame(width: 92, height: 24)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(isInvalid ? Color.red : Color.secondary.opacity(0.4),
                            lineWidth: isInvalid ? 1.5 : 0.5)
            )
    }
}

/// 吸管按钮
struct EyedropperButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "eyedropper")
                .font(.system(size: 15, weight: .medium))
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("从屏幕吸取颜色")
    }
}
