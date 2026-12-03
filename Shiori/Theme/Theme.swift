import SwiftUI

/// Backgrounds named after 日本の伝統色 (traditional Japanese colours).
struct Theme: Identifiable, Equatable {
    let id: String
    let name: String
    let reading: String
    let romaji: String
    /// 3×3 mesh, top row → bottom row
    let mesh: [Color]
    /// sand dunes, back → front
    let dunes: [Color]
    let moon: Color
    let accent: Color
    let dark: Bool

    var ink: Color { dark ? .white : Color(white: 0.11) }
    var secondaryInk: Color { ink.opacity(0.55) }
    var card: Color { dark ? Color.white.opacity(0.08) : Color.white.opacity(0.38) }

    static let all: [Theme] = [
        Theme(id: "sakura", name: "桜色", reading: "さくらいろ", romaji: "SAKURA-IRO",
              mesh: [.hex(0xD8D3CE), .hex(0xDCCFCA), .hex(0xD6CDCB),
                     .hex(0xE9BDB6), .hex(0xEBB3AD), .hex(0xE5B8B5),
                     .hex(0xCBC6D4), .hex(0xC7C5D7), .hex(0xCDCAD9)],
              dunes: [.hex(0xD9CBD3), .hex(0xD2D3DE), .hex(0xC9CEDB)],
              moon: .hex(0xF1DCD6), accent: .hex(0xE8613C), dark: false),
        Theme(id: "fuji", name: "藤色", reading: "ふじいろ", romaji: "FUJI-IRO",
              mesh: [.hex(0xDCD8E4), .hex(0xD7D2E2), .hex(0xD9D6E3),
                     .hex(0xBDB3D8), .hex(0xB7ACD6), .hex(0xC0B7DA),
                     .hex(0xE2D6DF), .hex(0xE6D9DE), .hex(0xDED6E2)],
              dunes: [.hex(0xCFC4DD), .hex(0xD9D2E6), .hex(0xE4DCEA)],
              moon: .hex(0xEEE8F4), accent: .hex(0x7D5FC4), dark: false),
        Theme(id: "sora", name: "空色", reading: "そらいろ", romaji: "SORA-IRO",
              mesh: [.hex(0xD5E3EC), .hex(0xCFE0EC), .hex(0xD8E5EC),
                     .hex(0xA4CBE3), .hex(0x9CC6E2), .hex(0xA9CEE4),
                     .hex(0xE6E6DE), .hex(0xEDE8DD), .hex(0xE4E4DE)],
              dunes: [.hex(0xC9DCE8), .hex(0xDCE5EA), .hex(0xEAEBE6)],
              moon: .hex(0xF4F6F4), accent: .hex(0x2F7FC1), dark: false),
        Theme(id: "wakatake", name: "若竹色", reading: "わかたけいろ", romaji: "WAKATAKE-IRO",
              mesh: [.hex(0xDDE5DA), .hex(0xD6E2D5), .hex(0xDDE5D9),
                     .hex(0xA9D2B8), .hex(0x9FCDB1), .hex(0xAFD4BB),
                     .hex(0xE5E6D6), .hex(0xE9E8D5), .hex(0xE1E5D6)],
              dunes: [.hex(0xC7DDCB), .hex(0xD8E4D6), .hex(0xE6EADB)],
              moon: .hex(0xF2F5EC), accent: .hex(0x2E9E6B), dark: false),
        Theme(id: "yamabuki", name: "山吹色", reading: "やまぶきいろ", romaji: "YAMABUKI-IRO",
              mesh: [.hex(0xEDE4D2), .hex(0xEEE1C9), .hex(0xECE4D3),
                     .hex(0xF3CF8A), .hex(0xF2C77A), .hex(0xF1D292),
                     .hex(0xEBD9C8), .hex(0xEFD6C2), .hex(0xE8DACB)],
              dunes: [.hex(0xEBD3AE), .hex(0xEEDFC6), .hex(0xF0E6D6)],
              moon: .hex(0xFBF2DE), accent: .hex(0xD9801A), dark: false),
        Theme(id: "kon", name: "紺色", reading: "こんいろ", romaji: "KON-IRO",
              mesh: [.hex(0x1B2140), .hex(0x1A1F3D), .hex(0x1C2343),
                     .hex(0x283563), .hex(0x2B3A6B), .hex(0x26335F),
                     .hex(0x3B3557), .hex(0x423A5C), .hex(0x363457)],
              dunes: [.hex(0x2A3158), .hex(0x343A63), .hex(0x3E4470)],
              moon: .hex(0xE9E4CF), accent: .hex(0xF2A65A), dark: true),
    ]

