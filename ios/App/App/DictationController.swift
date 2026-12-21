import AVFoundation
import Foundation
import Speech
import UIKit

// DictationController — the ONE owner of the microphone in
// VoicePerfect build 43. Nothing else in the app touches
// AVAudioSession, the engine, the recognizer, or the synthesizer.
//
// Built to the forensic spec (BUILD42-FORENSIC-2026-12-10.md §7):
//  • explicit state machine (DictationCore), generation id on every
//    callback — a late handler from a dead task is a no-op
//  • synchronous, unconditional teardown that nils its own state;
//    nobody ever waits for Apple's handler to confirm anything
//  • 2-second start deadline (engine running + first buffer), one
//    clean retry, then a plain-words failure. "Starting…" can never
//    sit on screen longer than that
//  • buffer heartbeat while listening: partials may pause while you
//    think, buffers may not
//  • long dictation swaps the recognition task on the SAME running
//    engine — no teardown seam between segments
//  • honest errors with the real NSError in a persistent log
//  • speech (HEAR IT) is tap-only, only when the mic is fully
//    stopped, and starting dictation cancels it instantly. Speech
//    is never a gate.

// MARK: - Persistent diagnostic log (no message text, ever)

final class VPLog {
    static let shared = VPLog()
    private var lines: [String] = []
    private let fileURL: URL
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = docs.appendingPathComponent("voiceperfect-log.txt")
        if let saved = try? String(contentsOf: fileURL, encoding: .utf8) {
            lines = saved.split(separator: "\n").map { String($0) }
        }
    }

    func log(_ message: String) {
        lines.append("[\(VPLog.stamp.string(from: Date()))] \(message)")
        if lines.count > 500 { lines.removeFirst(lines.count - 500) }
        try? lines.joined(separator: "\n").write(to: fileURL, atomically: true, encoding: .utf8)
    }

    var text: String { lines.isEmpty ? "The log is empty." : lines.joined(separator: "\n") }
}

// MARK: - Thread-safe buffer sink
// The audio tap runs on an audio thread; everything else runs on the
// main queue. The sink is the only thing they share, and it is locked.

final class RequestSink {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var generation = 0
    private var firstBufferAt: Date?
    private var lastBufferAt: Date?

    func install(_ newRequest: SFSpeechAudioBufferRecognitionRequest, generation g: Int) {
        lock.lock(); defer { lock.unlock() }
        if g != generation { firstBufferAt = nil; lastBufferAt = nil }
        request = newRequest
        generation = g
    }

    func clearRequest() {
        lock.lock(); defer { lock.unlock() }
        request = nil
    }

    func clearAll() {
        lock.lock(); defer { lock.unlock() }
        request = nil
        generation = 0
        firstBufferAt = nil
        lastBufferAt = nil
    }

    /// Returns false if this tap belongs to a dead session.
    func append(_ buffer: AVAudioPCMBuffer, generation g: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard g == generation else { return false }
        let now = Date()
        if firstBufferAt == nil { firstBufferAt = now }
        lastBufferAt = now
        request?.append(buffer)
        return true
    }

    func bufferTimes(generation g: Int) -> (first: Date?, last: Date?) {
        lock.lock(); defer { lock.unlock() }
        guard g == generation else { return (nil, nil) }
        return (firstBufferAt, lastBufferAt)
    }
}

// MARK: - The controller

