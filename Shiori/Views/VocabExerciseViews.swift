import SwiftUI

// MARK: - Router

/// Body of a word exercise on the practice screen.
struct WordExerciseBody: View {
    let exercise: Exercise
    let word: Vocab
    let outcome: Outcome?
    @Binding var text: String
    let onKey: () -> Void
    let submit: () -> Void
    let choose: (Choice) -> Void
    /// after answering: open another option's word
    let open: (Vocab) -> Void

    var body: some View {
        switch exercise.kind {
        case .wordIntro:
            WordIntroCard(word: word)
        case .wordReadingInput:
            WordTypingExercise(exercise: exercise, word: word, outcome: outcome, text: $text, onKey: onKey, submit: submit)
        default:
            WordChoiceExercise(exercise: exercise, word: word, outcome: outcome, choose: choose, open: open)
        }
    }
}

// MARK: - Shared pieces

/// Written form with its reading above it (furigana-style) when the two differ.
struct WordHeading: View {
    let word: Vocab
    var size: CGFloat = 64
    var showReading = true
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if showReading && word.written != word.reading {
                Text(word.reading)
                    .font(KanaFont.font(store.prefs.fontStyle, size: max(15, size * 0.3), bold: false))
                    .foregroundStyle(theme.accent)
            }
            Text(word.written)
                .font(KanaFont.font(store.prefs.fontStyle, size: word.written.count > 4 ? size * 0.75 : size))
                .foregroundStyle(theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
        }
    }
}

/// 字 読 意 — one small heat square per dimension.
struct DimensionDots: View {
    let word: Vocab
    var size: CGFloat = 20
    var showAll = true
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 3) {
            ForEach(showAll ? WordDimension.learningOrder : word.dimensions) { d in
                let applies = word.dimensions.contains(d)
                let p = store.proficiency(word, d)
                Text(d.short)
                    .font(.system(size: size * 0.55, weight: .medium))
                    .foregroundStyle(applies && p.heat >= 0.5 ? .white : theme.ink.opacity(applies ? 0.7 : 0.25))
                    .frame(width: size, height: size)
                    .background(applies ? heatColor(p, theme) : .clear, in: .rect(cornerRadius: size * 0.28, style: .continuous))
                    .overlay {
                        if !applies {
                            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                                .strokeBorder(theme.ink.opacity(0.12), lineWidth: 0.7)
                        }
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(word.dimensions.map { "\($0.label) \(store.proficiency(word, $0).label)" }.joined(separator: "、"))
    }
}

struct WordSpeakButton: View {
    let word: Vocab
    var size: CGFloat = 40
    @Environment(\.theme) private var theme

    var body: some View {
        Button { Speaker.shared.speak(word.speechText) } label: {
            Image(systemName: "speaker.wave.2.fill")
                .font(.system(size: size * 0.38))
                .foregroundStyle(theme.ink.opacity(0.8))
                .frame(width: size, height: size)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("听发音")
    }
}

// MARK: - 新しい単語

struct WordIntroCard: View {
    let word: Vocab
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .bottom) {
                WordHeading(word: word, size: 72)
                Spacer()
                WordSpeakButton(word: word, size: 48)
            }
            HStack(spacing: 8) {
                tag(word.posLabel)
                tag(VocabLibrary.shared.book.coverLabel)
                Text(word.romaji)
                    .font(.system(size: 15, weight: .regular, design: .rounded))
                    .foregroundStyle(theme.secondaryInk)
            }
            VStack(alignment: .leading, spacing: 14) {
                Text(word.meaning)
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if word.parts.count > 1 {
                    Divider().opacity(0.4)
                    KanaBreakdown(word: word)
                }
                Divider().opacity(0.4)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(word.dimensions) { d in
                        Label(d.explanation, systemImage: d.icon)
                            .font(.system(size: 13))
                            .foregroundStyle(theme.secondaryInk)
                    }
                }
            }
            .contentCard(theme, padding: 18)
        }
    }

    private func tag(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(theme.ink.opacity(0.7))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(theme.ink.opacity(0.07), in: .capsule)
    }
}

/// The kana of the reading, each coloured by how well that kana is known.
struct KanaBreakdown: View {
    let word: Vocab
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(Array(word.parts.enumerated()), id: \.offset) { _, p in
                    let prof = store.proficiency(p.id)
                    VStack(spacing: 2) {
                        Text(p.kana).font(KanaFont.font(store.prefs.fontStyle, size: 22))
                        Text(p.romaji).font(.system(size: 11, design: .rounded)).opacity(0.7)
                    }
                    .foregroundStyle(prof.heat >= 0.5 ? .white : theme.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(heatColor(prof, theme), in: .rect(cornerRadius: 10))
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: - Choice exercises (意味・読み・字形・混同)

struct WordChoiceExercise: View {
    let exercise: Exercise
    let word: Vocab
    let outcome: Outcome?
    let choose: (Choice) -> Void
    let open: (Vocab) -> Void
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    private var dimension: WordDimension { exercise.dimension ?? .meaning }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            prompt
            VStack(alignment: .leading, spacing: 10) {
                options
                if outcome != nil, exercise.options.contains(where: { otherWord($0) != nil }) {
                    Label("点其他选项，可以看那个词", systemImage: "hand.tap")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.secondaryInk)
                        .transition(.opacity)
                }
            }
        }
    }

