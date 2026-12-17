import SwiftUI

/// 底部收藏色板：第一格常驻当前色，其余为预设与用户收藏
struct SwatchGridView: View {
    @Binding var current: ColorModel
    @Binding var favorites: [ColorModel]

    private var items: [ColorModel] { [current] + favorites }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("色板").font(.headline)
                Spacer()
                Button {
                    guard !favorites.contains(current) else { return }
                    favorites.insert(current, at: 0)
                    if favorites.count > 24 { favorites.removeLast() }
                } label: {
                    Label("收藏当前色", systemImage: "plus")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }

            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(20), spacing: 4), count: 12),
                spacing: 4
            ) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    ZStack {
                        CheckerboardView()
                        item.swiftColor
                    }
                    .frame(width: 20, height: 20)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(index == 0 ? Color.accentColor : Color.secondary.opacity(0.35),
                                    lineWidth: index == 0 ? 1.6 : 0.5)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { current = item }
                    .help(index == 0 ? "当前色 \(item.hex)" : "应用 \(item.hex)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
