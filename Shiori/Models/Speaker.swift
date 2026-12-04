import AVFoundation

/// Japanese text-to-speech. Picks the best installed ja-JP voice (Premium > Enhanced > Default).
/// All synthesizer work runs on a private serial queue so loading the speech engine never stalls the UI.
nonisolated final class Speaker: @unchecked Sendable {
    static let shared = Speaker()

    private let queue = DispatchQueue(label: "speaker", qos: .userInitiated)
    private let synth = AVSpeechSynthesizer()
    private let lock = NSLock()
    private var _rate: Float = 0.42
    private var _voice: AVSpeechSynthesisVoice?
    private var sessionActive = false

    var rate: Float {
        get { lock.withLock { _rate } }
        set { lock.withLock { _rate = newValue } }
    }

    var voice: AVSpeechSynthesisVoice? { lock.withLock { _voice } }

    private init() {
        queue.async { [self] in
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            loadVoice()
        }
    }

    private func loadVoice() {
        let ja = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "ja-JP" }
        let best = ja.max { Self.clarity($0) < Self.clarity($1) } ?? AVSpeechSynthesisVoice(language: "ja-JP")
        lock.withLock { _voice = best }
    }

    /// How clear a voice sounds. All non-downloaded voices report `.default` quality, but they differ a lot:
    /// compact Kyoko/Otoya are fine, super-compact is muffled, and Eloquence (Eddy, Flo, Grandma…) is robotic.
    private static func clarity(_ v: AVSpeechSynthesisVoice) -> Int {
        let id = v.identifier
        var score: Int
        switch v.quality {
        case .premium: score = 400
        case .enhanced: score = 300
        default:
            if id.contains("eloquence") || v.voiceTraits.contains(.isNoveltyVoice) { score = 0 }
            else if id.contains("super-compact") { score = 100 }
            else { score = 200 }
        }
        if v.voiceTraits.contains(.isPersonalVoice) { score -= 50 }
        if v.name.hasPrefix("Kyoko") { score += 2 } else if v.name.hasPrefix("O-ren") { score += 1 }
        return score
    }

    /// Re-scan installed voices (when returning to the app — the user may have downloaded a better one).
    func refreshVoice() { queue.async { [self] in loadVoice() } }

    /// Load the speech engine up front so the first real utterance is instant.
    func warmUp() {
        queue.async { [self] in
            activate()
            let u = AVSpeechUtterance(string: "あ")
            u.voice = voice
            u.volume = 0
            synth.speak(u)
        }
    }

    private func activate() {
        guard !sessionActive else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        sessionActive = true
    }

    var voiceDescription: String {
        guard let v = voice else { return "日本語の音声が見つかりません" }
        let q: String
        switch v.quality {
        case .premium: q = "プレミアム"
        case .enhanced: q = "拡張"
        default: q = "標準"
        }
        return "\(v.name)（\(q)）"
    }

    var hasHighQualityVoice: Bool {
        (voice?.quality.rawValue ?? 0) >= AVSpeechSynthesisVoiceQuality.enhanced.rawValue
    }

    func speak(_ text: String, slow: Bool = false) {
        let r = slow ? rate * 0.75 : rate
        queue.async { [self] in
            activate()
            if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
            let u = AVSpeechUtterance(string: text)
            u.voice = voice
            u.rate = r
            u.preUtteranceDelay = 0
            synth.speak(u)
        }
    }

    func stop() { queue.async { [self] in synth.stopSpeaking(at: .immediate) } }
}

// MARK: - Kana → romaji (Hepburn) for example words

