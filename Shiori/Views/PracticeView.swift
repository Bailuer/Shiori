import SwiftUI

/// The practice screen. One group at a time: a row of dots on top, one question per item, its answer
/// card after every answer and → to go on; then optional spelling, a short summary, and the next group.
struct PracticeView: View {
    @State private var session: PracticeSession

    init(session: PracticeSession) {
        _session = State(initialValue: session)
    }

    @Environment(StudyStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(PhotoStore.self) private var photos
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var glass
    @State private var text = ""
    @State private var activeSince: Date? = .now
    @State private var detail: KanaItem?
    @State private var wordDetail: Vocab?

    private var outcome: Outcome? {
        if case .feedback(let o) = session.phase { return o }
        return nil
    }

    private var inQuestion: Bool {
        session.exercise != nil && (session.phase == .question || outcome != nil)
    }

    var body: some View {
        ZStack {
            backdrop
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .safeAreaBar(edge: .top, spacing: 0) { topBar }
                .safeAreaBar(edge: .bottom, spacing: 0) { bottomBar }
        }
        .animation(.smooth(duration: 0.3), value: session.phase)
        .animation(.smooth(duration: 0.3), value: session.exercise?.id)
        .sensoryFeedback(trigger: outcome) { _, new in
            guard let new else { return nil }
            return new.correct ? .success : .error
        }
        .onChange(of: session.exercise?.id, initial: true) { _, _ in onNewExercise() }
        .onChange(of: session.phase) { _, phase in onPhase(phase) }
        .onChange(of: scenePhase) { _, p in
            if p == .active { activeSince = .now } else { flushTime() }
        }
        .onDisappear {
            flushTime()
            Speaker.shared.stop()
        }
        .sheet(item: $detail) { KanaDetailSheet(item: $0).themed().environment(store) }
        .sheet(item: $wordDetail) { WordDetailSheet(word: $0).themed().environment(store) }
    }

    private func close() {
        flushTime()
        app.session = nil
    }

    // MARK: Backdrop

    private var backdrop: some View {
        Color.clear
            .overlay {
                if let t = photos.thumb {
                    Image(uiImage: t).resizable().scaledToFill().blur(radius: 18)
                }
            }
            .overlay {
                LinearGradient(colors: [theme.mesh[1].opacity(0.80), theme.mesh[4].opacity(0.74), theme.mesh[7].opacity(0.84)],
                               startPoint: .top, endPoint: .bottom)
            }
            .background(theme.mesh[4])
            .clipped()
            .ignoresSafeArea()
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 14) {
            GlassCircleButton(systemName: "chevron.down") { close() }
                .foregroundStyle(theme.ink)
            if inQuestion || session.phase == .groupDone {
                GroupProgressView(session: session)
            } else {
                Spacer()
            }
            if session.phase == .groupDone {
                GlassCircleButton(systemName: "arrow.right") { session.skipSpelling() }
                    .foregroundStyle(theme.ink)
                    .accessibilityLabel("跳过拼写")
            } else if inQuestion {
                tools
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private var tools: some View {
        let id = session.exercise?.unitID ?? ""
        let starred = store.starred.contains(id)
        return HStack(spacing: 0) {
            toolButton { store.toggleStar(id) } label: {
                Image(systemName: starred ? "star.fill" : "star")
                    .foregroundStyle(starred ? Color.yellow : theme.ink)
            }
            if session.canMaster {
                toolButton { session.master() } label: {
                    Text("斬").font(KanaFont.mincho(19, bold: true))
                }
                .accessibilityLabel("已经会了，不再出现")
            }
            Menu {
                Button("再听一遍", systemImage: "speaker.wave.2") { speakPrompt() }
                Button("慢速播放", systemImage: "tortoise") { speakPrompt(slow: true) }
                if let item = session.exercise?.item {
                    Button("查看详情", systemImage: "info.circle") { detail = item }
                } else if let w = session.exercise?.vocab {
                    Button("查看详情", systemImage: "info.circle") { wordDetail = w }
                }
                Toggle("自动发音", isOn: Binding(get: { store.prefs.autoPlay }, set: { store.prefs.autoPlay = $0 }))
                Divider()
                Button("结束", systemImage: "xmark", role: .destructive) { close() }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 40, height: 44)
                    .contentShape(.rect)
            }
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 4)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func toolButton<L: View>(action: @escaping () -> Void, @ViewBuilder label: () -> L) -> some View {
        Button(action: action) {
            label()
                .font(.system(size: 17, weight: .medium))
                .frame(width: 40, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch session.phase {
        case .groupDone:
            GroupDoneView(session: session)
        case .summary:
            GroupSummaryView(session: session, openKana: { detail = $0 }, openWord: { wordDetail = $0 })
        case .dayDone:
            DayDoneView(session: session)
        case .question, .feedback:
            if let ex = session.exercise {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            exerciseHeader(ex)
                            exerciseBody(ex)
                            if let o = outcome { feedback(ex, o).id("feedback") }
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 24)
                    }
                    .onChange(of: outcome) { _, o in
                        guard o != nil else { return }
                        Task {
                            try? await Task.sleep(for: .milliseconds(120))
                            withAnimation(.smooth) { proxy.scrollTo("feedback", anchor: .bottom) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollEdgeEffectStyle(.soft, for: .all)
                .scrollDismissesKeyboard(.never)
                .id(ex.id)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 28)), removal: .opacity))
            }
        }
    }

    private func exerciseHeader(_ ex: Exercise) -> some View {
        HStack(spacing: 8) {
            Text(ex.title)
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(theme.ink.opacity(0.07), in: .capsule)
            if let o = outcome, o.correct, let g = o.grade {
                Label(String(format: "%.1f 秒　%@", o.seconds, g.label), systemImage: "bolt.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(g == .slow ? Color.hex(0xD9801A) : Color.hex(0x1E9E86))
                    .transition(.scale.combined(with: .opacity))
            }
            Spacer()
        }
        .foregroundStyle(theme.ink.opacity(0.75))
        .padding(.top, 10)
    }

    @ViewBuilder
    private func exerciseBody(_ ex: Exercise) -> some View {
        switch ex.kind {
        case .intro:
            if let item = ex.item { IntroCard(item: item) }
        case .wordIntro:
            if let w = ex.vocab { WordIntroCard(word: w) }
        case .recall, .wordSpell:
            SpellExercise(exercise: ex, outcome: outcome, hints: session.hints, text: $text,
                          onKey: { session.noteKeystroke() },
                          submit: { session.submit(text) })
        case .wordMeaning, .wordConfusion:
            if let w = ex.vocab {
                WordChoiceExercise(exercise: ex, word: w, outcome: outcome,
                                   choose: { session.choose($0) }, open: { wordDetail = $0 })
            }
        case .kanaToRomaji, .confusion:
            if let item = ex.item {
                ChoiceExercise(exercise: ex, item: item, outcome: outcome, choose: { session.choose($0) })
            }
        }
    }

    @ViewBuilder
    private func feedback(_ ex: Exercise, _ o: Outcome) -> some View {
        if let w = ex.vocab {
            VocabReveal(exercise: ex, word: w, outcome: o) { wordDetail = w }
        } else if let item = ex.item {
            KanaReveal(item: item, outcome: o) { detail = item }
        }
    }

    // MARK: Bottom bar

    @ViewBuilder
    private var bottomBar: some View {
        let green = Color.hex(0x1E9E86), red = Color.hex(0xEF4B3C)
        switch session.phase {
        case .groupDone:
            let missed = session.missedCount
            GlassActionBar(actions: missed > 0 ? [
                BarAction(id: "b", title: "拼错的 \(missed) 个", color: red) { session.spell(onlyMissed: true) },
                BarAction(id: "a", title: "拼全部 \(session.askedCount) 个", color: green, prominent: true) { session.spell(onlyMissed: false) },
            ] : [
                BarAction(id: "a", title: "拼全部 \(session.askedCount) 个", color: green, prominent: true) { session.spell(onlyMissed: false) },
            ], namespace: glass)
            .padding(.horizontal, missed > 0 ? 0 : 50)
        case .summary:
            GlassActionBar(actions: [
                BarAction(id: "b", title: "先到这里", color: theme.secondaryInk) { close() },
                BarAction(id: "a", title: "继续", color: green, prominent: true) { session.continueAfterSummary() },
            ], namespace: glass)
        case .dayDone:
            if session.canLearnMore {
                GlassActionBar(actions: [
                    BarAction(id: "b", title: "回首页", color: theme.secondaryInk) { close() },
                    BarAction(id: "a", title: "再学一组新的", color: green, prominent: true) { session.learnMore() },
                ], namespace: glass)
            } else {
                GlassActionBar(actions: [
                    BarAction(id: "a", title: "回首页", color: green, prominent: true) { close() },
                ], namespace: glass)
                .padding(.horizontal, 70)
            }
        case .feedback:
            GlassActionBar(actions: [
                BarAction(id: "a", title: "继续", color: green, prominent: true, icon: "arrow.right") { session.next() },
            ], namespace: glass)
            .padding(.horizontal, 70)
        case .question:
            if let ex = session.exercise {
                if ex.kind.isIntro {
                    GlassActionBar(actions: [
                        BarAction(id: "b", title: "已经会了", color: theme.secondaryInk) { session.acknowledgeIntro(alreadyKnown: true) },
                        BarAction(id: "a", title: "记住了", color: green, prominent: true) { session.acknowledgeIntro(alreadyKnown: false) },
                    ], namespace: glass)
                } else if ex.kind.isTyping {
                    GlassActionBar(actions: [
                        BarAction(id: "b", title: "不知道", color: red, icon: "xmark") { session.giveUp() },
                        BarAction(id: "h", title: "提示", color: Color.hex(0xE0A526), icon: "lightbulb") { session.hint() },
                        BarAction(id: "a", title: "确定", color: green, prominent: true, icon: "arrow.right") { session.submit(text) },
                    ], namespace: glass)
                } else {
                    GlassActionBar(actions: [
                        BarAction(id: "b", title: "不知道", color: red) { session.giveUp() },
                    ], namespace: glass)
                    .padding(.horizontal, 70)
                }
            }
        }
    }

    // MARK: Side effects

    private func onNewExercise() {
        text = ""
        guard let ex = session.exercise else { return }
        session.begin()
        switch ex.kind {
        case .intro, .wordIntro:
            if store.prefs.autoPlay { speakPrompt(delay: 300) }
        case .confusion where !ex.showGlyph:
            speakPrompt(delay: 250)
        case .wordConfusion where ex.dimension == .form:
            speakPrompt(delay: 250)
        default: break
        }
    }

    private func onPhase(_ phase: PracticePhase) {
        guard case .feedback(let o) = phase, let ex = session.exercise else { return }
        // the sound joins the answer card (unless the sound was the question and it was answered right)
        let heard = (ex.kind == .confusion && !ex.showGlyph) || (ex.kind == .wordConfusion && ex.dimension == .form)
        guard store.prefs.autoPlay, !heard || !o.correct else { return }
        if let v = ex.vocab { speak(v.speechText) } else if let item = ex.item { speak(item.speechText) }
    }

    private func speakPrompt(slow: Bool = false, delay: Int = 0) {
        guard let ex = session.exercise else { return }
        speak(ex.vocab?.speechText ?? ex.item?.speechText ?? "", slow: slow, delay: delay)
    }

    private func speak(_ s: String, slow: Bool = false, delay: Int = 0) {
        Task {
            if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
            Speaker.shared.speak(s, slow: slow)
        }
    }

    private func flushTime() {
        if let s = activeSince {
            store.addTime(min(Date.now.timeIntervalSince(s), 60 * 60))
            activeSince = nil
        }
    }
}

// MARK: - Progress dots

/// 「复习　3/10」 over a row of dots, one per item: green right, red wrong (coming back), orange
/// wrong then right; the one on screen is ringed.
struct GroupProgressView: View {
    let session: PracticeSession
    @Environment(\.theme) private var theme

    var body: some View {
        let p = session.progress
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(session.stageLabel)
                Spacer()
                Text("\(p.cleared)/\(p.total)")
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(theme.secondaryInk)
            HStack(spacing: 4) {
                ForEach(Array(p.dots.enumerated()), id: \.offset) { _, d in
                    Capsule()
                        .fill(color(d.state))
                        .frame(height: 6)
                        .frame(maxWidth: .infinity)
                        .overlay {
                            if d.current { Capsule().strokeBorder(theme.ink.opacity(0.75), lineWidth: 1.5).padding(-2) }
                        }
                }
            }
            .animation(.smooth(duration: 0.3), value: p.dots)
        }
        .padding(.top, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(session.stageLabel) \(p.cleared)/\(p.total)")
    }

    private func color(_ s: ProgressDot.State) -> Color {
        switch s {
        case .todo: theme.ink.opacity(0.14)
        case .seen: theme.ink.opacity(0.7)
        case .right: Color.hex(0x1E9E86)
        case .wrong: Color.hex(0xEF4B3C)
        case .fixed: Color.hex(0xE0A526)
        case .skipped: theme.ink.opacity(0.32)
        }
    }
}

// MARK: - New kana

struct IntroCard: View {
    let item: KanaItem
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .lastTextBaseline, spacing: 18) {
                KanaGlyph(text: item.kana, size: 120)
                Text(item.romaji)
                    .font(.system(size: 40, weight: .regular, design: .rounded))
                    .foregroundStyle(theme.accent)
            }
            HStack(spacing: 8) {
                SpeakerPill(item: item, showRomaji: false)
                Text("\(item.script.label)　\(item.row)　\(item.group.label)")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(theme.secondaryInk)
            }
            VStack(alignment: .leading, spacing: 14) {
                if !item.origin.isEmpty {
                    HStack(spacing: 14) {
                        Text(item.origin).font(KanaFont.mincho(40)).foregroundStyle(theme.ink.opacity(0.35))
                        Image(systemName: "arrow.right").foregroundStyle(theme.secondaryInk)
                        Text(item.kana).font(KanaFont.font(store.prefs.fontStyle, size: 40))
                        Spacer()
                        Text("字源").font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
                    }
                    .foregroundStyle(theme.ink)
                }
                if !item.mnemonic.isEmpty {
                    Label(item.mnemonic, systemImage: "lightbulb")
                        .font(.system(size: 15))
                }
                Label(item.tip, systemImage: "mouth")
                    .font(.system(size: 15))
                    .fixedSize(horizontal: false, vertical: true)
                if let w = item.words.first {
                    Divider().opacity(0.4)
                    ExampleWordRow(word: w, kana: item.kana)
                }
            }
            .foregroundStyle(theme.ink.opacity(0.88))
            .contentCard(theme, padding: 18)
        }
    }
}

