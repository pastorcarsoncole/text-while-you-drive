import Foundation

// DictationCore — the pure state machine at the heart of VoicePerfect
// build 43. No AVFoundation, no Speech, no UI: just phases, a
// generation id, and the retry budget. It is deliberately testable
// on its own (Tests/DictationCoreTests.swift, run on the Codemagic
// Mac before every build).
//
// The one rule that replaces builds 28–42 (see
// BUILD42-FORENSIC-2026-12-10.md): every dictation session carries a
// generation id, every callback captures its generation, and a
// callback whose generation is stale is a no-op. Teardown therefore
// never waits for a dead task's handler to confirm anything — it
// bumps the generation, nils its own state, and is done. If Apple's
// handler fires late, or never fires at all, nothing in this app
// cares.

struct DictationCore {
    enum Phase: Equatable {
        case idle
        case starting
        case listening
        case stopping
        case failed
    }

    enum DeadlineAction: Equatable {
        case ignore          // stale generation, or nothing was pending
        case retry(Int)      // tear down and start clean with this generation
        case giveUp          // retry budget spent: plain-words failure
    }

    private(set) var phase: Phase = .idle
    private(set) var generation: Int = 0
    private(set) var attempts: Int = 0
    let maxAttempts: Int = 2   // first try + ONE clean retry, never a loop

    /// A tap always wins. Whatever was happening before, a new session
    /// starts with a fresh generation, so every callback from the old
    /// session is stale from this instant.
    mutating func beginSession() -> Int {
        attempts = 1
        generation += 1
        phase = .starting
        return generation
    }

    /// Is a callback carrying `g` still allowed to touch anything?
    func isCurrent(_ g: Int) -> Bool {
        return g == generation && phase != .idle && phase != .failed
    }

    /// Engine is running. Only the current generation may say so.
    mutating func engineRunning(_ g: Int) -> Bool {
        guard isCurrent(g), phase == .starting else { return false }
        phase = .listening
        return true
    }

    /// The user tapped stop. We allow a short, bounded grace for the
    /// last words, then teardown happens unconditionally — the grace
    /// timer does not ask the task's permission.
    mutating func beginStopping(_ g: Int) -> Bool {
        guard isCurrent(g), phase == .listening || phase == .starting else { return false }
        phase = .stopping
        return true
    }

    /// The 2-second start deadline, or the buffer heartbeat, was
    /// missed. No phase is exempt — "starting" is exactly the phase
    /// the watchdog exists for. One clean retry, then an honest
    /// failure. Never another wait.
    mutating func deadlineMissed(_ g: Int) -> DeadlineAction {
        guard isCurrent(g), phase == .starting || phase == .listening else { return .ignore }
        if attempts < maxAttempts {
            attempts += 1
            generation += 1
            phase = .starting
            return .retry(generation)
        }
        generation += 1
        phase = .failed
        return .giveUp
    }

    /// A session that has been listening healthily for a while earns
    /// its retry back, so a buffer death ten minutes into a long
    /// message still gets one clean restart.
    mutating func noteHealthy() {
        if phase == .listening { attempts = 1 }
    }

    /// Synchronous, unconditional, idempotent. Bumping the generation
    /// is what makes late callbacks harmless; the controller nils the
    /// engine/request/task itself in the same breath.
    mutating func teardown() {
        generation += 1
        phase = .idle
        attempts = 0
    }

    mutating func fail() {
        generation += 1
        phase = .failed
        attempts = 0
    }
}

// MARK: - FIX IT UP (optional, after dictation, never destructive)
// Plain on-phone tidying only: capitals, spacing, a full stop at the
// end. It never rewrites your words, and UNDO always brings the
// original straight back.

