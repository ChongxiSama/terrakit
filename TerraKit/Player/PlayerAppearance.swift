import Foundation
import SwiftUI

private extension Data {
    var playerColor: Color {
        guard count >= 3 else { return .clear }
        return Color(red: Double(self[0]) / 255, green: Double(self[1]) / 255, blue: Double(self[2]) / 255)
    }
}

struct PlayerAppearancePanel: View {
    @Binding var save: PlayerSave
    var fillHeight = false
    private let colors = ["头发", "皮肤", "眼睛", "上衣", "内衬", "裤子", "鞋子"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("外观与配色")
                .font(.headline)
            VStack(spacing: 16) {
                HStack(spacing: 18) {
                    PlayerPortrait(save: save, scale: 2.2)
                        .animation(.spring(duration: 0.28, bounce: 0.25), value: save.hair)
                        .animation(.spring(duration: 0.28, bounce: 0.25), value: save.skin)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("发型")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("#\(save.hair + 1)")
                                .monospacedDigit()
                                .contentTransition(.numericText())
                            Stepper("发型", value: $save.hair, in: 0...(save.version < 315 ? 164 : 227))
                                .labelsHidden()
                        }
                        HStack {
                            Text("染发剂")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(save.hairDye)")
                                .monospacedDigit()
                                .contentTransition(.numericText())
                            Stepper("染发剂", value: $save.hairDye, in: 0...255)
                                .labelsHidden()
                        }
                        HStack {
                            Text("体型")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Picker("体型与服装", selection: $save.skin) {
                                ForEach(0..<10, id: \.self) { id in
                                    let male = id < 4 || id == 8
                                    let style = id < 8 ? id % 4 + 1 : 5
                                    Text("\(male ? "男" : "女") · 款式 \(style)").tag(id)
                                }
                            }
                            .labelsHidden()
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                Divider()
                colorGrid
                Text("装备使用物品图标示意，暂不显示染料特效与第 135 号起的发型。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if fillHeight {
                    Spacer(minLength: 0)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .top)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .top)
    }

    private var colorGrid: some View {
        ViewThatFits(in: .horizontal) {
            VStack(spacing: 10) {
                colorRow(0..<3)
                colorRow(3..<7)
            }
            VStack(spacing: 10) {
                colorRow(0..<3)
                colorRow(3..<5)
                colorRow(5..<7)
            }
        }
    }

    private func colorRow(_ indices: Range<Int>) -> some View {
        HStack(spacing: 10) {
            ForEach(indices, id: \.self) { index in
                colorCell(index)
            }
        }
    }

    private func colorCell(_ index: Int) -> some View {
        ColorPicker(selection: color(index), supportsOpacity: false) {
            Text(colors[index])
                .font(.subheadline)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func color(_ index: Int) -> Binding<Color> {
        Binding(get: { save.colors[index].playerColor }, set: { color in
            let rgb = color.resolve(in: EnvironmentValues())
            save.colors[index] = Data([rgb.red, rgb.green, rgb.blue].map {
                UInt8((min(1, max(0, $0)) * 255).rounded())
            })
        })
    }
}

struct PlayerPortrait: View {
    let save: PlayerSave
    var scale: CGFloat = 2
    var showBackground = true
    var page: Int? = nil
    private static let atlas: CGImage? = {
        guard let url = Bundle.main.url(forResource: "Terra-visual", withExtension: "png") else { return nil }
        return UIImage(contentsOfFile: url.path)?.cgImage
    }()
    private static let cropCache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 256
        return cache
    }()

    private static func croppedSprite(x: Int, y: Int, height: Int) -> CGImage? {
        let key = "\(x)_\(y)_\(height)" as NSString
        if let cached = cropCache.object(forKey: key) {
            return cached
        }
        guard let cropped = atlas?.cropping(to: CGRect(x: x, y: y, width: 40, height: height)) else {
            return nil
        }
        cropCache.setObject(cropped, forKey: key)
        return cropped
    }

    var body: some View {
        let male = save.skin < 4 || save.skin == 8
        let layers = [2, 0, 1] + (male ? [3, 4, 5, 6, 7] : [12, 8, 9, 10, 11])
        let colors: [Color] = [.white] + [1, 2, 1, 3, 4, 5, 6].map { save.colors[$0].playerColor }
        let width = 40 * scale
        let height = 56 * scale
        ZStack(alignment: .top) {
            ForEach(layers.indices, id: \.self) { index in
                sprite(x: 40 * layers[index], y: 0, height: 56, color: colors[index])
            }
            if (0..<134).contains(save.hair) {
                sprite(x: save.hair % 16 * 40, y: 56 + save.hair / 16 * 40, height: 40, color: save.colors[0].playerColor)
            }
            ForEach(0..<3, id: \.self) { slot in
                if let item = save.visibleItem(slot: slot, page: page ?? save.active) {
                    ItemIcon(id: item.id)
                        .frame(width: (slot == 2 ? 20 : 26) * scale, height: (slot == 0 ? 24 : 22) * scale)
                        .offset(x: -scale, y: CGFloat([3, 20, 33][slot]) * scale)
                }
            }
        }
        .frame(width: width, height: height)
        .padding(showBackground ? 6 : 0)
        .background {
            if showBackground {
                RoundedRectangle(cornerRadius: max(10, 7 * scale), style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: max(10, 7 * scale), style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
            }
        }
        .accessibilityLabel("人物外观预览")
    }

    @ViewBuilder private func sprite(x: Int, y: Int, height: Int, color: Color) -> some View {
        if let image = Self.croppedSprite(x: x, y: y, height: height) {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.none)
                .colorMultiply(color)
                .frame(width: 40 * scale, height: CGFloat(height) * scale)
        }
    }
}
