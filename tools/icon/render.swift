// Draws the app icon with SwiftUI. IconA is the one in use (a 栞 paper bookmark with a red cord);
// IconB and IconC are the alternatives that were considered.
//   cd <scratch dir> && swift /path/to/tools/icon/render.swift
// writes A.png, B.png, C.png and preview.png into the current directory. The icon in the asset
// catalog must have no alpha channel: convert A.png to RGB before copying it to AppIcon.png.

import SwiftUI
import AppKit

extension Color {
    init(_ hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

let S: CGFloat = 1024
func mincho(_ size: CGFloat, bold: Bool = true) -> Font { .custom(bold ? "HiraMinProN-W6" : "HiraMinProN-W3", size: size) }

// A: washi bookmark with a red cord on indigo
struct IconA: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(0x2A4A78), Color(0x142540)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color.white.opacity(0.14), .clear], center: UnitPoint(x: 0.3, y: 0.15), startRadius: 0, endRadius: 600)
            RoundedRectangle(cornerRadius: 40, style: .continuous)
                .fill(LinearGradient(colors: [Color(0xFBF5EA), Color(0xEDE2CF)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 340, height: 690)
                .shadow(color: .black.opacity(0.35), radius: 30, y: 18)
                .position(x: 512, y: 560)
            Circle().fill(Color(0x1B2F50)).frame(width: 34, height: 34).position(x: 512, y: 270)
            // cord behind the card's top, looping out of the hole
            Path { p in
                p.move(to: CGPoint(x: 512, y: 262))
                p.addCurve(to: CGPoint(x: 640, y: 96), control1: CGPoint(x: 500, y: 150), control2: CGPoint(x: 560, y: 80))
                p.addCurve(to: CGPoint(x: 706, y: 230), control1: CGPoint(x: 700, y: 110), control2: CGPoint(x: 720, y: 170))
            }
            .stroke(Color(0xD0473A), style: StrokeStyle(lineWidth: 16, lineCap: .round))
            // tassel
            ForEach(0..<5) { i in
                Capsule().fill(Color(0xC23B30))
                    .frame(width: 9, height: 120)
                    .rotationEffect(.degrees(Double(i - 2) * 4))
                    .position(x: 706 + CGFloat(i - 2) * 7, y: 296)
            }
            Capsule().fill(Color(0xA82F26)).frame(width: 40, height: 22).position(x: 706, y: 236)
            Text("栞").font(mincho(290)).foregroundStyle(Color(0x1E1E28)).position(x: 512, y: 540)
            RoundedRectangle(cornerRadius: 8).fill(Color(0xC8372D)).frame(width: 56, height: 56)
                .overlay { Text("し").font(mincho(40)).foregroundStyle(.white) }
                .position(x: 512, y: 790)
        }
        .frame(width: S, height: S)
    }
}

// B: dusk sky over a mountain, white 栞
struct IconB: View {
    var body: some View {
        ZStack {
            LinearGradient(stops: [
                .init(color: Color(0x23355E), location: 0),
                .init(color: Color(0x6B5A8A), location: 0.45),
                .init(color: Color(0xD98A87), location: 0.75),
                .init(color: Color(0xF3BE93), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            // mountain
            Path { p in
                p.move(to: CGPoint(x: -20, y: 1044))
                p.addLine(to: CGPoint(x: -20, y: 930))
                p.addCurve(to: CGPoint(x: 440, y: 700), control1: CGPoint(x: 200, y: 880), control2: CGPoint(x: 360, y: 780))
                p.addLine(to: CGPoint(x: 584, y: 700))
                p.addCurve(to: CGPoint(x: 1044, y: 930), control1: CGPoint(x: 664, y: 780), control2: CGPoint(x: 824, y: 880))
                p.addLine(to: CGPoint(x: 1044, y: 1044))
            }
            .fill(LinearGradient(colors: [Color(0x2B3358), Color(0x1A1F3A)], startPoint: .top, endPoint: .bottom))
            // snow cap
            Path { p in
                p.move(to: CGPoint(x: 440, y: 700))
                p.addLine(to: CGPoint(x: 584, y: 700))
                p.addCurve(to: CGPoint(x: 640, y: 748), control1: CGPoint(x: 605, y: 720), control2: CGPoint(x: 622, y: 734))
                p.addLine(to: CGPoint(x: 600, y: 742))
                p.addLine(to: CGPoint(x: 570, y: 768))
                p.addLine(to: CGPoint(x: 530, y: 740))
                p.addLine(to: CGPoint(x: 492, y: 770))
                p.addLine(to: CGPoint(x: 455, y: 742))
                p.addLine(to: CGPoint(x: 384, y: 748))
                p.addCurve(to: CGPoint(x: 440, y: 700), control1: CGPoint(x: 402, y: 734), control2: CGPoint(x: 419, y: 720))
            }
            .fill(Color.white.opacity(0.92))
            Text("栞").font(mincho(470)).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 20, y: 8)
                .position(x: 512, y: 400)
        }
        .frame(width: S, height: S)
    }
}

// C: red ribbon bookmark on washi paper
struct Ribbon: Shape {
    var notch: CGFloat
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY - notch))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

struct IconC: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(0xF7F1E6), Color(0xE9DFCD)], startPoint: .top, endPoint: .bottom)
            Ribbon(notch: 100)
                .fill(LinearGradient(colors: [Color(0xD8483B), Color(0xB52F25)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 260, height: 800)
                .shadow(color: Color(0x6B2A1E).opacity(0.3), radius: 24, x: 10, y: 14)
                .position(x: 512, y: 400)
            Text("栞").font(mincho(210)).foregroundStyle(Color(0xFFF7EE))
                .position(x: 512, y: 470)
        }
        .frame(width: S, height: S)
    }
}

@MainActor func save<V: View>(_ v: V, _ name: String) {
    let r = ImageRenderer(content: v)
    r.scale = 1
    guard let cg = r.cgImage else { print("fail", name); return }
    let rep = NSBitmapImageRep(cgImage: cg)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: name))
    print("wrote", name)
}

struct Preview: View {
    var body: some View {
        HStack(spacing: 60) {
            ForEach(Array(["A", "B", "C"].enumerated()), id: \.offset) { i, n in
                VStack(spacing: 20) {
                    Group {
                        if i == 0 { IconA() } else if i == 1 { IconB() } else { IconC() }
                    }
                    .scaleEffect(300 / S)
                    .frame(width: 300, height: 300)
                    .clipShape(.rect(cornerRadius: 300 * 0.2237, style: .continuous))
                    Text(n).font(.system(size: 40, weight: .bold))
                }
            }
        }
        .padding(50)
        .background(Color(0xE8E8ED))
    }
}

MainActor.assumeIsolated {
    save(IconA(), "A.png")
    save(IconB(), "B.png")
    save(IconC(), "C.png")
    save(Preview(), "preview.png")
}
