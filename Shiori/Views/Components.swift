import SwiftUI

// MARK: - Theming

struct Themed: ViewModifier {
    @Environment(StudyStore.self) private var store
    @Environment(PhotoStore.self) private var photos

    func body(content: Content) -> some View {
        let theme = store.prefs.followPhoto
            ? photos.palette.map(Theme.photo) ?? Theme.with(id: store.prefs.themeID)
            : Theme.with(id: store.prefs.themeID)
        content
            .environment(\.theme, theme)
            .tint(theme.accent)
            .preferredColorScheme(theme.dark ? .dark : .light)
    }
}

extension View {
    func themed() -> some View { modifier(Themed()) }

    /// Soft translucent content card (content uses cards; controls use Liquid Glass).
    func contentCard(_ theme: Theme, padding: CGFloat = 20) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.card, in: .rect(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white.opacity(theme.dark ? 0.08 : 0.35), lineWidth: 0.7))
    }
}

// MARK: - Glass buttons

struct GlassCircleButton: View {
    let systemName: String
    var size: CGFloat = 44
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.4, weight: .semibold))
                .frame(width: size, height: size)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
    }
}

/// Top of a tab: the title in Japanese mincho on the left and one glass button on the right, on
/// one row at the very top (instead of a navigation bar row above a large title).
struct TabHeader<Destination: View>: View {
    let title: String
    let icon: String
    let label: String
    @ViewBuilder let destination: () -> Destination
    @Environment(\.theme) private var theme

    var body: some View {
        HStack {
            Text(title)
                .font(KanaFont.mincho(34, bold: true))
                .foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            NavigationLink(destination: destination) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(theme.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(label)
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }
}

struct BarAction: Identifiable {
    let id: String
    let title: String
    let color: Color
    var prominent = false
    /// shown instead of the title (the title stays as the accessibility label)
    var icon: String? = nil
    let action: () -> Void
}

/// Bottom action bar — Liquid Glass capsules that morph between study phases.
struct GlassActionBar: View {
    let actions: [BarAction]
    let namespace: Namespace.ID
    @Environment(\.theme) private var theme

    var body: some View {
        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 12) {
                ForEach(actions) { a in
                    Button(action: a.action) {
                        VStack(spacing: 7) {
                            if let icon = a.icon {
                                Image(systemName: icon)
                                    .font(.system(size: 21, weight: .semibold))
                                    .foregroundStyle(theme.ink)
                                    .frame(height: 22)
                            } else {
                                Text(a.title)
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundStyle(theme.ink)
                            }
                            Capsule().fill(a.color).frame(width: 22, height: 4)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 66)
                        .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(a.title)
                    .glassEffect(a.prominent ? .regular.tint(a.color.opacity(0.18)).interactive() : .regular.interactive(),
                                 in: .capsule)
                    .glassEffectID(a.id, in: namespace)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }
}

// MARK: - Text helpers

struct KanaGlyph: View {
    let text: String
    var size: CGFloat = 96
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        Text(text)
            .font(KanaFont.font(store.prefs.fontStyle, size: size))
            .foregroundStyle(theme.ink)
            .minimumScaleFactor(0.5)
            .lineLimit(1)
    }
}

/// "平 🔊  a"
struct SpeakerPill: View {
    let item: KanaItem
    var showRomaji = true
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            Button {
                Speaker.shared.speak(item.speechText)
            } label: {
                HStack(spacing: 4) {
                    Text(item.script.short).font(.system(size: 13, weight: .regular))
                    Image(systemName: "speaker.wave.2.fill").font(.system(size: 11))
                }
                .foregroundStyle(theme.ink.opacity(0.75))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)

            if showRomaji {
                Text(item.romaji)
                    .font(.system(size: 26, weight: .regular, design: .rounded))
                    .foregroundStyle(theme.ink.opacity(0.8))
            }
        }
    }
}

/// Word with the target kana highlighted
func highlighted(_ word: String, _ kana: String, accent: Color) -> AttributedString {
    var a = AttributedString(word)
    var search = a.startIndex..<a.endIndex
    while let r = a[search].range(of: kana) {
        a[r].foregroundColor = accent
        search = r.upperBound..<a.endIndex
    }
    return a
}

struct ProgressLine: View {
    let value: Double
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.ink.opacity(0.08))
                Capsule().fill(theme.accent).frame(width: max(8, g.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: 9)
    }
}

/// Placeholder bars shown where the answer would be (like a covered card)
struct HiddenBars: View {
    @Environment(\.theme) private var theme
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Capsule().fill(.white.opacity(theme.dark ? 0.12 : 0.35)).frame(width: 170, height: 26)
            Capsule().fill(.white.opacity(theme.dark ? 0.10 : 0.28)).frame(width: 110, height: 26)
        }
    }
}

struct Toast: View {
    let text: String
    @Environment(\.theme) private var theme
    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .regular))
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .capsule)
    }
}