/// An example word with the kana highlighted; tap to hear it.
struct ExampleWordRow: View {
    let word: ExampleWord
    let kana: String
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        Button { Speaker.shared.speak(word.w) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(highlighted(word.w, kana, accent: theme.accent))
                    .font(KanaFont.font(store.prefs.fontStyle, size: 22, bold: false))
                if word.s != word.w { Text(word.s).font(.system(size: 15)).foregroundStyle(theme.secondaryInk) }
                Spacer()
                Text(word.m).font(.system(size: 15))
                Image(systemName: "speaker.wave.2").font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Choosing (kana → reading, and mix-up drills)

struct ChoiceExercise: View {
    let exercise: Exercise
    let item: KanaItem
    let outcome: Outcome?
    let choose: (Choice) -> Void
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            prompt
            options
        }
    }

    @ViewBuilder
    private var prompt: some View {
        if exercise.kind == .confusion {
            VStack(alignment: .leading, spacing: 10) {
                if exercise.showGlyph {
                    KanaGlyph(text: item.kana, size: 120)
                } else {
                    SpeakButton(text: item.speechText).frame(maxWidth: .infinity)
                }
                Text("之前混淆过的组合，仔细看清楚再选。")
                    .font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
            }
        } else {
            KanaGlyph(text: item.kana, size: 130)
        }
    }

