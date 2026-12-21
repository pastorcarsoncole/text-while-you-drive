import ContactsUI
import JavaScriptCore
import MessageUI
import SwiftUI
import UIKit

// Text While You Drive Legally — Drive Queue (Road 1, locked Dec 10, 2026;
// Carson's name settled Dec 19, 2026; build gate lifted by Carson
// Dec 21, 2026 and v1 started on the VoicePerfect proven core).
//
// Carson's flow, whole: parked START, "Text Jim", talk, "I'm done",
// Professional / Heartfelt / Bold / Read it back / Fix a word /
// Scrap it / Send it, and the WHOLE SCREEN becomes the button.
//
// The honest wall, said plain in the app and here: Apple will not
// let any app read your texts, send silently from your number, or
// cover Apple's Send button. So the whole-screen tap QUEUES it —
// one touch, no aiming, eyes up — and parked, one big button opens
// Apple's own pre-filled sheet and you tap Apple's Send. Nothing
// in this app ever says "sent" until Apple's sheet says so.
//
// The command brain is DrivingEngine.js, bundled and run through
// JavaScriptCore — the exact file the harness proves. The ears are
// VoicePerfect's DictationController (one owner of the mic; mic
// dies on background, interruption, and Stop listening). Mic fully
// closes before the app speaks, reopens after — an app that hears
// its own voice commands itself.

// MARK: - State the screen reads (engine owns the whole truth)

struct DrivePerson: Codable, Identifiable {
    var id: String; var name: String; var phone: String; var say: [String]?
}
struct DriveQueued: Codable, Identifiable {
    var id: String; var personId: String; var name: String; var phone: String; var text: String
}
struct DriveCurrent: Codable { var personId: String; var text: String; var original: String }
struct DriveState: Codable {
    var mode: String
    var people: [DrivePerson]
    var queue: [DriveQueued]
    var current: DriveCurrent?
    var strip: Bool
}

// MARK: - The driver of the loop: speak -> listen -> engine -> speak

final class DriveModel: ObservableObject {
    @Published private(set) var state: DriveState
    @Published private(set) var lastSpoken = ""
    let controller = DictationController()

    private let context = JSContext()!
    private var stateJSON: String
    private var wantListen = false
    private var lastHeard = ""
    private var lastChange = Date()
    private var finishing = false
    private let storeKey = "text-while-you-drive-state-v1"

    init() {
        if let url = Bundle.main.url(forResource: "DrivingEngine", withExtension: "js"),
           let js = try? String(contentsOf: url, encoding: .utf8) {
            context.evaluateScript(js)
        }
        let saved = UserDefaults.standard.string(forKey: storeKey)
        let initial = context.objectForKeyedSubscript("drivingInitial")?
            .call(withArguments: [])?.toString() ?? "{}"
        stateJSON = saved ?? initial
        state = (try? JSONDecoder().decode(DriveState.self, from: Data(stateJSON.utf8)))
            ?? DriveState(mode: "parked", people: [], queue: [], current: nil, strip: true)
        // A drive never resumes itself. Cold open is always parked,
        // mic dead, queue and people exactly as you left them.
        if state.mode != "parked" { send(["type": "parked"], speakAloud: false) }
    }

    var currentPerson: DrivePerson? {
        guard let c = state.current else { return nil }
        return state.people.first { $0.id == c.personId }
    }