final class DictationController: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var phase: DictationCore.Phase = .idle
    @Published private(set) var sessionText: String = ""
    @Published private(set) var failureMessage: String?
    @Published private(set) var notice: String?
    @Published private(set) var level: Double = 0
    @Published private(set) var isSpeaking = false

    private var core = DictationCore()
    private var engine: AVAudioEngine?
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let sink = RequestSink()
    private let synthesizer = AVSpeechSynthesizer()

    private var contextualStrings: [String] = []
    private var committed = ""
    private var partial = ""
    private var attemptStartedAt = Date()
    private var taskStartedAt = Date()
    private var rapidEmptyRestarts = 0
    // Build 45: a serial number for the recognition TASK, not just
    // the session. A cancelled task's late error used to carry the
    // same generation as its replacement and could kill the new
    // task in segmentEnded. Now only the current task may speak.
    private var taskSerial = 0
    private var lastResultAt = Date()
    private var lastAudibleAt = Date.distantPast
    private var resultCount = 0
    private var watchdog: Timer?
    private var stopTimer: Timer?

    override init() {
        super.init()
        synthesizer.delegate = self
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(interruption(_:)),
                           name: AVAudioSession.interruptionNotification, object: nil)
        center.addObserver(self, selector: #selector(routeChange(_:)),
                           name: AVAudioSession.routeChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(mediaReset),
                           name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
        center.addObserver(self, selector: #selector(didEnterBackground),
                           name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    private func syncPhase() { phase = core.phase }

    // MARK: Start

    /// The only way the microphone ever opens: the user tapped
    /// TAP TO TALK on the compose screen. No ambient ears, no
    /// auto-start, no seam before it.
    func start(contextualStrings names: [String]) {
        stopSpeaking()               // speech never gates the mic
        notice = nil
        failureMessage = nil
        contextualStrings = Array(names.prefix(100))

        switch SFSpeechRecognizer.authorizationStatus() {
        case .notDetermined:
            SFSpeechRecognizer.requestAuthorization { [weak self] _ in
                DispatchQueue.main.async { self?.start(contextualStrings: names) }
            }
            return
        case .denied, .restricted:
            failPlain("Speech recognition is turned off for VoicePerfect. Open Settings, find VoicePerfect, and turn on Speech Recognition. You can still type your message.")
            return
        case .authorized:
            break
        @unknown default:
            break
        }

        switch AVAudioSession.sharedInstance().recordPermission {
        case .undetermined:
            AVAudioSession.sharedInstance().requestRecordPermission { [weak self] _ in
                DispatchQueue.main.async { self?.start(contextualStrings: names) }
            }
            return
        case .denied:
            failPlain("The microphone is turned off for VoicePerfect. Open Settings, find VoicePerfect, and turn on Microphone. You can still type your message.")
            return
        case .granted:
            break
        @unknown default:
            break
        }

        teardownHardware()           // a tap always wins, synchronously
        committed = ""
        partial = ""
        sessionText = ""
        rapidEmptyRestarts = 0
        let g = core.beginSession()
        syncPhase()
        VPLog.shared.log("gen \(g) start asked")
        attempt(g)
    }

    private enum AttemptOutcome {
        case running
        case retryable(String)       // session/engine/format fault
        case fatal(String)           // nothing a retry can fix
    }

    private func attempt(_ g: Int) {
        attemptStartedAt = Date()
        switch setUpAndRun(g) {
        case .running:
            syncPhase()
        case .retryable(let why):
            VPLog.shared.log("gen \(g) attempt failed: \(why)")
            deadlineMissed(g, why: why)
        case .fatal(let message):
            VPLog.shared.log("gen \(g) fatal: \(message)")
            failPlain(message)
        }
    }

    private func setUpAndRun(_ g: Int) -> AttemptOutcome {
        // The actual locale, checked for real availability, with an
        // explicit fallback — never a silent-deaf start.
        var picked: SFSpeechRecognizer?
        var pickedLocale = ""
        for identifier in ["en-CA", "en-US"] {
            if let candidate = SFSpeechRecognizer(locale: Locale(identifier: identifier)),
               candidate.isAvailable {
                picked = candidate
                pickedLocale = identifier
                break
            }
        }
        guard let speechRecognizer = picked else {
            return .fatal("Speech recognition for English isn't available right now. Check your internet connection, then tap the microphone again. You can still type your message.")
        }
        recognizer = speechRecognizer
        VPLog.shared.log("gen \(g) recognizer \(pickedLocale) onDevice=\(speechRecognizer.supportsOnDeviceRecognition)")

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .measurement,
                                    options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)
        } catch {
            let e = error as NSError
            return .retryable("audio session \(e.domain) \(e.code): \(e.localizedDescription)")
        }

        let audioEngine = AVAudioEngine()
        engine = audioEngine
        let input = audioEngine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            return .retryable("bad input format rate=\(format.sampleRate) channels=\(format.channelCount)")
        }

        startTask(g)
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            guard let self = self, self.sink.append(buffer, generation: g) else { return }
            let measured = DictationController.rmsLevel(buffer)
            DispatchQueue.main.async {
                if self.core.isCurrent(g) {
                    self.level = measured
                    if measured > 0.10 { self.lastAudibleAt = Date() }
                }
            }
        }
        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            let e = error as NSError
            return .retryable("engine start \(e.domain) \(e.code): \(e.localizedDescription)")
        }
        guard core.engineRunning(g) else { return .running }  // superseded mid-setup; new owner rules
        VPLog.shared.log("gen \(g) engine running")
        startWatchdog(g)
        return .running
    }

    private func startTask(_ g: Int) {
        taskSerial += 1
        let serial = taskSerial
        let newRequest = SFSpeechAudioBufferRecognitionRequest()
        newRequest.shouldReportPartialResults = true
        newRequest.taskHint = .dictation
        newRequest.contextualStrings = contextualStrings
        // On-device when this phone truly offers it: no network to
        // stall on, no server time limit. Server remains the road
        // for every phone that cannot, with the stall watchdog on it.
        if recognizer?.supportsOnDeviceRecognition == true {
            newRequest.requiresOnDeviceRecognition = true
        }
        request = newRequest
        sink.install(newRequest, generation: g)
        taskStartedAt = Date()
        lastResultAt = taskStartedAt
        resultCount = 0
        task = recognizer?.recognitionTask(with: newRequest) { [weak self] result, error in
            DispatchQueue.main.async {
                self?.handle(generation: g, serial: serial, result: result, error: error)
            }
        }
        VPLog.shared.log("gen \(g) task \(serial) started")
    }

    /// Kill the current task's right to speak, then cancel it. Order
    /// matters: its cancelled-error callback arrives already stale.
    private func retireTask() {
        taskSerial += 1
        sink.clearRequest()
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
    }

    /// The build-44 stall, fixed where it lived: a task that stops
    /// returning words while a voice is plainly audible (the meter
    /// danced for ~15 seconds in Carson's recording; no final, no
    /// error, nothing) is swapped on the same running engine, words
    /// committed first. Also the tidy swap before Apple's ~1-minute
    /// wall, so long messages drop nothing at the seam.
    private func rotateTask(_ g: Int, why: String) {
        guard core.isCurrent(g), core.phase == .listening, task != nil else { return }
        VPLog.shared.log("gen \(g) task rotated (\(why); age \(Int(Date().timeIntervalSince(taskStartedAt)))s, \(resultCount) results, partial \(partial.count) chars)")
        commitPartial()
        retireTask()
        startTask(g)
    }

    // MARK: Results

    private func handle(generation g: Int, serial: Int, result: SFSpeechRecognitionResult?, error: Error?) {
        guard core.isCurrent(g), serial == taskSerial else {
            VPLog.shared.log("gen \(g) task \(serial) stale callback dropped (current gen \(core.generation) task \(taskSerial))")
            return
        }
        if let result = result {
            lastResultAt = Date()
            resultCount += 1
            partial = result.bestTranscription.formattedString
            publishText()
            if result.isFinal {
                VPLog.shared.log("gen \(g) final segment, \(partial.count) chars")
                if core.phase == .stopping { finishStop() } else { segmentEnded(g) }
                return
            }
        }
        if let error = error {
            let e = error as NSError
            VPLog.shared.log("gen \(g) task error \(e.domain) \(e.code): \(e.localizedDescription)")
            if core.phase == .stopping { finishStop() } else { segmentEnded(g) }
        }
    }

    /// A recognition task ended (silence, Apple's time limit, a
    /// network hiccup) while the user is still dictating. Commit the
    /// words and swap in a fresh task on the same running engine.
    /// The engine and session are never torn down between segments.
    private func segmentEnded(_ g: Int) {
        guard core.phase == .listening else { return }
        let hadWords = !partial.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let age = Date().timeIntervalSince(taskStartedAt)
        commitPartial()
        retireTask()

        if !hadWords && age < 3 { rapidEmptyRestarts += 1 } else { rapidEmptyRestarts = 0 }
        if rapidEmptyRestarts >= 6 {
            VPLog.shared.log("gen \(g) six rapid empty task deaths — giving up honestly")
            failPlain("The microphone is on, but speech recognition keeps stopping. Check your internet connection, then tap the microphone again. Your words are saved.")
            return
        }
        let delay = rapidEmptyRestarts == 0 ? 0.15 : min(0.3 * pow(2.0, Double(rapidEmptyRestarts)), 2.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self = self, self.core.isCurrent(g), self.core.phase == .listening else { return }
            self.startTask(g)
        }
    }

    private func commitPartial() {
        let words = partial.trimmingCharacters(in: .whitespacesAndNewlines)
        if !words.isEmpty {
            committed = committed.isEmpty ? words : committed + " " + words
        }
        partial = ""
        publishText()
    }

    private func publishText() {
        if committed.isEmpty { sessionText = partial }
        else if partial.isEmpty { sessionText = committed }
        else { sessionText = committed + " " + partial }
    }

    // MARK: Watchdog — the anti-build-42 rules

    private func startWatchdog(_ g: Int) {
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] timer in
            guard let self = self, self.core.isCurrent(g) else { timer.invalidate(); return }
            let now = Date()
            let times = self.sink.bufferTimes(generation: g)
            if times.first == nil {
                // 2-second promise: tap to real captured audio.
                if now.timeIntervalSince(self.attemptStartedAt) > 2.0 {
                    VPLog.shared.log("gen \(g) start deadline missed — no buffer in 2s")
                    self.deadlineMissed(g, why: "no audio buffer within 2 seconds")
                }
                return
            }
            if self.core.phase == .listening, let last = times.last,
               now.timeIntervalSince(last) > 2.5 {
                VPLog.shared.log("gen \(g) buffer heartbeat lost")
                self.deadlineMissed(g, why: "audio buffers stopped")
                return
            }
            // Buffers are not health. Words are health. (Build 44
            // watched only buffers, so a silent task looked fine
            // forever while Carson talked to a dancing meter.)
            if self.core.phase == .listening, self.task != nil,
               VPStall.shouldRotate(taskAge: now.timeIntervalSince(self.taskStartedAt),
                                    secondsSinceResult: now.timeIntervalSince(self.lastResultAt),
                                    secondsSinceAudible: now.timeIntervalSince(self.lastAudibleAt)) {
                self.rotateTask(g, why: "no words back while talking, or task age")
                return
            }
            if now.timeIntervalSince(self.attemptStartedAt) > 15 { self.core.noteHealthy() }
        }
    }

    private func deadlineMissed(_ g: Int, why: String) {
        switch core.deadlineMissed(g) {
        case .ignore:
            return
        case .retry(let fresh):
            VPLog.shared.log("gen \(g) -> clean retry as gen \(fresh) (\(why))")
            commitPartial()          // words already spoken are never lost
            teardownHardware()
            syncPhase()
            attempt(fresh)
        case .giveUp:
            VPLog.shared.log("gen \(g) gave up after retry (\(why))")
            commitPartial()
            teardownHardware()
            failureMessage = "The microphone wouldn't start. Tap the microphone again, or type your message instead. Your words are saved."
            level = 0
            syncPhase()
        }
    }

    // MARK: Stop / teardown

    /// The user tapped TAP TO STOP. A short bounded grace lets the
    /// last words land; the timer then tears down unconditionally,
    /// handler or no handler.
    func stop() {
        let g = core.generation
        guard core.beginStopping(g) else { return }
        syncPhase()
        VPLog.shared.log("gen \(g) stop tapped")
        request?.endAudio()
        stopTimer?.invalidate()
        stopTimer = Timer.scheduledTimer(withTimeInterval: 0.9, repeats: false) { [weak self] _ in
            guard let self = self, self.core.isCurrent(g), self.core.phase == .stopping else { return }
            VPLog.shared.log("gen \(g) stop grace expired — teardown without waiting for a handler")
            self.finishStop()
        }
    }

    private func finishStop() {
        commitPartial()
        teardownHardware()
        core.teardown()
        level = 0
        syncPhase()
        VPLog.shared.log("stopped clean, session \(sessionText.count) chars")
    }

    /// Screen exit, backgrounding, interruptions: words kept, mic dead.
    func stopEverything(notice message: String? = nil) {
        stopSpeaking()
        if core.phase == .listening || core.phase == .starting || core.phase == .stopping {
            commitPartial()
            teardownHardware()
            core.teardown()
            level = 0
            syncPhase()
        }
        if let message = message { notice = message }
    }

    private func teardownHardware() {
        watchdog?.invalidate(); watchdog = nil
        stopTimer?.invalidate(); stopTimer = nil
        taskSerial += 1
        sink.clearAll()
        if let audioEngine = engine {
            audioEngine.inputNode.removeTap(onBus: 0)
            audioEngine.stop()
        }
        request?.endAudio()
        task?.cancel()
        // We nil our own state, ourselves, now. This is the exact
        // thing build 42 refused to do.
        request = nil
        task = nil
        engine = nil
        recognizer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func failPlain(_ message: String) {
        commitPartial()
        teardownHardware()
        core.fail()
        failureMessage = message
        level = 0
        syncPhase()
    }

    /// After a text is sent, the session's words are forgotten here
    /// too — nothing anywhere can re-join them into a fresh draft.
    func forgetSessionText() {
        guard core.phase == .idle || core.phase == .failed else { return }
        committed = ""
        partial = ""
        sessionText = ""
    }

    // MARK: Interruptions and lifecycle

    @objc private func interruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw), type == .began else { return }
        VPLog.shared.log("audio interruption began")
        stopEverything(notice: "A phone call took the microphone. Your words are saved — tap the microphone to keep going.")
    }

    @objc private func routeChange(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
              reason == .oldDeviceUnavailable else { return }
        VPLog.shared.log("audio route lost its input")
        stopEverything(notice: "The microphone you were using went away. Your words are saved — tap the microphone to keep going.")
    }

    @objc private func mediaReset() {
        VPLog.shared.log("media services reset")
        stopEverything(notice: "The phone's audio restarted. Your words are saved — tap the microphone to keep going.")
    }

    @objc private func didEnterBackground() {
        // No background audio, no always-listening. Ever.
        stopEverything()
    }

    // MARK: HEAR IT (tap-only, mic fully stopped, never a gate)

    func speak(_ text: String) {
        guard core.phase == .idle || core.phase == .failed, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            let e = error as NSError
            VPLog.shared.log("playback session \(e.domain) \(e.code)")
            notice = "The voice couldn't start. Your words are right here on the screen."
            return
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-CA") ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        isSpeaking = false
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.speechEnded() }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.speechEnded() }
    }

    private func speechEnded() {
        isSpeaking = false
        if core.phase == .idle || core.phase == .failed {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private static func rmsLevel(_ buffer: AVAudioPCMBuffer) -> Double {
        guard let channels = buffer.floatChannelData else { return 0 }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return 0 }
        let samples = channels[0]
        var sum: Float = 0
        var counted = 0
        var i = 0
        while i < frames {
            sum += samples[i] * samples[i]
            counted += 1
            i += 16
        }
        guard counted > 0 else { return 0 }
        return min(1.0, Double(sqrt(sum / Float(counted))) * 8.0)
    }
}