    @ViewBuilder
    private var options: some View {
        let ex = exercise
        GlassEffectContainer(spacing: 12) {
            if ex.optionsAreGlyphs {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: ex.options.count == 3 ? 3 : 2),
                          spacing: 14) {
                    ForEach(ex.options) { button($0, glyph: true) }
                }
            } else {
                VStack(spacing: 12) { ForEach(ex.options) { button($0, glyph: false) } }
            }
        }
    }

    private func button(_ c: Choice, glyph: Bool) -> some View {
        let state = optionState(c)
        let tint: Color? = switch state {
        case .right: Color.hex(0x1E9E86).opacity(0.45)
        case .wrong: Color.hex(0xEF4B3C).opacity(0.45)
        case .none: nil
        }
        return Button { choose(c) } label: {
            Group {
                if glyph {
                    Text(c.label)
                        .font(KanaFont.font(store.prefs.fontStyle, size: c.label.count > 1 ? 36 : 46))
                        .frame(maxWidth: .infinity)
                        .frame(height: 100)
                } else {
                    HStack {
                        Text(c.label).font(.system(size: 28, weight: .regular, design: .rounded))
                        Spacer()
                        if state == .right { Image(systemName: "checkmark").font(.title3.bold()) }
                        if state == .wrong { Image(systemName: "xmark").font(.title3.bold()) }
                    }
                    .padding(.horizontal, 24)
                    .frame(height: 66)
                }
            }
            .foregroundStyle(theme.ink)
            .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(tint).interactive(), in: .rect(cornerRadius: 22, style: .continuous))
        .allowsHitTesting(outcome == nil)
    }

    private enum OptState { case none, right, wrong }

    private func optionState(_ c: Choice) -> OptState {
        guard let outcome else { return .none }
        if c.correct { return .right }
        if outcome.chosenID == c.id { return .wrong }
        return .none
    }
}