    func send(_ event: [String: Any], speakAloud: Bool = true) {
        guard let data = try? JSONSerialization.data(withJSONObject: event),
              let eventJSON = String(data: data, encoding: .utf8),
              let reply = context.objectForKeyedSubscript("drivingHandle")?
                .call(withArguments: [stateJSON, eventJSON])?.toString(),
              let replyData = reply.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: replyData) as? [String: Any],
              let newState = object["state"],
              let newData = try? JSONSerialization.data(withJSONObject: newState),
              let newJSON = String(data: newData, encoding: .utf8)
        else { return }
        stateJSON = newJSON
        UserDefaults.standard.set(newJSON, forKey: storeKey)
        if let decoded = try? JSONDecoder().decode(DriveState.self, from: newData) { state = decoded }
        let speak = object["speak"] as? String ?? ""
        wantListen = (object["listen"] as? Bool ?? false)
        UIApplication.shared.isIdleTimerDisabled =
            !(state.mode == "parked" || state.mode == "stopped")
        if speakAloud && !speak.isEmpty {
            lastSpoken = speak
            controller.stopEverything()          // mic dead before we talk
            controller.speak(speak)
        } else if !wantListen {
            controller.stopEverything()
        }
        lastHeard = ""; lastChange = Date(); finishing = false
    }

    /// Called on a gentle clock. Opens the mic only when the engine
    /// asked for it AND the app has finished speaking; ends an
    /// utterance on "I'm done" (dictation) or honest silence.
    func tick() {
        if wantListen && !controller.isSpeaking
            && controller.phase == .idle && !finishing {
            let names = state.people.flatMap { [$0.name] + ($0.say ?? []) }
                + ["I'm done", "Professional", "Heartfelt", "Bold", "Read it back",
                   "Fix a word", "Scrap it", "Send it", "Stop listening", "I'm parked"]
            controller.start(contextualStrings: names)
            lastHeard = ""; lastChange = Date()
            return
        }
        if controller.phase == .failed { wantListen = false; return }  // never loop on a denied mic
        guard controller.phase == .listening, !finishing else { return }
        let heard = controller.sessionText.trimmingCharacters(in: .whitespacesAndNewlines)
        if heard != lastHeard { lastHeard = heard; lastChange = Date() }
        guard !heard.isEmpty else { return }
        if state.mode == "dictating", isDone(heard) {
            finish(heard, endedBy: "done"); return
        }
        let quiet = state.mode == "dictating" ? 4.0 : 2.2
        if Date().timeIntervalSince(lastChange) >= quiet {
            finish(heard, endedBy: "silence")
        }
    }

    private func isDone(_ text: String) -> Bool {
        guard let json = context.objectForKeyedSubscript("drivingStripDone")?
                .call(withArguments: [text])?.toString(),
              let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return false }
        return object["done"] as? Bool ?? false
    }

    private func finish(_ text: String, endedBy: String) {
        finishing = true
        controller.stopEverything()              // mic closes first, always
        send(["type": "utterance", "text": text, "endedBy": endedBy])
    }

    func stopAll() {
        wantListen = false
        controller.stopEverything()
        UIApplication.shared.isIdleTimerDisabled = false
    }
}

// MARK: - Colours: a dark cab face, one state at a time

private let cab = Color(red: 0.04, green: 0.06, blue: 0.10)
private let goGreen = Color(red: 0.05, green: 0.62, blue: 0.28)
private let amber = Color(red: 1.0, green: 0.72, blue: 0.15)

struct ContentView: View {
    @StateObject private var model = DriveModel()
    @Environment(\.scenePhase) private var scenePhase
    private let clock = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            switch model.state.mode {
            case "parked": ParkedView(model: model)
            case "confirm": ConfirmView(model: model)
            case "stopped": StoppedView(model: model)
            default: DrivingView(model: model)
            }
        }
        .preferredColorScheme(.dark)
        .onReceive(clock) { _ in model.tick() }
        .onChange(of: scenePhase) { phase in
            if phase != .active { model.stopAll() }   // a mic left listening is dangerous
        }
    }
}

// MARK: - The command strip (small, hideable, "Help" brings it back)

struct CommandStrip: View {
    var body: some View {
        Text("Text Jim  ·  I'm done  ·  Professional  ·  Heartfelt  ·  Bold  ·  Read it back  ·  Fix a word  ·  Scrap it  ·  Send it  ·  I'm parked  ·  Help")
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.white.opacity(0.55))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18).padding(.vertical, 10)
    }
}

// MARK: - Driving: huge, dark, nothing that rewards a glance

struct DrivingView: View {
    @ObservedObject var model: DriveModel
    @ObservedObject var controller: DictationController
    init(model: DriveModel) { self.model = model; self.controller = model.controller }