enum TextCleanup {
    static func fixUp(_ input: String) -> String {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return s }
        s = s.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: " +([,.!?;:])", with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: "([,.!?;:])([A-Za-z])", with: "$1 $2", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\bi\\b", with: "I", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\bi'(m|ll|ve|d)\\b", with: "I'$1", options: .regularExpression)

        var chars = Array(s)
        var capitalizeNext = true
        for i in chars.indices {
            let c = chars[i]
            if c.isLetter {
                if capitalizeNext {
                    if let up = String(c).uppercased().first { chars[i] = up }
                    capitalizeNext = false
                }
            } else if ".!?".contains(c) {
                // A sentence end, not a decimal point.
                if i > 0 && chars[i - 1].isLetter { capitalizeNext = true }
            } else if c == "\n" {
                capitalizeNext = true
            }
        }
        s = String(chars)
        if let last = s.last, last.isLetter || last.isNumber { s += "." }
        return s
    }
}

// MARK: - Build 45 pure logic (tested on the Codemagic Mac)
// Everything below is Foundation-only on purpose: the stall rule,
// the sent-clears ledger, contact choice, and the text brain are
// proven by Tests/main.swift before every build, not hoped for.

/// One text that really went out through VoicePerfect. Recorded only
/// when Apple's message sheet reports `.sent`.
struct SentMessage: Codable, Identifiable, Equatable {
    var id: UUID
    var text: String
    var date: Date
}

/// Drafts and bubbles in one place so "sent" is ONE atomic move:
/// the bubble appears and the draft is gone in the same breath.
/// Build 44 cleared the screen and trusted a SwiftUI onChange to
/// persist it, while onAppear reloaded the saved draft and
/// onDisappear re-saved whatever the screen held — three roads for
/// old words to walk back in. There is now one road, and it is shut.
struct VPLedger: Equatable {
    var drafts: [String: String] = [:]
    var history: [String: [SentMessage]] = [:]

    func draft(_ id: String) -> String { drafts[id] ?? "" }
    func texts(_ id: String) -> [SentMessage] { history[id] ?? [] }

    mutating func saveDraft(_ text: String, id: String) {
        if text.isEmpty { drafts[id] = nil } else { drafts[id] = text }
    }

    /// Apple's sheet said `.sent`. Bubble in, draft out — together,
    /// instantly, before anything is drawn or dismissed.
    @discardableResult
    mutating func recordSentAndClearDraft(_ text: String, id: String, date: Date = Date()) -> Bool {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        drafts[id] = nil
        guard !clean.isEmpty else { return false }
        var texts = history[id] ?? []
        texts.append(SentMessage(id: UUID(), text: clean, date: date))
        history[id] = Array(texts.suffix(200))
        return true
    }
}

/// The build-44 stall, named: the watchdog watched AUDIO BUFFERS,
/// and buffers never stopped — the meter danced while Apple's
/// recognition task went silent and never sent a final or an error.
/// A task is only healthy if RESULTS keep coming while a voice is
/// audible. Silence while you think is fine and never rotates early.
enum VPStall {
    static func shouldRotate(taskAge: Double,
                             secondsSinceResult: Double,
                             secondsSinceAudible: Double) -> Bool {
        if taskAge >= 58 { return true }              // before Apple's ~1-minute wall
        if taskAge >= 50 && secondsSinceAudible >= 1.0 { return true }  // tidy swap in a pause
        // Talking, but no words back for 4 seconds: the task is dead
        // even if it never admits it. Swap it on the running engine.
        return taskAge >= 5 && secondsSinceResult >= 4 && secondsSinceAudible <= 2
    }
}

/// One-tap contact choice, shared by our own To: search and Apple's
/// picker. Build 44 asked Apple for a contact PROPERTY, which is
/// exactly why a tap opened the detail card instead of coming back.
enum VPContactChoice {
    static func displayName(nickname: String, given: String,
                            family: String, organization: String) -> String {
        let nick = nickname.trimmingCharacters(in: .whitespaces)
        if !nick.isEmpty { return nick }
        let full = [given, family].map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: " ")
        if !full.isEmpty { return full }
        return organization.trimmingCharacters(in: .whitespaces)
    }

    /// Mobile first, then main, then the first real number. Labels
    /// arrive like "_$!<Mobile>!$_", so match by containing word.
    static func pickPhone(_ phones: [(label: String, number: String)]) -> String? {
        let real = phones.filter { !$0.number.trimmingCharacters(in: .whitespaces).isEmpty }
        for wanted in ["mobile", "iphone", "cell", "main"] {
            if let hit = real.first(where: { $0.label.lowercased().contains(wanted) }) {
                return hit.number
            }
        }
        return real.first?.number
    }

    /// "ba" finds Babes as you type; digits find a number.
    static func matches(query: String, name: String, phone: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return true }
        let digits = q.filter { $0.isNumber }
        if digits.count >= 3 && phone.filter({ $0.isNumber }).contains(digits) { return true }
        let hay = name.lowercased()
        return q.split(separator: " ").allSatisfy { hay.contains($0) }
    }
}