nonisolated enum Romaji {
    private static let yoon: [String: String] = [
        "きゃ": "kya", "きゅ": "kyu", "きょ": "kyo", "しゃ": "sha", "しゅ": "shu", "しぇ": "she", "しょ": "sho",
        "ちゃ": "cha", "ちゅ": "chu", "ちぇ": "che", "ちょ": "cho", "にゃ": "nya", "にゅ": "nyu", "にょ": "nyo",
        "ひゃ": "hya", "ひゅ": "hyu", "ひょ": "hyo", "みゃ": "mya", "みゅ": "myu", "みょ": "myo",
        "りゃ": "rya", "りゅ": "ryu", "りょ": "ryo", "ぎゃ": "gya", "ぎゅ": "gyu", "ぎょ": "gyo",
        "じゃ": "ja", "じゅ": "ju", "じぇ": "je", "じょ": "jo", "ぢゃ": "ja", "ぢゅ": "ju", "ぢょ": "jo",
        "びゃ": "bya", "びゅ": "byu", "びょ": "byo", "ぴゃ": "pya", "ぴゅ": "pyu", "ぴょ": "pyo",
        "ふぁ": "fa", "ふぃ": "fi", "ふぇ": "fe", "ふぉ": "fo", "ふゅ": "fyu", "てぃ": "ti", "でぃ": "di",
        "とぅ": "tu", "どぅ": "du", "でゅ": "dyu", "うぃ": "wi", "うぇ": "we", "うぉ": "wo", "つぁ": "tsa",
        "ゔぁ": "va", "ゔぃ": "vi", "ゔぇ": "ve", "ゔぉ": "vo", "いぇ": "ye", "つぃ": "tsi", "てゅ": "tyu",
    ]
    private static let single: [Character: String] = [
        "あ": "a", "い": "i", "う": "u", "え": "e", "お": "o", "か": "ka", "き": "ki", "く": "ku", "け": "ke", "こ": "ko",
        "さ": "sa", "し": "shi", "す": "su", "せ": "se", "そ": "so", "た": "ta", "ち": "chi", "つ": "tsu", "て": "te", "と": "to",
        "な": "na", "に": "ni", "ぬ": "nu", "ね": "ne", "の": "no", "は": "ha", "ひ": "hi", "ふ": "fu", "へ": "he", "ほ": "ho",
        "ま": "ma", "み": "mi", "む": "mu", "め": "me", "も": "mo", "や": "ya", "ゆ": "yu", "よ": "yo",
        "ら": "ra", "り": "ri", "る": "ru", "れ": "re", "ろ": "ro", "わ": "wa", "を": "o", "ん": "n",
        "が": "ga", "ぎ": "gi", "ぐ": "gu", "げ": "ge", "ご": "go", "ざ": "za", "じ": "ji", "ず": "zu", "ぜ": "ze", "ぞ": "zo",
        "だ": "da", "ぢ": "ji", "づ": "zu", "で": "de", "ど": "do", "ば": "ba", "び": "bi", "ぶ": "bu", "べ": "be", "ぼ": "bo",
        "ぱ": "pa", "ぴ": "pi", "ぷ": "pu", "ぺ": "pe", "ぽ": "po", "ゔ": "vu",
        "ぁ": "a", "ぃ": "i", "ぅ": "u", "ぇ": "e", "ぉ": "o", "ゃ": "ya", "ゅ": "yu", "ょ": "yo", "ゎ": "wa",
    ]

    /// Katakana → hiragana (ー kept)
    static func toHiragana(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.map { u in
            (0x30A1...0x30F6).contains(u.value) ? Unicode.Scalar(u.value - 0x60)! : u
        }))
    }

    /// Canonical form for comparing typed romaji: accepts Kunrei/IME spellings (si, tu, hu, sya…),
    /// "-" for long vowels, n' / nn for ん. Applied to both the typed answer and the expected reading.
    static func normalize(_ input: String) -> String {
        var out = ""
        for ch in input.lowercased() {
            if ch == " " || ch == "'" || ch == "’" { continue }
            if ch == "-" || ch == "ー" || ch == "ｰ" {
                if let v = out.last, "aiueo".contains(v) { out.append(v) }
                continue
            }
            out.append(ch)
        }
        let rules: [(String, String)] = [
            ("(?<![sc])hu", "fu"), ("(?<![sc])si", "shi"), ("(?<![sc])ti", "chi"), ("tu", "tsu"),
            ("zi", "ji"), ("sy([aueo])", "sh$1"), ("(?:ty|cy)([aueo])", "ch$1"), ("(?:zy|jy)([aueo])", "j$1"),
            ("cch", "tch"), ("n{3,}", "nn"), ("nn(?=[^aiueoyn]|$)", "n"),
        ]
        for (pattern, template) in rules {
            out = out.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        return out
    }

    static func convert(_ text: String) -> String {
        let chars = Array(toHiragana(text))
        var out = ""
        var i = 0
        var geminate = false
        var prevN = false
        while i < chars.count {
            let c = chars[i]
            if c == "っ" { geminate = true; i += 1; continue }
            if c == "ー" {
                if let last = out.last, "aeiou".contains(last) { out.append(last) }
                i += 1; prevN = false; continue
            }
            var p: String
            if i + 1 < chars.count, let y = yoon[String([c, chars[i + 1]])] {
                p = y; i += 2
            } else if let s = single[c] {
                p = s; i += 1
            } else {
                out.append(c); i += 1; geminate = false; prevN = false; continue
            }
            if geminate {
                p = (p.hasPrefix("ch") ? "t" : String(p.first!)) + p
                geminate = false
            }
            // Hepburn: ん before a vowel or y is written n'
            if prevN, let f = p.first, "aiueoy".contains(f) { out.append("'") }
            prevN = (c == "ん")
            out += p
        }
        return out
    }
}