    /// A wrong option that is a real word (made-up spellings and readings aren't).
    private func otherWord(_ c: Choice) -> Vocab? {
        guard !c.correct, let id = c.itemID else { return nil }
        return VocabLibrary.shared.word(id)
    }

    @ViewBuilder
    private var prompt: some View {
        let ex = exercise
        switch ex.kind {
        case .wordListening:
            VStack(spacing: 10) {
                SpeakButton(text: word.speechText)
                caption("听到的单词是什么意思？")
            }
            .frame(maxWidth: .infinity)
        case .wordFromMeaning:
            VStack(alignment: .leading, spacing: 8) {
                Text(word.meaning)
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                caption("用日语怎么说？（\(word.posLabel)）")
            }
        default:
            switch dimension {
            case .meaning:
                VStack(alignment: .leading, spacing: 8) {
                    WordHeading(word: word, size: 76, showReading: ex.hint)
                    caption(ex.kind == .wordConfusion ? "之前混淆过的组合。意思是？" : "意思是？")
                }
            case .reading:
                VStack(alignment: .leading, spacing: 8) {
                    WordHeading(word: word, size: 76, showReading: false)
                    if ex.hint { meaningHint }
                    caption(ex.kind == .wordConfusion ? "之前混淆过的组合。怎么读？" : "怎么读？")
                }
            case .form:
                formPrompt
            }
        }
    }

    @ViewBuilder
    private var formPrompt: some View {
        let ex = exercise
        VStack(alignment: .leading, spacing: 8) {
            if word.hasKanji {
                HStack(alignment: .center, spacing: 14) {
                    Text(word.reading)
                        .font(KanaFont.font(store.prefs.fontStyle, size: word.reading.count > 5 ? 40 : 52, bold: false))
                        .foregroundStyle(theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    WordSpeakButton(word: word)
                }
            } else {
                SpeakButton(text: word.speechText).frame(maxWidth: .infinity)
            }
            if ex.hint { meaningHint }
            caption(ex.kind == .wordConfusion ? "之前混淆过的组合。正确的写法是？"
                    : (word.hasKanji ? "汉字怎么写？" : "正确的拼写是？"))
        }
    }

    private var meaningHint: some View {
        Text(word.meaning)
            .font(.system(size: 17, weight: .regular))
            .foregroundStyle(theme.ink.opacity(0.75))
    }

    private func caption(_ s: String) -> some View {
        Text(s).font(.system(size: 14, weight: .regular)).foregroundStyle(theme.secondaryInk)
    }

    @ViewBuilder
    private var options: some View {
        let ex = exercise
        let short = ex.options.allSatisfy { $0.label.count <= 4 }
        GlassEffectContainer(spacing: 12) {
            if ex.optionsAreWords && short {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 2), spacing: 14) {
                    ForEach(ex.options) { button($0, japanese: true, tall: true) }
                }
            } else {
                VStack(spacing: 12) { ForEach(ex.options) { button($0, japanese: ex.optionsAreWords, tall: false) } }
            }
        }
    }

    private func button(_ c: Choice, japanese: Bool, tall: Bool) -> some View {
        let state = optionState(c)
        let tint: Color? = switch state {
        case .right: Color.hex(0x1E9E86).opacity(0.45)
        case .wrong: Color.hex(0xEF4B3C).opacity(0.45)
        case .none: nil
        }
        let other = outcome == nil ? nil : otherWord(c)
        return Button {
            if outcome == nil { choose(c) } else if let other { open(other) }
        } label: {
            HStack(spacing: 10) {
                Text(c.label)
                    .font(japanese ? KanaFont.font(store.prefs.fontStyle, size: tall ? 32 : 26, bold: false)
                          : .system(size: 19, weight: .regular))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(tall ? .center : .leading)
                if !tall {
                    Spacer(minLength: 0)
                    if state == .right { Image(systemName: "checkmark").font(.title3.bold()) }
                    if state == .wrong { Image(systemName: "xmark").font(.title3.bold()) }
                    if other != nil {
                        Image(systemName: "info.circle").font(.system(size: 17)).foregroundStyle(theme.secondaryInk)
                    }
                }
            }
            .padding(.horizontal, tall ? 10 : 22)
            .frame(maxWidth: .infinity, alignment: tall ? .center : .leading)
            .frame(minHeight: tall ? 92 : 62)
            .foregroundStyle(theme.ink)
            .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(tint).interactive(), in: .rect(cornerRadius: 22, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if tall, other != nil {
                Image(systemName: "info.circle").font(.system(size: 14)).foregroundStyle(theme.secondaryInk).padding(10)
            }
        }
        .allowsHitTesting(outcome == nil || other != nil)
    }

    private enum OptState { case none, right, wrong }

    private func optionState(_ c: Choice) -> OptState {
        guard let outcome else { return .none }
        if c.correct { return .right }
        if outcome.chosenID == c.id { return .wrong }
        return .none
    }
}

