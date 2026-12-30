import SwiftUI

struct Landscape: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.45)) { timeline in
            let tick = reduceMotion ? 0 : Int(timeline.date.timeIntervalSinceReferenceDate / 0.45)
            Canvas { context, size in
                let unit = size.width / 144
                func paint(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ rgb: Int, alpha: Double = 1) {
                    let rect = CGRect(
                        x: CGFloat(x) * unit,
                        y: CGFloat(y) * unit,
                        width: CGFloat(w) * unit,
                        height: CGFloat(h) * unit
                    )
                    context.fill(
                        Path(rect.integral),
                        with: .color(
                            Color(
                                red: Double(rgb >> 16) / 255,
                                green: Double((rgb >> 8) & 255) / 255,
                                blue: Double(rgb & 255) / 255
                            ).opacity(alpha)
                        )
                    )
                }
                for (i, sky) in [0x36446d, 0x535883, 0x76668e, 0xb77f94, 0xe59a87, 0xffbd84, 0xffdb96].enumerated() {
                    paint(0, i * 6, 144, 6, sky)
                }
                for i in 0..<20 {
                    let twinkle = ((tick + i * 3) % 7 == 0) ? 0.45 : 1.0
                    paint((i * 47) % 144, (i * 13) % 17, 1, 1, 0xffedc4, alpha: twinkle)
                }
                for y in -9...9 {
                    let width = Int(sqrt(Double(90 - y * y)))
                    paint(97 - width, 28 + y, width * 2, 1, 0xffedb4)
                }
                for x in 0..<144 {
                    let y = 32 + Int(5 * sin(Double(x) / 12) + 3 * cos(Double(x) / 5))
                    paint(x, y, 1, 68 - y, 0x806082)
                    let slope = 39 + Int(5 * cos(Double(x) / 15) + 2 * sin(Double(x) / 6))
                    paint(x, slope, 1, 68 - slope, 0x4a496c)
                }
                paint(0, 45, 144, 24, 0x49718a)
                for i in 0..<30 {
                    let shimmer = ((tick + i) % 5 == 0) ? 1 : 0
                    paint(84 + (i * 11) % 22 + shimmer, 45 + i % 16, 2 + i % 8, 1, 0xffbc89)
                }
                for i in 0..<2 {
                    let shade = i == 0 ? 0x26465b : 0x112f39
                    for x in stride(from: 0, to: 144, by: 3) {
                        let distance = abs(x - 86)
                        let y = 63 + i * 5 - distance / 4 + Int(2 * sin(Double(x) / 7))
                        paint(x, y, 3, max(1, 70 - y), shade)
                        if distance > 19 {
                            let height = 5 + ((x * 7 + i * 11) % 17) + distance / 10
                            paint(x, y - height, 1, height, shade)
                            for row in 0..<(height - 2) {
                                let width = max(0, row / 4 - row % 5 / 2)
                                paint(x - width, y - height + row, 2 * width + 1, 1, shade)
                            }
                        }
                    }
                }
                paint(31, 40, 21, 15, 0x2a2838)
                for i in 0..<13 { paint(41 - i, 29 + i, 1 + i * 2, 1, 0x241f34) }
                paint(34, 45, 4, 5, 0xffb74e)
                paint(45, 45, 4, 5, 0xffdb78)
                paint(46, 30, 3, 8, 0x241f34)
                for i in 0..<4 {
                    let phase = (tick + i * 2) % 8
                    let driftX = phase / 2
                    let riseY = phase
                    let alpha = max(0.18, 0.9 - Double(phase) * 0.1)
                    paint(46 + driftX, 27 - riseY, 3 + phase / 3, 1, 0xfac699, alpha: alpha)
                }
                paint(0, 55, 58, 15, 0x112f39)
                paint(32, 54, 24, 1, 0x789458)
            }
        }
    }
}