struct SpeakButton: View {
    let text: String
    @Environment(\.theme) private var theme

    var body: some View {
        Button {
            Speaker.shared.speak(text)
        } label: {
            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 40))
                .foregroundStyle(theme.accent)
                .frame(width: 120, height: 120)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .padding(.top, 10)
    }
}

// MARK: - Spelling

/// 拼写: type the reading in romaji. A kana shows its glyph; a word shows its meaning (and its
/// kanji, when it has some; a kana word would give its own answer away).
struct SpellExercise: View {
    let exercise: Exercise
    let outcome: Outcome?
    let hints: Int
    @Binding var text: String
    let onKey: () -> Void
    let submit: () -> Void
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            prompt
            if hints > 0, outcome == nil, let h = hintText {
                Label(h, systemImage: "lightbulb.fill")
                    .font(.system(size: 22, weight: .regular, design: .rounded))
                    .foregroundStyle(Color.hex(0xC98A12))
                    .transition(.opacity)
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

    @ViewBuilder
    private var prompt: some View {
        if let w = exercise.vocab {
            VStack(alignment: .leading, spacing: 8) {
                if w.hasKanji {
                    WordHeading(word: w, size: 72, showReading: false)
                    Text(w.meaning)
                        .font(.system(size: 19, weight: .regular))
                        .foregroundStyle(theme.ink.opacity(0.75))
                    caption("怎么读？用罗马音输入")
                } else {
                    Text(w.meaning)
                        .font(.system(size: 32, weight: .regular))
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    caption("用日语怎么说？用罗马音输入（\(w.posLabel)）")
                }
            }
        } else if let item = exercise.item {
            VStack(alignment: .leading, spacing: 8) {
                KanaGlyph(text: item.kana, size: 130)
                caption("用罗马音输入读音")
            }
        }
    }

    /// One more character of the answer per 💡
    private var hintText: String? {
        if let w = exercise.vocab {
            let r = Array(w.reading)
            let n = min(hints, r.count)
            return String(r.prefix(n)) + String(repeating: "＿", count: r.count - n)
        }
        if let item = exercise.item {
            let r = Array(item.romaji)
            let n = min(hints, r.count)
            return String(r.prefix(n)) + String(repeating: "_", count: r.count - n)
        }
        return nil
    }

    private func caption(_ s: String) -> some View {
        Text(s).font(.system(size: 14, weight: .regular)).foregroundStyle(theme.secondaryInk)
    }

    private var tint: Color? {
        guard let o = outcome else { return nil }
        return (o.correct ? Color.hex(0x1E9E86) : Color.hex(0xEF4B3C)).opacity(0.4)
    }
}

// MARK: - Answer card (kana)

/// After every kana answer: the kana and its reading, the mix-up if there was one, the memory aid
/// and an example word.
struct KanaReveal: View {
    let item: KanaItem
    let outcome: Outcome
    let more: () -> Void
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let other = outcome.confusedWith {
                HStack(spacing: 0) {
                    column(item, highlight: true)
                    Image(systemName: "arrow.left.arrow.right").foregroundStyle(theme.secondaryInk)
                    column(other, highlight: false)
                }
                Text("已把「\(item.kana)」和「\(other.kana)」记为易混淆组合，可以在统计里专门练。")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.secondaryInk)
            } else {
                HStack(alignment: .center, spacing: 14) {
                    Image(systemName: outcome.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(outcome.correct ? Color.hex(0x1E9E86) : Color.hex(0xEF4B3C))
                    Text(item.kana).font(KanaFont.font(store.prefs.fontStyle, size: 52))
                    Text(item.romaji).font(.system(size: 30, design: .rounded)).foregroundStyle(theme.accent)
                    Spacer()
                    Button { Speaker.shared.speak(item.speechText) } label: {
                        Image(systemName: "speaker.wave.2.fill").padding(10)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                }
                .foregroundStyle(theme.ink)
            }
            if !outcome.correct, let typed = outcome.typed {
                Text("你的答案：\(typed)").font(.system(size: 14)).foregroundStyle(Color.hex(0xEF4B3C))
            }
            if !item.mnemonic.isEmpty {
                Label(item.mnemonic, systemImage: "lightbulb").font(.system(size: 15))
            }
            if let w = item.words.first {
                ExampleWordRow(word: w, kana: item.kana)
            }
            Button(action: more) {
                Label("查看详情", systemImage: "info.circle").font(.system(size: 14, weight: .regular))
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.accent)
        }
        .foregroundStyle(theme.ink.opacity(0.88))
        .contentCard(theme, padding: 18)
        .transition(.opacity.combined(with: .offset(y: 12)))
    }