// MARK: - 読み方を入力

struct WordTypingExercise: View {
    let exercise: Exercise
    let word: Vocab
    let outcome: Outcome?
    @Binding var text: String
    let onKey: () -> Void
    let submit: () -> Void
    @Environment(\.theme) private var theme
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 8) {
                WordHeading(word: word, size: 76, showReading: false)
                if exercise.hint {
                    Text(word.meaning).font(.system(size: 17, weight: .regular)).foregroundStyle(theme.ink.opacity(0.75))
                }
                Text("用罗马音输入读法")
                    .font(.system(size: 14, weight: .regular)).foregroundStyle(theme.secondaryInk)
            }

            TextField("罗马音", text: $text)
                .font(.system(size: 30, weight: .regular, design: .rounded))
                .multilineTextAlignment(.center)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .submitLabel(.done)
                .focused($focused)
                .onSubmit(submit)
                .onChange(of: text) { _, new in if !new.isEmpty { onKey() } }
                .disabled(outcome != nil)
                .padding(.vertical, 18)
                .glassEffect(.regular.tint(tint), in: .rect(cornerRadius: 22, style: .continuous))
        }
        .onAppear { focused = true }
    }

    private var tint: Color? {
        guard let o = outcome else { return nil }
        return (o.correct ? Color.hex(0x1E9E86) : Color.hex(0xEF4B3C)).opacity(0.4)
    }
}

// MARK: - Feedback

/// After every word answer: the whole word (reading, written form, meaning), what was picked,
/// any mix-up that was recorded, and where each dimension stands.
struct VocabReveal: View {
    let exercise: Exercise
    let word: Vocab
    let outcome: Outcome
    let more: () -> Void
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: outcome.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(outcome.correct ? Color.hex(0x1E9E86) : Color.hex(0xEF4B3C))
                WordHeading(word: word, size: 40)
                Spacer()
                WordSpeakButton(word: word)
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(word.meaning).font(.system(size: 19, weight: .regular))
                Spacer()
                Text(word.romaji).font(.system(size: 14, design: .rounded)).foregroundStyle(theme.secondaryInk)
            }
            if !outcome.correct, let mine = yourAnswer {
                Text("你的答案：\(mine)").font(.system(size: 14, weight: .regular)).foregroundStyle(Color.hex(0xEF4B3C))
            }
            if let pair = outcome.noted, pair.count == 2 {
                Label("已把「\(confusionLabel(pair[0]))」和「\(confusionLabel(pair[1]))」记为易混淆组合，之后会集中练习。",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.secondaryInk)
            }
            HStack(spacing: 10) {
                DimensionDots(word: word, size: 22, showAll: false)
                Text(word.dimensions.map { "\($0.label) \(store.proficiency(word, $0).label)" }.joined(separator: "　"))
                    .font(.system(size: 12))
                    .foregroundStyle(theme.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            Button(action: more) {
                Label("查看详情", systemImage: "info.circle").font(.system(size: 14, weight: .regular))
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.accent)
        }
        .foregroundStyle(theme.ink)
        .contentCard(theme, padding: 18)
        .transition(.opacity.combined(with: .offset(y: 12)))
    }

    private var yourAnswer: String? {
        if let t = outcome.typed { return t }
        if let id = outcome.chosenID { return exercise.options.first { $0.id == id }?.label }
        return outcome.gaveUp ? "不知道" : nil
    }
}

/// How one side of a recorded confusion pair is shown: a kana, a kanji, or a word.
func confusionLabel(_ id: String) -> String {
    if id.hasPrefix("j:") { return String(id.dropFirst(2)) }
    if let k = KanaLibrary.shared.item(id) { return k.kana }
    if let (w, d) = VocabLibrary.shared.parse(id) { return d == .reading ? "\(w.written)（\(w.reading)）" : w.written }
    return id
}

/// A word in the round summary / lists: written form, dimension squares, red dot if missed.
struct WordChip: View {
    let word: Vocab
    var missed = false
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(word.written)
                .font(KanaFont.font(store.prefs.fontStyle, size: 20))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            DimensionDots(word: word, size: 15, showAll: false)
        }
        .foregroundStyle(theme.ink)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.ink.opacity(0.05), in: .rect(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if missed { Circle().fill(Color.hex(0xEF4B3C)).frame(width: 7, height: 7).padding(7) }
        }
    }
}