    private var headline: String {
        switch model.state.mode {
        case "who": return "WHO?"
        case "whichPerson": return "WHICH ONE?"
        case "dictating": return "TALK"
        case "fixWrong", "fixWhich", "fixRight": return "FIX IT"
        default: return "SAY IT"
        }
    }

    var body: some View {
        ZStack {
            cab.ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                Circle()
                    .fill(controller.phase == .listening ? goGreen : Color.white.opacity(0.18))
                    .frame(width: 26, height: 26)
                Text(headline)
                    .font(.system(size: 76, weight: .black)).foregroundColor(.white)
                    .minimumScaleFactor(0.4).lineLimit(1)
                if let p = model.currentPerson {
                    Text(p.name).font(.system(size: 34, weight: .bold)).foregroundColor(amber)
                        .minimumScaleFactor(0.5).lineLimit(1)
                }
                // Live words while talking; the kept words after.
                // Big enough for a passenger, never needed by the driver:
                // everything on this screen is also spoken.
                Text(controller.phase == .listening && !controller.sessionText.isEmpty
                     ? controller.sessionText
                     : (model.state.current?.text ?? model.lastSpoken))
                    .font(.system(size: 28, weight: .semibold)).foregroundColor(.white.opacity(0.92))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 24)
                if model.state.mode == "menu" {
                    Text("Professional · Heartfelt · Bold\nRead it back · Fix a word\nScrap it · Send it")
                        .font(.system(size: 20, weight: .bold)).foregroundColor(amber)
                        .multilineTextAlignment(.center)
                }
                if !model.state.queue.isEmpty {
                    Text("\(model.state.queue.count) QUEUED")
                        .font(.system(size: 18, weight: .heavy)).foregroundColor(goGreen)
                }
                Spacer()
                if model.state.strip { CommandStrip() }
                Button("STOP LISTENING") { model.send(["type": "stopListening"]) }
                    .font(.system(size: 20, weight: .heavy)).foregroundColor(.white)
                    .padding(.vertical, 14).padding(.horizontal, 28)
                    .background(Color.red.opacity(0.85)).cornerRadius(16)
                    .padding(.bottom, 18)
            }
        }
    }
}

// MARK: - Carson's whole screen: one button, no aiming