    private func column(_ k: KanaItem, highlight: Bool) -> some View {
        Button { Speaker.shared.speak(k.speechText) } label: {
            VStack(spacing: 2) {
                Text(k.kana).font(KanaFont.font(store.prefs.fontStyle, size: 50))
                Text(k.romaji).font(.system(size: 18, design: .rounded))
                    .foregroundStyle(highlight ? theme.accent : theme.secondaryInk)
            }
            .foregroundStyle(theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(highlight ? theme.accent.opacity(0.12) : .clear, in: .rect(cornerRadius: 16))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Group done

/// 本组复习完成 — how the group went, and the offer to spell (the buttons are in the bottom bar,
/// → on top skips to the summary).
struct GroupDoneView: View {
    let session: PracticeSession
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(session.groupDoneTitle)
                        .font(KanaFont.mincho(34, bold: true))
                        .foregroundStyle(theme.ink)
                    Text(session.missedCount == 0 ? "全部答对了。拼一拼读音，记得更牢。"
                                                  : "答错 \(session.missedCount) 个。拼一拼读音，加强记忆。")
                        .font(.system(size: 15))
                        .foregroundStyle(theme.secondaryInk)
                }
                .padding(.top, 24)

                HStack(spacing: 12) {
                    count("答对", session.rightCount, Color.hex(0x1E9E86))
                    count("答错", session.missedCount, Color.hex(0xEF4B3C))
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(session.items.filter { $0.result != .skipped }) { it in
                        Text(shortLabel(it))
                            .font(KanaFont.font(store.prefs.fontStyle, size: it.kana != nil ? 26 : 17))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .foregroundStyle(theme.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .padding(.horizontal, 4)
                            .background(resultColor(it.result).opacity(0.16), in: .rect(cornerRadius: 12, style: .continuous))
                    }
                }
                .contentCard(theme, padding: 12)

                Text("拼写只是加强记忆，跳过也没关系。")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.secondaryInk)
            }
            .padding(.horizontal, 24)
        }
        .scrollIndicators(.hidden)
        .transition(.opacity)
    }