// MARK: - The text brain: same ears, better brains
// Apple gives every app the same recognizer. What VoicePerfect adds,
// all on this phone: it tells the recognizer your people's names and
// your own vocabulary before you talk, it learns the corrections you
// make with your thumbs and stops making those mistakes, and it
// keeps capitals right — divine names always. No promise of
// "perfect" anywhere: it learns you, so there are fewer mistakes.

enum VPTextBrain {
    static let seedVocabulary: [String] = [
        "Victory on the Rock", "Westlock", "Bunkers", "Otipemisiwak",
        "Jesus", "Holy Spirit", "Christ", "sermon", "prayer", "tithe",
        "tithing", "Going Deeper", "VoicePerfect", "Carson", "Morgan",
        "Hendrix", "Babes", "Edmonton", "Coronation", "Scripture",
        "hallelujah", "amen", "worship", "pastor", "congregation",
        "revival", "testimony", "salvation", "grace", "mercy",
    ]

    /// Recipient first, then your people, your words, and the words
    /// your corrections taught it. Deduped; Apple wants 100 or fewer.
    static func contextualStrings(recipient: String, people: [String],
                                  vocabulary: [String],
                                  corrections: [String: String],
                                  phrases: [String] = []) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for word in [recipient] + people + vocabulary + corrections.values.sorted() + phrases {
            let clean = word.trimmingCharacters(in: .whitespaces)
            let key = clean.lowercased()
            if !clean.isEmpty && !seen.contains(key) {
                seen.insert(key)
                out.append(clean)
            }
            if out.count >= 100 { break }
        }
        return out
    }

    /// Live polish, safe on partial words: learned corrections,
    /// divine names, "I", sentence capitals. Meaning and numbers
    /// are never touched, and no full stop is invented mid-talk.
    static func polishLive(_ input: String, corrections: [String: String]) -> String {
        var s = input
        for heard in corrections.keys.sorted(by: { $0.count > $1.count }) {
            guard let meant = corrections[heard], !heard.isEmpty else { continue }
            s = sub(s, "\\b" + NSRegularExpression.escapedPattern(for: heard) + "\\b",
                    NSRegularExpression.escapedTemplate(for: meant))
        }
        s = sub(s, "\\bholy spirit\\b", "Holy Spirit")
        s = sub(s, "\\bjesus christ\\b", "Jesus Christ")
        s = sub(s, "\\bjesus\\b", "Jesus")
        s = sub(s, "\\bchrist\\b", "Christ")
        s = sub(s, "\\bgod('s)?\\b", "God$1")
        s = sub(s, "\\blord('s)?\\b", "Lord$1")
        s = sub(s, "\\bbible\\b", "Bible")
        s = sub(s, "\\bscriptures\\b", "Scriptures")
        s = sub(s, "\\bscripture\\b", "Scripture")
        s = sub(s, "\\bi\\b", "I", caseSensitive: true)
        s = sub(s, "\\bi'(m|ll|ve|d)\\b", "I'$1", caseSensitive: true)
        s = s.replacingOccurrences(of: " +([,.!?;:])", with: "$1", options: .regularExpression)

        var chars = Array(s)
        var capitalizeNext = true
        for i in chars.indices {
            let c = chars[i]
            if c.isLetter {
                if capitalizeNext {
                    if let up = String(c).uppercased().first { chars[i] = up }
                    capitalizeNext = false
                }
            } else if ".!?".contains(c) {
                if i > 0 && chars[i - 1].isLetter { capitalizeNext = true }
            } else if c == "\n" {
                capitalizeNext = true
            }
        }
        return String(chars)
    }

    /// Your mannerisms: the short phrases you actually say again
    /// and again, counted from your own sent texts on this phone,
    /// handed back to the recognizer so it expects them. Three
    /// times makes a habit; once is just a sentence.
    static func frequentPhrases(_ texts: [String], limit: Int = 20) -> [String] {
        var counts: [String: Int] = [:]
        var display: [String: String] = [:]
        for text in texts {
            let words = tokens(text)
            guard words.count >= 2 else { continue }
            for size in [3, 2] where words.count >= size {
                for i in 0...(words.count - size) {
                    let phrase = Array(words[i..<(i + size)])
                    if phrase.allSatisfy({ stopwords.contains($0.lowercased()) }) { continue }
                    let key = phrase.joined(separator: " ").lowercased()
                    counts[key, default: 0] += 1
                    display[key] = phrase.joined(separator: " ")
                }
            }
        }
        return counts.filter { $0.value >= 3 }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit)
            .compactMap { display[$0.key] }
    }

    private static let stopwords: Set<String> = [
        "the", "a", "an", "and", "or", "to", "of", "in", "is", "it",
        "i", "you", "we", "he", "she", "they", "my", "me", "do", "are",
        "was", "for", "on", "with", "that", "this", "have", "not",
        "be", "at", "so", "just", "if", "but", "all", "can", "will",
    ]

    private static func tokens(_ s: String) -> [String] {
        s.split(whereSeparator: { $0.isWhitespace }).map {
            String($0).trimmingCharacters(in: CharacterSet(charactersIn: ".,!?;:\"()"))
        }.filter { !$0.isEmpty }
    }

    private static func learnable(heard: String, meant: String) -> Bool {
        guard heard != meant, heard.count >= 2, !meant.isEmpty else { return false }
        if heard.contains(where: { $0.isNumber }) || meant.contains(where: { $0.isNumber }) {
            return false                       // numbers are never guessed at
        }
        if !heard.contains(" ") && stopwords.contains(heard.lowercased()) { return false }
        return true
    }

    /// What your thumbs fixed before sending, learned quietly.
    /// Same word count: each changed word. Words added or removed:
    /// only the one changed stretch in the middle, and only if it is
    /// short. A wholesale rewrite teaches nothing — that was you
    /// changing your mind, not the recognizer making a mistake.
    static func learn(heard: String, edited: String) -> [String: String] {
        let h = tokens(heard), e = tokens(edited)
        guard !h.isEmpty, !e.isEmpty, h != e else { return [:] }
        if h.count == e.count {
            let changed = zip(h, e).filter { $0 != $1 }
            guard changed.count <= 5 else { return [:] }
            var out: [String: String] = [:]
            for (a, b) in changed where learnable(heard: a, meant: b) {
                out[a.lowercased()] = b
            }
            return out
        }
        var start = 0
        while start < min(h.count, e.count) && h[start] == e[start] { start += 1 }
        var endH = h.count, endE = e.count
        while endH > start && endE > start && h[endH - 1] == e[endE - 1] {
            endH -= 1; endE -= 1
        }
        let midH = Array(h[start..<endH]), midE = Array(e[start..<endE])
        guard (1...3).contains(midH.count), (1...3).contains(midE.count) else { return [:] }
        let a = midH.joined(separator: " "), b = midE.joined(separator: " ")
        return learnable(heard: a, meant: b) ? [a.lowercased(): b] : [:]
    }

    private static func sub(_ s: String, _ pattern: String, _ replacement: String,
                            caseSensitive: Bool = false) -> String {
        s.replacingOccurrences(of: pattern, with: replacement,
                               options: caseSensitive ? [.regularExpression]
                                                      : [.regularExpression, .caseInsensitive])
    }
}