struct ConfirmView: View {
    @ObservedObject var model: DriveModel
    var body: some View {
        Button { model.send(["type": "tapWhole"]) } label: {
            ZStack {
                goGreen.ignoresSafeArea()
                VStack(spacing: 22) {
                    Spacer()
                    Text("TAP\nANYWHERE")
                        .font(.system(size: 84, weight: .black)).foregroundColor(.white)
                        .multilineTextAlignment(.center).minimumScaleFactor(0.4)
                    if let p = model.currentPerson {
                        Text("to queue it for \(p.name)")
                            .font(.system(size: 30, weight: .bold)).foregroundColor(.white)
                            .minimumScaleFactor(0.5).lineLimit(2).multilineTextAlignment(.center)
                    }
                    Text("It sends from your number when you're parked.\nOr say \"cancel\".")
                        .font(.system(size: 19, weight: .semibold)).foregroundColor(.white.opacity(0.9))
                        .multilineTextAlignment(.center).padding(.horizontal, 24)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
    }
}

struct StoppedView: View {
    @ObservedObject var model: DriveModel
    var body: some View {
        ZStack {
            cab.ignoresSafeArea()
            VStack(spacing: 26) {
                Spacer()
                Text("MIC OFF").font(.system(size: 64, weight: .black)).foregroundColor(.white)
                Text("Nothing is listening.").font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white.opacity(0.7))
                Button("START AGAIN") { model.send(["type": "start"]) }
                    .font(.system(size: 28, weight: .heavy)).foregroundColor(.white)
                    .padding(.vertical, 20).padding(.horizontal, 36)
                    .background(goGreen).cornerRadius(20)
                Button("I'm parked") { model.send(["type": "parked"]) }
                    .font(.system(size: 20, weight: .bold)).foregroundColor(amber)
                Spacer()
            }
        }
    }
}

// MARK: - Parked: setup, people, the queue, Apple's Send

struct ParkedView: View {
    @ObservedObject var model: DriveModel
    @State private var picking = false
    @State private var sending: DriveQueued?
    @State private var showCard = false
    @State private var cantText = false

    var body: some View {
        ZStack {
            cab.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Text While You\nDrive Legally")
                        .font(.system(size: 44, weight: .black)).foregroundColor(.white)
                    Text("Talk it on the road. Send it parked, from your own number.")
                        .font(.system(size: 19, weight: .semibold)).foregroundColor(.white.opacity(0.75))

                    if !model.state.queue.isEmpty {
                        Text("READY TO SEND").font(.system(size: 17, weight: .heavy)).foregroundColor(goGreen)
                        ForEach(model.state.queue) { q in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(q.name).font(.system(size: 24, weight: .bold)).foregroundColor(.white)
                                Text(q.text).font(.system(size: 19)).foregroundColor(.white.opacity(0.85))
                                HStack(spacing: 12) {
                                    Button("SEND TO \(q.name.split(separator: " ").first.map(String.init)?.uppercased() ?? "")") {
                                        if MFMessageComposeViewController.canSendText() { sending = q }
                                        else { cantText = true }
                                    }
                                    .font(.system(size: 20, weight: .heavy)).foregroundColor(.white)
                                    .padding(.vertical, 14).padding(.horizontal, 20)
                                    .background(goGreen).cornerRadius(14)
                                    Button("Drop it") { model.send(["type": "dropQueued", "id": q.id], speakAloud: false) }
                                        .font(.system(size: 17, weight: .bold)).foregroundColor(.red.opacity(0.9))
                                }
                            }
                            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white.opacity(0.08)).cornerRadius(18)
                        }
                        Text("Apple keeps the last tap: the big button opens Apple's own message, filled in, and you tap Apple's Send. That's Apple's law for every app — nobody can press it for you.")
                            .font(.system(size: 15)).foregroundColor(.white.opacity(0.55))
                    }

                    Button { model.send(["type": "start"]) } label: {
                        Text(model.state.people.isEmpty ? "ADD YOUR PEOPLE FIRST" : "START DRIVE")
                            .font(.system(size: 32, weight: .black)).foregroundColor(.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 26)
                            .background(model.state.people.isEmpty ? Color.gray : goGreen).cornerRadius(22)
                    }
                    .disabled(model.state.people.isEmpty)

                    Text("MY DRIVING PEOPLE").font(.system(size: 17, weight: .heavy)).foregroundColor(amber)
                    if model.state.people.isEmpty {
                        Text("Five to fifteen people you actually text from the road. Short list, right first time.")
                            .font(.system(size: 17)).foregroundColor(.white.opacity(0.7))
                    }
                    ForEach(model.state.people) { p in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(.system(size: 22, weight: .bold)).foregroundColor(.white)
                                Text(p.phone).font(.system(size: 15)).foregroundColor(.white.opacity(0.5))
                            }
                            Spacer()
                            Button("Remove") { model.send(["type": "removePerson", "id": p.id], speakAloud: false) }
                                .font(.system(size: 15, weight: .bold)).foregroundColor(.red.opacity(0.85))
                        }
                        .padding(.vertical, 6)
                    }
                    Button("+  ADD A PERSON") { picking = true }
                        .font(.system(size: 20, weight: .heavy)).foregroundColor(amber)

                    Toggle(isOn: Binding(get: { model.state.strip },
                                         set: { model.send(["type": "setStrip", "on": $0], speakAloud: false) })) {
                        Text("Commands on screen").font(.system(size: 18, weight: .semibold)).foregroundColor(.white)
                    }
                    .tint(goGreen)
                    Button("The command card") { showCard = true }
                        .font(.system(size: 18, weight: .bold)).foregroundColor(.white)