    private func count(_ title: String, _ n: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
            Text("\(n)").font(.system(size: 34, weight: .semibold, design: .rounded)).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentCard(theme, padding: 14)
    }
}

private func shortLabel(_ it: GroupItem) -> String {
    if let k = it.kana { return k.kana }
    if let w = it.word { return w.written }
    if let p = it.pair, p.count == 2 { return "\(confusionLabel(p[0]))⇄\(confusionLabel(p[1]))" }
    return it.id
}

private func resultColor(_ r: ItemResult) -> Color {
    switch r {
    case .right: Color.hex(0x1E9E86)
    case .missed: Color.hex(0xEF4B3C)
    case .recovered: Color.hex(0xE0A526)
    case .pending, .skipped: .gray
    }
}

// MARK: - Summary

/// 小结 — each item of the group with how it went, then today's count and what's left.
struct GroupSummaryView: View {
    let session: PracticeSession
    let openKana: (KanaItem) -> Void
    let openWord: (Vocab) -> Void
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("小结")
                    .font(KanaFont.mincho(34, bold: true))
                    .foregroundStyle(theme.ink)
                    .padding(.top, 20)

                VStack(spacing: 0) {
                    ForEach(Array(session.items.enumerated()), id: \.element.id) { i, it in
                        if i > 0 { Divider().opacity(0.35) }
                        row(it)
                    }
                }
                .contentCard(theme, padding: 6)

