import SwiftUI

/// RGB 三通道渐变滑块模式
struct RGBSlidersView: View {
    @Binding var color: ColorModel

    var body: some View {
        VStack(spacing: 12) {
            ChannelRow(label: "红色", channel: 0, color: $color)
            ChannelRow(label: "绿色", channel: 1, color: $color)
            ChannelRow(label: "蓝色", channel: 2, color: $color)
        }
        .padding(.vertical, 6)
    }
}

private struct ChannelRow: View {
    let label: String
    let channel: Int
    @Binding var color: ColorModel

    private var value: Int {
        switch channel {
        case 0: return color.r255
        case 1: return color.g255
        default: return color.b255
        }
    }

    private func model(with channelValue: Double) -> ColorModel {
        switch channel {
        case 0: return ColorModel(red: channelValue, green: color.rgb.g, blue: color.rgb.b, alpha: color.alpha)
        case 1: return ColorModel(red: color.rgb.r, green: channelValue, blue: color.rgb.b, alpha: color.alpha)
        default: return ColorModel(red: color.rgb.r, green: color.rgb.g, blue: channelValue, alpha: color.alpha)
        }
    }

    private var lowColor: Color { model(with: 0).swiftColor }
    private var highColor: Color { model(with: 1).swiftColor }

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .frame(width: 34, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    LinearGradient(
                        colors: [lowColor, highColor],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                    Circle()
                        .fill(.white)
                        .frame(width: 16, height: 16)
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                        .offset(x: geo.size.width * Double(value) / 255 - 8)
                }
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator, lineWidth: 0.5))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { g in
                        let v = min(max(g.location.x / max(geo.size.width, 1), 0), 1)
                        color = model(with: v)
                    }
                )
            }
            .frame(height: 20)

            NumberField(value: value, range: 0...255) { newValue in
                color = model(with: Double(newValue) / 255)
            }
        }
    }
}
