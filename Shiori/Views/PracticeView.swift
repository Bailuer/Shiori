import SwiftUI

/// The practice screen. Laid out like Apple Music's Now Playing: blurred photo backdrop,
/// a close chevron, a scrubber-style progress bar, and controls in one glass capsule.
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
            scrubber
            if session.exercise != nil && session.phase != .checkpoint && session.phase != .empty { tools }
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private var scrubber: some View {
        let done = session.roundAnswers
        let total = session.roundSize
        return VStack(spacing: 5) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(theme.ink.opacity(0.14))
                    Capsule().fill(theme.ink.opacity(0.75))
                        .frame(width: max(6, g.size.width * min(1, Double(done) / Double(max(total, 1)))))
                }
            }
            .frame(height: 6)
            HStack {
                Text("\(done)")
                Spacer()
                Text("还剩 \(max(0, total - done))")
            }
            .font(.system(size: 11, weight: .regular, design: .rounded).monospacedDigit())
            .foregroundStyle(theme.secondaryInk)
            .contentTransition(.numericText())
        }
        .padding(.top, 14)
    }

    private var tools: some View {
        let id = session.exercise?.unitID ?? ""
        let starred = store.starred.contains(id)
        return HStack(spacing: 0) {
            toolButton { store.toggleStar(id) } label: {
                Image(systemName: starred ? "star.fill" : "star")
                    .foregroundStyle(starred ? Color.yellow : theme.ink)
            }
            toolButton { session.master() } label: {
                Text("斬").font(KanaFont.mincho(19, bold: true))
            }
            .accessibilityLabel("已经会了")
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
        case .checkpoint:
            CheckpointView(session: session)
        case .empty:
            EmptyPracticeView(session: session)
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
            if let d = ex.dimension {
                Label(d.label, systemImage: d.icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.accent)
            }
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
        if let w = ex.vocab {
            WordExerciseBody(exercise: ex, word: w, outcome: outcome, text: $text,
                             onKey: { session.noteKeystroke() },
                             submit: { session.submit(text) },
                             choose: { session.choose($0) },
                             open: { wordDetail = $0 })
        } else if let item = ex.item {
            switch ex.kind {
            case .intro:
                IntroCard(item: item)
            case .recall, .wordReading:
                TypingExercise(exercise: ex, item: item, outcome: outcome, text: $text,
                               onKey: { session.noteKeystroke() },
                               submit: { session.submit(text) })
            default:
                ChoiceExercise(exercise: ex, item: item, outcome: outcome, choose: { session.choose($0) })
            }
        }
    }

    @ViewBuilder
    private func feedback(_ ex: Exercise, _ o: Outcome) -> some View {
        if let w = ex.vocab {
            VocabReveal(exercise: ex, word: w, outcome: o) { wordDetail = w }
        } else if let item = ex.item {
            if let word = ex.word, ex.kind == .wordReading || ex.kind == .dictation {
                WordReveal(word: word, focus: item, outcome: o)
            } else if !o.correct {
                MistakeCard(item: item, confusedWith: o.confusedWith, typed: o.typed) { detail = item }
            }
        }
    }

    // MARK: Bottom bar

    @ViewBuilder
    private var bottomBar: some View {
        let green = Color.hex(0x1E9E86), red = Color.hex(0xEF4B3C)
        switch session.phase {
        case .checkpoint:
            GlassActionBar(actions: [
                BarAction(id: "b", title: "结束", color: theme.secondaryInk) { close() },
                BarAction(id: "a", title: "继续", color: green, prominent: true) { session.continueAfterCheckpoint() },
            ], namespace: glass)
        case .empty:
            TimelineView(.periodic(from: .now, by: 15)) { _ in
                // a ten-minute check came due while this screen was open → carry on with it
                let ready = (session.waitingSteps.next ?? .distantFuture) <= .now
                GlassActionBar(actions: [
                    BarAction(id: "b", title: "回首页", color: theme.secondaryInk) { close() },
                    ready ? BarAction(id: "a", title: "继续", color: green, prominent: true) { session.continueAfterCheckpoint() }
                          : BarAction(id: "a", title: "再学 5 个新的", color: green, prominent: true) { session.allowMoreNew() },
                ], namespace: glass)
            }
        case .feedback(let o):
            if let ex = session.exercise, session.waitsForNext(ex, o) {
                GlassActionBar(actions: [
                    BarAction(id: "a", title: "下一题", color: green, prominent: true) { session.next() },
                ], namespace: glass)
                .padding(.horizontal, 70)
            }
        case .question:
            if let ex = session.exercise {
                switch ex.kind {
                case .intro, .wordIntro:
                    GlassActionBar(actions: [
                        BarAction(id: "b", title: "已经会了", color: theme.secondaryInk) { session.acknowledgeIntro(alreadyKnown: true) },
                        BarAction(id: "a", title: "记住了", color: green, prominent: true) { session.acknowledgeIntro(alreadyKnown: false) },
                    ], namespace: glass)
                case .recall, .wordReading, .wordReadingInput:
                    GlassActionBar(actions: [
                        BarAction(id: "b", title: "不知道", color: red) { session.giveUp() },
                        BarAction(id: "a", title: "确定", color: green, prominent: true) { session.submit(text) },
                    ], namespace: glass)
                default:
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
        case .listening, .dictation, .wordListening, .wordForm:
            speakPrompt(delay: 250)
        case .confusion where !ex.showGlyph:
            speakPrompt(delay: 250)
        case .wordConfusion where ex.dimension == .form:
            speakPrompt(delay: 250)
        default: break
        }
    }

    private func onPhase(_ phase: PracticePhase) {
        guard case .feedback(let o) = phase, let ex = session.exercise else { return }
        if let v = ex.vocab {
            // the sound joins the picture once the answer is in (unless the sound was the question)
            let heard = ex.kind == .wordListening || ex.kind == .wordForm || (ex.kind == .wordConfusion && ex.dimension == .form)
            if store.prefs.autoPlay && (!heard || !o.correct) { speak(v.speechText) }
        } else if let w = ex.word, ex.kind == .wordReading || ex.kind == .dictation {
            if store.prefs.autoPlay || ex.kind == .wordReading { speak(w.w) }
        } else if !o.correct, store.prefs.autoPlay, let item = ex.item {
            speak(item.speechText)
        }
    }

    private func speakPrompt(slow: Bool = false, delay: Int = 0) {
        guard let ex = session.exercise else { return }
        speak(ex.vocab?.speechText ?? ex.word.map(\.w) ?? ex.item?.speechText ?? "", slow: slow, delay: delay)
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

// MARK: - 01 Intro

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
                    Button { Speaker.shared.speak(w.w) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(highlighted(w.w, item.kana, accent: theme.accent))
                                .font(KanaFont.font(store.prefs.fontStyle, size: 22, bold: false))
                            if w.s != w.w { Text(w.s).font(.system(size: 15)).foregroundStyle(theme.secondaryInk) }
                            Spacer()
                            Text(w.m).font(.system(size: 15))
                            Image(systemName: "speaker.wave.2").font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .foregroundStyle(theme.ink.opacity(0.88))
            .contentCard(theme, padding: 18)
        }
    }
}

// MARK: - Choice exercises (02 識別, reverse, listening, confusion, counterpart, dictation)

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
        let ex = exercise
        switch ex.kind {
        case .listening, .dictation:
            VStack(spacing: 10) {
                SpeakButton(text: ex.word?.w ?? item.speechText)
                Text(ex.kind == .dictation ? "听到的是哪个单词？" : "听到的是哪个假名？")
                    .font(.system(size: 14)).foregroundStyle(theme.secondaryInk)
            }
            .frame(maxWidth: .infinity)
        case .romajiToKana:
            VStack(alignment: .leading, spacing: 6) {
                Text(item.romaji)
                    .font(.system(size: 72, weight: .regular, design: .rounded))
                    .foregroundStyle(theme.ink)
                Text("用\(item.script.label)怎么写？")
                    .font(.system(size: 15, weight: .regular)).foregroundStyle(theme.secondaryInk)
            }
        case .counterpart:
            VStack(alignment: .leading, spacing: 6) {
                KanaGlyph(text: item.kana, size: 110)
                Text("对应的\(ex.target?.script.label ?? "")是？")
                    .font(.system(size: 15, weight: .regular)).foregroundStyle(theme.secondaryInk)
            }
        case .confusion:
            VStack(alignment: .leading, spacing: 10) {
                if ex.showGlyph {
                    KanaGlyph(text: item.kana, size: 120)
                } else {
                    SpeakButton(text: item.speechText).frame(maxWidth: .infinity)
                }
                Text("之前混淆过的组合，仔细看清楚再选。")
                    .font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
            }
        default:
            KanaGlyph(text: item.kana, size: 130)
        }
    }

    @ViewBuilder
    private var options: some View {
        let ex = exercise
        GlassEffectContainer(spacing: 12) {
            if ex.kind == .dictation {
                VStack(spacing: 12) { ForEach(ex.options) { button($0, style: .word) } }
            } else if ex.optionsAreGlyphs {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: ex.options.count == 3 ? 3 : 2),
                          spacing: 14) {
                    ForEach(ex.options) { button($0, style: .glyph) }
                }
            } else {
                VStack(spacing: 12) { ForEach(ex.options) { button($0, style: .romaji) } }
            }
        }
    }

    private enum Style { case glyph, romaji, word }

    private func button(_ c: Choice, style: Style) -> some View {
        let state = optionState(c)
        let tint: Color? = switch state {
        case .right: Color.hex(0x1E9E86).opacity(0.45)
        case .wrong: Color.hex(0xEF4B3C).opacity(0.45)
        case .none: nil
        }
        return Button { choose(c) } label: {
            Group {
                switch style {
                case .glyph:
                    Text(c.label)
                        .font(KanaFont.font(store.prefs.fontStyle, size: c.label.count > 1 ? 36 : 46))
                        .frame(maxWidth: .infinity)
                        .frame(height: 100)
                case .romaji, .word:
                    HStack {
                        Text(c.label)
                            .font(style == .word ? KanaFont.font(store.prefs.fontStyle, size: 26, bold: false)
                                  : .system(size: 28, weight: .regular, design: .rounded))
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

// MARK: - Typing (03 想起, 04 読解)

struct TypingExercise: View {
    let exercise: Exercise
    let item: KanaItem
    let outcome: Outcome?
    @Binding var text: String
    let onKey: () -> Void
    let submit: () -> Void
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            if let w = exercise.word {
                VStack(alignment: .leading, spacing: 6) {
                    Text(w.w)
                        .font(KanaFont.font(store.prefs.fontStyle, size: w.w.count > 5 ? 52 : 68))
                        .foregroundStyle(theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text("用罗马音写出读音")
                        .font(.system(size: 14)).foregroundStyle(theme.secondaryInk)
                }
            } else {
                KanaGlyph(text: item.kana, size: 130)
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

            if let o = outcome, !o.correct, exercise.word == nil {
                Text(o.gaveUp ? "正确答案：\(item.romaji)" : "正确答案：\(item.romaji)（你的答案：\(o.typed ?? "")）")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(Color.hex(0xEF4B3C))
            }
        }
        .onAppear { focused = true }
    }

    private var tint: Color? {
        guard let o = outcome else { return nil }
        return (o.correct ? Color.hex(0x1E9E86) : Color.hex(0xEF4B3C)).opacity(0.4)
    }
}

// MARK: - Feedback

struct MistakeCard: View {
    let item: KanaItem
    let confusedWith: KanaItem?
    let typed: String?
    let more: () -> Void
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let other = confusedWith {
                HStack(spacing: 0) {
                    column(item, highlight: true)
                    Image(systemName: "arrow.left.arrow.right").foregroundStyle(theme.secondaryInk)
                    column(other, highlight: false)
                }
                Text("已把「\(item.kana)」和「\(other.kana)」记为易混淆组合，之后会集中练习。")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.secondaryInk)
            } else {
                HStack(alignment: .lastTextBaseline, spacing: 14) {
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
            if !item.mnemonic.isEmpty {
                Label(item.mnemonic, systemImage: "lightbulb").font(.system(size: 15))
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

/// After reading / hearing a word: kanji, meaning and a kana-by-kana breakdown.
struct WordReveal: View {
    let word: WordEntry
    let focus: KanaItem
    let outcome: Outcome
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: outcome.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(outcome.correct ? Color.hex(0x1E9E86) : Color.hex(0xEF4B3C))
                Text(word.romaji).font(.system(size: 24, weight: .regular, design: .rounded))
                Spacer()
                Button { Speaker.shared.speak(word.w) } label: {
                    Image(systemName: "speaker.wave.2.fill").padding(10)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
            }
            if !outcome.correct, let typed = outcome.typed {
                Text("你的答案：\(typed)").font(.system(size: 14)).foregroundStyle(Color.hex(0xEF4B3C))
            }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(word.written ?? word.w).font(KanaFont.mincho(40, bold: true))
                Text(word.m).font(.system(size: 18)).foregroundStyle(theme.ink.opacity(0.8))
            }
            HStack(spacing: 6) {
                ForEach(Array(word.parts.enumerated()), id: \.offset) { _, p in
                    VStack(spacing: 2) {
                        Text(p.kana).font(KanaFont.font(store.prefs.fontStyle, size: 22))
                        Text(p.romaji).font(.system(size: 11, design: .rounded)).foregroundStyle(theme.secondaryInk)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(p.id == focus.id ? theme.accent.opacity(0.16) : theme.ink.opacity(0.05),
                                in: .rect(cornerRadius: 10))
                }
            }
        }
        .foregroundStyle(theme.ink)
        .contentCard(theme, padding: 18)
        .transition(.opacity.combined(with: .offset(y: 12)))
    }
}

// MARK: - Checkpoint & empty

struct CheckpointView: View {
    let session: PracticeSession
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("告一段落").font(KanaFont.mincho(34, bold: true))
                    Text("可以继续，也可以先到这里。下一题会根据记忆状态自动安排。")
                        .font(.system(size: 14)).foregroundStyle(theme.secondaryInk)
                    WaitingStepsNote(session: session)
                }
                .foregroundStyle(theme.ink)
                .padding(.top, 20)

                let newWords = session.roundNew.filter { $0.hasPrefix("w:") }.count
                HStack(spacing: 12) {
                    metric("正确率", session.roundAccuracy.map { "\(Int(($0 * 100).rounded()))%" } ?? "–")
                    metric("平均反应", session.roundAverage.map { String(format: "%.1f 秒", $0) } ?? "–")
                    metric(newWords > 0 ? "新学" : "新假名", "\(session.roundNew.count)")
                }

                let kanaEntries = session.roundItems.filter { KanaLibrary.shared.item($0.id) != nil }
                let wordEntries = session.roundItems.compactMap { e in
                    VocabLibrary.shared.word(unit: e.id).map { (word: $0, clean: e.clean) }
                }
                if !wordEntries.isEmpty {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(wordEntries, id: \.word.id) { e in
                            WordChip(word: e.word, missed: !e.clean)
                                .onTapGesture { Speaker.shared.speak(e.word.speechText) }
                        }
                    }
                    .contentCard(theme, padding: 12)
                }
                if !kanaEntries.isEmpty {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                        ForEach(kanaEntries.indices, id: \.self) { i in
                            let entry = kanaEntries[i]
                            if let item = KanaLibrary.shared.item(entry.id) {
                                HeatCell(item: item, height: 64)
                                    .overlay(alignment: .bottomTrailing) {
                                        if !entry.clean {
                                            Circle().fill(Color.hex(0xEF4B3C)).frame(width: 7, height: 7).padding(6)
                                        }
                                    }
                                    .onTapGesture { Speaker.shared.speak(item.speechText) }
                            }
                        }
                    }
                    .contentCard(theme, padding: 12)
                }
                if session.roundConfusions > 0 {
                    Label("记录了 \(session.roundConfusions) 个易混淆组合", systemImage: "arrow.left.arrow.right")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(theme.ink.opacity(0.8))
                }
            }
            .padding(.horizontal, 24)
        }
        .scrollIndicators(.hidden)
        .transition(.opacity)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
            Text(value).font(.system(size: 26, weight: .regular, design: .rounded)).foregroundStyle(theme.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentCard(theme, padding: 14)
    }
}

struct EmptyPracticeView: View {
    let session: PracticeSession
    @Environment(\.theme) private var theme
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("今天的份完成了").font(KanaFont.mincho(32, bold: true)).foregroundStyle(theme.ink)
            Text("现在没有需要复习的假名或单词，也可以再多学几个新的。")
                .font(.system(size: 15)).foregroundStyle(theme.secondaryInk)
            WaitingStepsNote(session: session)
        }
        .padding(.horizontal, 28)
        .padding(.top, 40)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// New and just-forgotten items are checked again about ten minutes later; say so when a run stops before then.
struct WaitingStepsNote: View {
    let session: PracticeSession
    @Environment(\.theme) private var theme
    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { _ in
            let w = session.waitingSteps
            if w.count > 0, let next = w.next {
                let minutes = max(1, Int((next.timeIntervalSinceNow / 60).rounded(.up)))
                Label(next <= .now ? "还有 \(w.count) 个可以再考一次了" : "还有 \(w.count) 个约 \(minutes) 分钟后再考一次巩固",
                      systemImage: "clock")
                    .font(.system(size: 14))
                    .foregroundStyle(theme.accent)
            }
        }
    }
}