                Text(session.summaryNote)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.ink.opacity(0.8))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .transition(.opacity)
    }

    private func row(_ it: GroupItem) -> some View {
        let (label, color) = status(it)
        return HStack(spacing: 12) {
            Button { speak(it) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if let k = it.kana {
                        Text(k.kana).font(KanaFont.font(store.prefs.fontStyle, size: 30))
                        Text(k.romaji).font(.system(size: 15, design: .rounded)).foregroundStyle(theme.secondaryInk)
                    } else if let w = it.word {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(w.written).font(KanaFont.font(store.prefs.fontStyle, size: 22))
                                if w.reading != w.written {
                                    Text(w.reading).font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
                                }
                            }
                            Text(w.meaning).font(.system(size: 13)).foregroundStyle(theme.secondaryInk).lineLimit(1)
                        }
                    } else {
                        Text(shortLabel(it)).font(KanaFont.font(store.prefs.fontStyle, size: 22))
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(theme.ink)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(color)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(color.opacity(0.13), in: .capsule)
            if it.kana != nil || it.word != nil {
                Button { open(it) } label: {
                    Image(systemName: "info.circle").font(.system(size: 17)).foregroundStyle(theme.secondaryInk)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查看详情")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func status(_ it: GroupItem) -> (String, Color) {
        let green = Color.hex(0x1E9E86), red = Color.hex(0xEF4B3C)
        switch it.result {
        case .skipped: return ("已斩", theme.secondaryInk)
        case .pending: return ("没答", theme.secondaryInk)
        case .right:
            switch session.kind {
            case .review: return ("复习完成", green)
            case .new: return ("新学会", green)
            case .weak, .confusion: return ("答对了", green)
            }
        case .missed, .recovered:
            switch session.kind {
            case .review: return ("忘了", red)
            case .new: return ("还不熟", red)
            case .weak, .confusion: return ("答错了", red)
            }
        }
    }

    private func speak(_ it: GroupItem) {
        if let k = it.kana { Speaker.shared.speak(k.speechText) } else if let w = it.word { Speaker.shared.speak(w.speechText) }
    }

    private func open(_ it: GroupItem) {
        if let k = it.kana { openKana(k) } else if let w = it.word { openWord(w) }
    }
}

// MARK: - Day done

/// 今日完成
struct DayDoneView: View {
    let session: PracticeSession
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let t = store.today
        let accuracy: Int? = t.reviewed == 0 ? nil : Int((Double(t.correct) / Double(t.reviewed) * 100).rounded())
        VStack(alignment: .leading, spacing: 22) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 54))
                .foregroundStyle(Color.hex(0x1E9E86))
            VStack(alignment: .leading, spacing: 8) {
                Text(session.focus == .auto ? "今日完成" : "练完了")
                    .font(KanaFont.mincho(36, bold: true))
                    .foregroundStyle(theme.ink)
                Text(session.focus == .auto ? "今天要复习的和要学的都完成了，明天见。" : "这一轮能练的都练过了。")
                    .font(.system(size: 15))
                    .foregroundStyle(theme.secondaryInk)
            }
            HStack(spacing: 12) {
                metric("复习", "\(store.reviewedUnitsToday)", "个")
                metric("新学", "\(store.learnedUnitsToday)", "个")
                metric("正确率", accuracy.map { "\($0)" } ?? "–", "%")
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 40)
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.opacity)
    }

    private func metric(_ title: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 28, weight: .semibold, design: .rounded)).foregroundStyle(theme.ink)
                Text(unit).font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentCard(theme, padding: 14)
    }
}
