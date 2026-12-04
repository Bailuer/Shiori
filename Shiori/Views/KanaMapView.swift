import SwiftUI

/// 五十音 heat map — every kana coloured by proficiency (accuracy × reaction time), not a single % bar.
struct KanaMapView: View {
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var script: Script = .hiragana
    @State private var opened: KanaItem?

    private var items: [KanaItem] { KanaLibrary.shared.items(script: script) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("文字", selection: $script) {
                        ForEach(Script.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    HeatLegend(items: items)

                    section([.seion], title: KanaGroup.seion.label, columns: 5)
                    section([.dakuon, .handakuon], title: "濁音と半濁音", columns: 5)
                    section([.yoon], title: KanaGroup.yoon.label, columns: 3)
                    if script == .katakana { section([.special], title: KanaGroup.special.label, columns: 4) }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
            .scrollEdgeEffectStyle(.soft, for: .all)
            .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
            .navigationTitle("五十音")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        RuleNotesView()
                    } label: {
                        Image(systemName: "text.book.closed")
                    }
                    .accessibilityLabel("発音と表記のルール")
                }
            }
        }
        .sheet(item: $opened) { KanaDetailSheet(item: $0).themed().environment(store) }
    }

    private func section(_ groups: [KanaGroup], title: String, columns: Int) -> some View {
        let its = items.filter { groups.contains($0.group) }
        var rows: [String] = []
        for i in its where !rows.contains(i.row) { rows.append(i.row) }
        return VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(theme.ink)
                .padding(.leading, 4)
            if groups == [.special] {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 6) {
                    ForEach(its) { cell($0) }
                }
            } else {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(rows, id: \.self) { row in
                        GridRow {
                            ForEach(0..<columns, id: \.self) { c in
                                if let item = its.first(where: { $0.row == row && $0.col == c }) {
                                    cell(item)
                                } else {
                                    Color.clear.frame(height: 1)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func cell(_ item: KanaItem) -> some View {
        Button { opened = item } label: { HeatCell(item: item) }
            .buttonStyle(.plain)
    }
}

struct HeatCell: View {
    let item: KanaItem
    var height: CGFloat = 60
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let p = store.proficiency(item.id)
        let hot = p.heat >= 0.5
        VStack(spacing: 1) {
            Text(item.kana)
                .font(KanaFont.font(store.prefs.fontStyle, size: item.kana.count > 1 ? 21 : 27))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(item.romaji)
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .opacity(0.75)
        }
        .foregroundStyle(hot ? .white : theme.ink)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background(heatColor(p, theme), in: .rect(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if store.starred.contains(item.id) {
                Image(systemName: "star.fill").font(.system(size: 7)).foregroundStyle(.yellow).padding(5)
            }
        }
        .contentShape(.rect)
    }
}

func heatColor(_ p: Proficiency, _ theme: Theme) -> Color {
    p == .new ? theme.ink.opacity(theme.dark ? 0.08 : 0.05) : theme.accent.opacity(0.12 + 0.88 * p.heat)
}

/// Gradient legend + count per level
struct HeatLegend: View {
    let items: [KanaItem]
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                ForEach(Proficiency.allCases) { p in
                    VStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(heatColor(p, theme))
                            .frame(height: 22)
                            .overlay {
                                Text("\(store.count(p, in: items))")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(p.heat >= 0.5 ? .white : theme.ink.opacity(0.7))
                            }
                        Text(p.label)
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.secondaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            Text("正答率と反応時間から判定。速く正確に答えるほど濃くなります。")
                .font(.system(size: 12))
                .foregroundStyle(theme.secondaryInk)
        }
        .contentCard(theme, padding: 14)
    }
}

struct RuleNotesView: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(KanaLibrary.shared.notes) { n in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(n.title).font(.system(size: 17, weight: .bold))
                        Text(n.body).font(.system(size: 15)).foregroundStyle(theme.ink.opacity(0.8))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(theme.ink)
                    .contentCard(theme, padding: 18)
                }
            }
            .padding(20)
        }
        .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
        .navigationTitle("発音と表記のルール")
        .navigationBarTitleDisplayMode(.inline)
    }
}