    static func with(id: String) -> Theme { all.first { $0.id == id } ?? all[0] }
}

extension Color {
    static func hex(_ v: UInt32) -> Color {
        Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

// MARK: - Background

struct ThemeBackground: View {
    let theme: Theme
    var showDunes = true
    var showMoon = true
    /// Slow drift — only on the home screen; study screens stay static to save battery.
    var animated = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 12, paused: !animated)) { ctx in
            let t = animated ? ctx.date.timeIntervalSinceReferenceDate : 0
            ZStack {
                MeshGradient(width: 3, height: 3, points: points(t), colors: theme.mesh, smoothsColors: true)
                if showMoon {
                    GeometryReader { geo in
                        Circle()
                            .fill(theme.moon.opacity(theme.dark ? 0.9 : 0.55))
                            .frame(width: 120, height: 120)
                            .blur(radius: theme.dark ? 1.5 : 3)
                            .shadow(color: theme.moon.opacity(0.6), radius: 30)
                            .position(x: geo.size.width - 40, y: geo.size.height * 0.19 + sin(t / 9) * 4)
                    }
                }
                if showDunes {
                    GeometryReader { geo in
                        ZStack {
                            ForEach(theme.dunes.indices, id: \.self) { i in
                                Dune(phase: Double(i) * 1.7 + t / 40, amplitude: 0.05 + Double(i) * 0.015,
                                     baseline: 0.50 + Double(i) * 0.13)
                                    .fill(LinearGradient(
                                        colors: [theme.dunes[i].opacity(0.92), theme.dunes[i].opacity(0.75)],
                                        startPoint: .top, endPoint: .bottom))
                                    .shadow(color: .black.opacity(theme.dark ? 0.25 : 0.06), radius: 12, y: -4)
                            }
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    private func points(_ t: Double) -> [SIMD2<Float>] {
        let a = Float(sin(t / 7) * 0.06)
        let b = Float(cos(t / 9) * 0.05)
        return [
            [0, 0], [0.5, 0], [1, 0],
            [0, 0.45 + b], [0.5 + a, 0.42 - b], [1, 0.48 + a],
            [0, 1], [0.5, 1], [1, 1],
        ]
    }
}

/// A soft sand-dune silhouette.
nonisolated struct Dune: Shape {
    var phase: Double
    var amplitude: Double
    var baseline: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to: CGPoint(x: 0, y: h))
        let steps = 48
        for s in 0...steps {
            let x = Double(s) / Double(steps)
            let y = baseline
                + amplitude * sin(x * .pi * 1.3 + phase)
                + amplitude * 0.45 * sin(x * .pi * 3.1 + phase * 1.6)
            p.addLine(to: CGPoint(x: x * w, y: y * h))
        }
        p.addLine(to: CGPoint(x: w, y: h))
        p.closeSubpath()
        return p
    }
}

// MARK: - Fonts

enum KanaFont {
    static func name(_ style: KanaFontStyle, bold: Bool = true) -> String {
        switch style {
        case .mincho: bold ? "HiraMinProN-W6" : "HiraMinProN-W3"
        case .gothic: bold ? "HiraginoSans-W6" : "HiraginoSans-W3"
        case .rounded: "HiraMaruProN-W4"
        }
    }

    static func font(_ style: KanaFontStyle, size: CGFloat, bold: Bool = true) -> Font {
        .custom(name(style, bold: bold), size: size)
    }

    static func mincho(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "HiraMinProN-W6" : "HiraMinProN-W3", size: size)
    }
}

// MARK: - Environment

extension EnvironmentValues {
    @Entry var theme: Theme = Theme.all[0]
}
