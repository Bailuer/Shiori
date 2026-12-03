import SwiftUI

enum DetailBadge { case check, cross, vague }

struct KanaDetailView: View {
    let item: KanaItem
    var badge: DetailBadge?
    var showMemory = false

    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var tab: Tab = .words
    @State private var opened: KanaItem?

    enum Tab: String, CaseIterable { case words = "例語", similar = "似た字", pair = "対応" }

    private var lib: KanaLibrary { .shared }
    private var counterpart: KanaItem? { lib.item(item.counterpartID) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if showMemory, store.record(item.id) != nil { MemoryCard(item: item) }
                originCard
                tabsCard
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .all)
        .transition(.opacity.combined(with: .offset(y: 16)))
        .sheet(item: $opened) { k in
            KanaDetailSheet(item: k).themed().environment(store)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 6) {
                KanaGlyph(text: item.kana, size: 96)
                if let badge {
                    Image(systemName: badge == .check ? "checkmark.seal.fill"
                          : badge == .cross ? "xmark.seal.fill" : "questionmark.circle.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(.white, badge == .check ? Color.hex(0x1E9E86)
                                         : badge == .cross ? Color.hex(0xEF4B3C) : Color.hex(0xF5B700))
                        .padding(.top, 6)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            SpeakerPill(item: item)
            HStack(spacing: 8) {
                tag(item.script.label)
                tag(item.row)
                tag(item.group.label)
                if let cp = counterpart {
                    Text("↔ \(cp.kana)")
                        .font(KanaFont.font(store.prefs.fontStyle, size: 17))
                        .foregroundStyle(theme.ink.opacity(0.7))
                        .padding(.leading, 4)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private func tag(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(theme.ink.opacity(0.65))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(theme.ink.opacity(0.07), in: .capsule)
    }

    // MARK: Origin & tip

    private var originCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !item.origin.isEmpty {
                HStack(alignment: .center, spacing: 16) {
                    Text(item.origin)
                        .font(KanaFont.mincho(54))
                        .foregroundStyle(theme.ink.opacity(0.35))
                    Image(systemName: "arrow.right")
                        .foregroundStyle(theme.secondaryInk)
                    Text(item.kana)
                        .font(KanaFont.font(store.prefs.fontStyle, size: 54))
                        .foregroundStyle(theme.ink)
                    Spacer()
                }
            }
            if !item.originNote.isEmpty {
                Label {
                    Text(item.originNote)
                } icon: {
                    Image(systemName: "character.book.closed")
                }
                .font(.system(size: 15))
                .foregroundStyle(theme.ink.opacity(0.85))
            }
            if !item.mnemonic.isEmpty {
                Label {
                    Text(item.mnemonic)
                } icon: {
                    Image(systemName: "lightbulb")
                }
                .font(.system(size: 15))
                .foregroundStyle(theme.ink.opacity(0.85))
            }
            Divider().opacity(0.4)
            VStack(alignment: .leading, spacing: 6) {
                Text("発音のポイント")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.accent)
                Text(item.tip)
                    .font(.system(size: 15))
                    .foregroundStyle(theme.ink.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .contentCard(theme)
    }

    // MARK: Tabs (例語 / 似た字 / 対応)

    private var tabsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 6) {
                ForEach(Tab.allCases, id: \.self) { t in
                    Button {
                        withAnimation(.snappy) { tab = t }
                    } label: {
                        Text(t.rawValue)
                            .font(.system(size: 14, weight: tab == t ? .semibold : .regular))
                            .foregroundStyle(tab == t ? theme.ink : theme.secondaryInk)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(tab == t ? theme.card.opacity(1.6) : .clear, in: .rect(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.top, -6)
            .padding(.leading, -8)

            Group {
                switch tab {
                case .words: wordsList
                case .similar: similarList
                case .pair: pairView
                }
            }
            .frame(minHeight: 120, alignment: .top)
        }
        .contentCard(theme, padding: 18)
    }

    @ViewBuilder
    private var wordsList: some View {
        if item.words.isEmpty {
            Text("現代の日本語ではほとんど単独で使われないかなです。")
                .font(.system(size: 15))
                .foregroundStyle(theme.secondaryInk)
        } else {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(item.words, id: \.self) { w in
                    Button {
                        Speaker.shared.speak(w.w)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(highlighted(w.w, item.kana, accent: theme.accent))
                                        .font(KanaFont.font(store.prefs.fontStyle, size: 22, bold: false))
                                    if w.s != w.w && !w.s.isEmpty {
                                        Text(w.s)
                                            .font(.system(size: 15))
                                            .foregroundStyle(theme.secondaryInk)
                                    }
                                }
                                Text(Romaji.convert(w.w))
                                    .font(.system(size: 12, design: .rounded))
                                    .foregroundStyle(theme.secondaryInk)
                            }
                            Spacer(minLength: 8)
                            Text(w.m)
                                .font(.system(size: 15))
                                .multilineTextAlignment(.trailing)
                            Image(systemName: "speaker.wave.2")
                                .font(.system(size: 12))
                                .foregroundStyle(theme.secondaryInk)
                        }
                        .foregroundStyle(theme.ink)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var similarList: some View {
        let sims = item.similar.compactMap { lib.item(kana: $0) }
        if sims.isEmpty {
            Text("特にまぎらわしいかなはありません。")
                .font(.system(size: 15))
                .foregroundStyle(theme.secondaryInk)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                Text("形が似ているので注意：")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.secondaryInk)
                HStack(spacing: 12) {
                    glyphTile(item, highlight: true)
                    ForEach(sims) { s in
                        Button { opened = s } label: { glyphTile(s, highlight: false) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func glyphTile(_ k: KanaItem, highlight: Bool) -> some View {
        VStack(spacing: 4) {
            Text(k.kana)
                .font(KanaFont.font(store.prefs.fontStyle, size: 40))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(k.romaji)
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(theme.secondaryInk)
        }
        .foregroundStyle(theme.ink)
        .frame(width: 72, height: 86)
        .background(highlight ? theme.accent.opacity(0.14) : theme.ink.opacity(0.05), in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(highlight ? theme.accent.opacity(0.5) : .clear))
    }

    @ViewBuilder
    private var pairView: some View {
        if let cp = counterpart {
            let (h, k) = item.script == .hiragana ? (item, cp) : (cp, item)
            HStack(spacing: 0) {
                pairColumn(h)
                Image(systemName: "arrow.left.arrow.right")
                    .foregroundStyle(theme.secondaryInk)
                pairColumn(k)
            }
        } else {
            Text("外来語用のカタカナの組み合わせで、対応するひらがなはありません。")
                .font(.system(size: 15))
                .foregroundStyle(theme.secondaryInk)
        }
    }

    private func pairColumn(_ k: KanaItem) -> some View {
        Button {
            Speaker.shared.speak(k.speechText)
        } label: {
            VStack(spacing: 6) {
                Text(k.script.label).font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
                Text(k.kana).font(KanaFont.font(store.prefs.fontStyle, size: 56))
                if !k.origin.isEmpty {
                    Text("字源「\(k.origin)」").font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
                }
            }
            .foregroundStyle(theme.ink)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Standalone detail (from 五十音图 / 易混)
struct KanaDetailSheet: View {
    let item: KanaItem
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                ThemeBackground(theme: theme, showDunes: false, showMoon: false)
                KanaDetailView(item: item, showMemory: true)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("閉じる", systemImage: "xmark") { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(store.starred.contains(item.id) ? "ブックマークから外す" : "ブックマークに追加",
                           systemImage: store.starred.contains(item.id) ? "star.fill" : "star") {
                        store.toggleStar(item.id)
                    }
                    .tint(store.starred.contains(item.id) ? .yellow : theme.ink)
                    Button("発音", systemImage: "speaker.wave.2") { Speaker.shared.speak(item.speechText) }
                }
            }
        }
        .presentationDetents([.large])
        .onAppear { if store.prefs.autoPlay { Speaker.shared.speak(item.speechText) } }
    }

}

/// What the memory system knows about this kana.
struct MemoryCard: View {
    let item: KanaItem
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        if let r = store.record(item.id) {
            let p = r.proficiency
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Text(p.label)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(p.heat >= 0.5 ? .white : theme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(heatColor(p, theme), in: .capsule)
                    Text("段階：\(Stage.label(r.stage))")
                        .font(.system(size: 14, weight: .medium))
                    Spacer()
                    if r.mastered {
                        Button("済を取り消す") { store.unmaster(item.id) }
                            .font(.system(size: 13))
                    }
                }
                HStack(spacing: 0) {
                    metric("正答率", r.accuracy.map { "\(Int(($0 * 100).rounded()))%" } ?? "–")
                    metric("平均反応", r.averageTime.map { String(format: "%.1f秒", $0) } ?? "–")
                    metric("次の復習", nextReview(r))
                }
                let partners = store.partners(of: item.id).compactMap { KanaLibrary.shared.item($0) }
                if !partners.isEmpty {
                    HStack(spacing: 6) {
                        Text("まちがえた相手").font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
                        ForEach(partners) { k in
                            Text(k.kana)
                                .font(KanaFont.font(store.prefs.fontStyle, size: 20))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.hex(0xEF4B3C).opacity(0.12), in: .rect(cornerRadius: 8))
                        }
                    }
                }
            }
            .foregroundStyle(theme.ink)
            .contentCard(theme, padding: 18)
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
            Text(value).font(.system(size: 20, weight: .medium, design: .rounded))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func nextReview(_ r: MemoryRecord) -> String {
        if r.mastered { return "なし" }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: r.due)).day ?? 0
        return days <= 0 ? "今日" : (days == 1 ? "明日" : "\(days)日後")
    }
}