                    Text("Phone in a mount, plugged in, never in your hand. A red light is still driving. If it needs your eyes, pull over. Know your province's law — this app is built for voice and one touch, and no app can promise you a ticket-free drive. Incoming texts are Siri's job: \"Hey Siri, read my messages.\"")
                        .font(.system(size: 15)).foregroundColor(.white.opacity(0.55))
                        .padding(.bottom, 30)
                }
                .padding(22)
            }
        }
        .sheet(isPresented: $picking) {
            ContactPicker { name, phone in
                picking = false
                if let name = name, let phone = phone {
                    model.send(["type": "addPerson", "name": name, "phone": phone], speakAloud: false)
                }
            }
        }
        .sheet(item: $sending) { q in
            MessageComposer(phone: q.phone, body: q.text) { result in
                sending = nil
                if result == .sent { model.send(["type": "sentParked", "id": q.id], speakAloud: false) }
            }
        }
        .sheet(isPresented: $showCard) { CommandCardView() }
        .alert("This phone can't send texts from an app right now.", isPresented: $cantText) {
            Button("Okay", role: .cancel) {}
        }
    }
}

struct CommandCardView: View {
    private let rows: [(String, String)] = [
        ("\"Text Jim\"", "who it's for"),
        ("…talk…  \"I'm done\"", "your message"),
        ("\"Professional\" / \"Heartfelt\" / \"Bold\"", "shaped, then read back"),
        ("\"Original\"", "your own words again"),
        ("\"Read it back\"", "hear it"),
        ("\"Fix a word\"", "wrong word, right word"),
        ("\"Add more\"", "keep talking"),
        ("\"Scrap it\"  ·  \"Undo\"", "gone · back"),
        ("\"Send it\"", "whole screen = one tap to queue"),
        ("\"What's queued?\"", "the list, spoken"),
        ("\"I'm parked\"", "send them for real"),
        ("\"Help\"", "commands back on screen"),
        ("\"Stop listening\"", "mic off, right now"),
    ]
    var body: some View {
        ZStack {
            cab.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Say this.").font(.system(size: 40, weight: .black)).foregroundColor(.white)
                    ForEach(rows, id: \.0) { row in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.0).font(.system(size: 24, weight: .heavy)).foregroundColor(amber)
                            Text(row.1).font(.system(size: 17)).foregroundColor(.white.opacity(0.75))
                        }
                    }
                    Text("Print the card from the Text While You Drive Legally page and keep it on the visor — learn it parked, never read it moving.")
                        .font(.system(size: 15)).foregroundColor(.white.opacity(0.55)).padding(.top, 8)
                }
                .padding(24).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - Apple's own screens, untouched

struct ContactPicker: UIViewControllerRepresentable {
    let onPick: (String?, String?) -> Void
    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        return picker
    }
    func updateUIViewController(_ controller: CNContactPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }
    final class Coordinator: NSObject, CNContactPickerDelegate {
        let onPick: (String?, String?) -> Void
        init(onPick: @escaping (String?, String?) -> Void) { self.onPick = onPick }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            let full = [contact.givenName, contact.familyName].filter { !$0.isEmpty }.joined(separator: " ")
            let name = !full.isEmpty ? full
                : (!contact.nickname.isEmpty ? contact.nickname : contact.organizationName)
            onPick(name.isEmpty ? nil : name, contact.phoneNumbers.first?.value.stringValue)
        }
        func contactPickerDidCancel(_ picker: CNContactPickerViewController) { onPick(nil, nil) }
    }
}

struct MessageComposer: UIViewControllerRepresentable {
    let phone: String
    let body: String
    let onDone: (MessageComposeResult) -> Void
    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let composer = MFMessageComposeViewController()
        composer.messageComposeDelegate = context.coordinator
        composer.recipients = [phone]
        composer.body = body
        return composer
    }
    func updateUIViewController(_ controller: MFMessageComposeViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }
    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let onDone: (MessageComposeResult) -> Void
        init(onDone: @escaping (MessageComposeResult) -> Void) { self.onDone = onDone }
        func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                          didFinishWith result: MessageComposeResult) {
            onDone(result)
        }
    }
}
