import SwiftUI
import UIKit

/// Colours taken from the current home photo, so every screen's background matches it.
/// A soft 3×3 mesh follows the photo's layout (sky on top, ground below) and the accent is the
/// photo's most vivid hue (a red torii, pink blossoms, blue sky…).
nonisolated struct PhotoPalette: Codable, Equatable, Sendable {
    struct RGB: Codable, Equatable, Sendable {
        var r, g, b: Double
        var color: Color { Color(red: r, green: g, blue: b) }
    }

    /// 9 colours, top row → bottom row
    var mesh: [RGB]
    var accent: RGB
    var dark: Bool

    static let fallbackAccent = RGB(r: 0xE8 / 255, g: 0x61 / 255, b: 0x3C / 255)

    /// Sample the photo on a 12×24 grid (a small thumbnail is plenty).
    static func from(_ image: UIImage) -> PhotoPalette? {
        guard let cg = image.cgImage else { return nil }
        let w = 12, h = 24
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let drawn: Bool = data.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }

        // Row 0 of the buffer is the top of the image.
        func pixel(_ x: Int, _ y: Int) -> (Double, Double, Double) {
            let i = (y * w + x) * 4
            return (Double(data[i]) / 255, Double(data[i + 1]) / 255, Double(data[i + 2]) / 255)
        }
        let pixels = (0..<h).flatMap { y in (0..<w).map { x in pixel(x, y) } }
        let luminance = pixels.reduce(0) { $0 + 0.2126 * $1.0 + 0.7152 * $1.1 + 0.0722 * $1.2 } / Double(pixels.count)
        let dark = luminance < 0.28

        // Mesh: average each third × third of the photo, then soften into a pastel (or a deep tone for night shots).
        var mesh: [RGB] = []
        for row in 0..<3 {
            for col in 0..<3 {
                var sum = (0.0, 0.0, 0.0)
                var n = 0.0
                for y in row * 8..<(row * 8 + 8) {
                    for x in col * 4..<(col * 4 + 4) {
                        let p = pixel(x, y)
                        sum = (sum.0 + p.0, sum.1 + p.1, sum.2 + p.2)
                        n += 1
                    }
                }
                let (hue, sat, _) = hsv(sum.0 / n, sum.1 / n, sum.2 / n)
                let s: Double, v: Double
                if dark {
                    s = min(sat * 0.8, 0.45)
                    v = [0.20, 0.30, 0.24][row]
                } else {
                    // middle row a little stronger, like the hand-made themes
                    s = min(sat * [0.5, 0.75, 0.5][row], [0.16, 0.30, 0.18][row])
                    v = [0.88, 0.92, 0.86][row]
                }
                mesh.append(rgb(hue, s, v))
            }
        }

        // Accent: the hue with the most chroma³, so small vivid areas beat large dull ones.
        // Foliage greens and yellows are everywhere in these photos, so they count less.
        let bins = 24
        var weight = [Double](repeating: 0, count: bins)
        var vec = [(Double, Double)](repeating: (0, 0), count: bins)
        for (r, g, b) in pixels {
            let chroma = max(r, g, b) - min(r, g, b)
            guard chroma >= 0.12 else { continue }
            let (hue, _, _) = hsv(r, g, b)
            let k = Int(hue * Double(bins)) % bins
            let wgt = pow(chroma, 3) * (0.12 < hue && hue < 0.45 ? 0.4 : 1)
            weight[k] += wgt
            vec[k].0 += cos(hue * 2 * .pi) * wgt
            vec[k].1 += sin(hue * 2 * .pi) * wgt
        }
        let best = weight.indices.max { weight[$0] < weight[$1] } ?? 0
        var accent = fallbackAccent
        if weight[best] >= 0.2 {
            var hue = atan2(vec[best].1, vec[best].0) / (2 * .pi)
            if hue < 0 { hue += 1 }
            let yellowish = 0.09 < hue && hue < 0.45
            // darker yellows/greens so they stay readable on a light background
            accent = rgb(hue, 0.72, dark ? 0.85 : (yellowish ? 0.58 : 0.78))
        }
        return PhotoPalette(mesh: mesh, accent: accent, dark: dark)
    }

    private static func hsv(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0
        UIColor(red: r, green: g, blue: b, alpha: 1).getHue(&h, saturation: &s, brightness: &v, alpha: nil)
        return (Double(h), Double(s), Double(v))
    }

    private static func rgb(_ h: Double, _ s: Double, _ v: Double) -> RGB {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        UIColor(hue: h, saturation: s, brightness: v, alpha: 1).getRed(&r, green: &g, blue: &b, alpha: nil)
        return RGB(r: Double(r), g: Double(g), b: Double(b))
    }
}

extension Theme {
    /// The theme that follows the home photo.
    static func photo(_ p: PhotoPalette) -> Theme {
        let mesh = p.mesh.map(\.color)
        return Theme(id: "photo", name: "写真", reading: "しゃしん", romaji: "SHASHIN",
                     mesh: mesh, dunes: [mesh[6], mesh[7], mesh[8]], moon: mesh[1],
                     accent: p.accent.color, dark: p.dark)
    }
}
