# Text While You Drive Legally — SPEC (v1, Dec 21, 2026)

Carson's order, Dec 21, 2026, 04:30 CST: "start texting while driving." This lifts his Dec 19 gate (the app was to wait until VoicePerfect, Hearing by Sight, Meetings and Family Table were all perfected). Carson ruled; v1 is built. Name settled by Carson Dec 19, 2026. Design law: `~/workspace/CARSON-DESIGN-LAW.md`. Locked design + feasibility: `~/workspace/voiceperfect/DRIVING-APP-LOCKED-DESIGN-2026-12-10.md` and `DRIVING-APP-FEASIBILITY-2026-12-10.md`. Lineage: this project continues the Dec 11, 2026 Drive Queue build (record in `BUILD1-REPORT-2026-12-11.md`, kept in this folder) under Carson's settled name, on VoicePerfect's proven core.

Bundle ID: `com.victoryontherock.textwhileyoudrive` · Version 1.0, build 2 · Repo: `pastorcarsoncole/text-while-you-drive` (local; GitHub creation pending — see Gates).

## The one job

Send and hear texts while driving, **entirely by voice**. No touching, no looking, no typing at any step of the driving chain.

## What it is built on

VoicePerfect's proven machinery, not a reinvention: the DictationController/DictationCore ears (VoicePerfect build-43 lineage, phone-proven Dec 10, 2026 — one owner of the mic, generation-guarded callbacks, synchronous teardown, stall-watching), the learned-names/word-fixes memory, the honest light shaping (Professional / Heartfelt / Bold, numbers never touched, a gutted rewrite is thrown away whole), and — added in this v1 — VoicePerfect's text polish in the chain: **dedupe** of recognizer stutters and **think/thank by context** (see `DrivingEngine.js`: `thinkThank`, `dedupe`). The command brain is `DrivingEngine.js`, bundled and run through JavaScriptCore — the exact file the harness proves (`node harness-driving.js`, **56/56**, Dec 21, 2026: the 47 Drive Queue cases plus 9 polish cases).

## The voice chain (all spoken, whole-utterance commands only)

1. **Parked setup, once:** phone mounted, plugged in. Pick 5–15 **driving people** from contacts (short list = names come out right first time in cab noise). Mic/speech/contacts permissions are asked inside the app, parked — never a trip to Settings.
2. **START DRIVE** (parked tap, or the giant START AGAIN after a stop). App speaks: *"Listening. Who are we texting?"* The mic opens ready; cold open is always parked with the mic dead.
3. **"Text Jim"** → matched against the driving list (exact / alias / learned; fuzzy only for longer names, never Jim-vs-Tim). Two Jims → asked aloud by last name or number, never guessed. No match → said plainly, still listening.
4. **Talk the text.** Ends on **"I'm done"** (only as the closing chunk — "I'm done with the old roof" mid-message is words) or on ~4 seconds of silence, and the app says which happened.
5. **Polish + read-back:** the words are cleaned (dedupe, think/thank, learned word-fixes, capitals) and spoken back with the short menu: **Professional / Heartfelt / Bold** (shaped, then read back automatically; **"Original"** always recovers the driver's own words) · **Read it back** · **Fix a word** (wrong → which one if twice → right; the fix is learned on the phone; two failed tries max at speed) · **Add more** · **Scrap it** (with voice **Undo**).
6. **"Send it"** → the **whole screen turns green: TAP ANYWHERE**. One touch, no aiming, no reading. Or say **"cancel"**.
7. **"What's queued?"** speaks the queue. **"I'm parked"** ends the drive. **"Stop listening"** (voice, or the always-visible red STOP LISTENING button) kills the mic at once. The mic also dies on background, interruption, and app exit — a mic left listening is dangerous, and this app never does it.

## The Apple wall — said plainly, in the app and here

Apple forbids three things the dream version wants, and no honest app can do them (verified in the feasibility record; the app itself says this on its parked screen):

- **No app can send a real text from your number by itself.** So the whole-screen tap **queues** the message in motion — one touch, eyes up, exactly Carson's gesture — and parked, one big SEND TO (NAME) button opens Apple's own pre-filled message sheet; the driver taps Apple's Send, and only Apple's `.sent` takes it out of the queue. Nothing in the app ever says "sent" before Apple does.
- **No app can read your incoming texts.** Incoming texts are Siri's job ("Hey Siri, read my messages"), and the parked screen says so. When Siri reads a text aloud, the driver's reply road is this app's chain from step 2.
- **No silent sending, no covering Apple's Send button, no wake word but Siri's.**

Roads that would make the whole screen truly send (our own network, or a paid SMS relay number) remain Carson's priced business decision — costed in the locked design doc, not chosen, not built, not faked here.

## The safety law (built in, stated in the app)

- For **hands-free, eyes-free** use only: phone mounted, plugged in, never in hand.
- The app **never asks the driver to read or tap** anything in motion. The driving screen is one state at a time — a coloured dot, one giant word (WHO? / TALK / SAY IT), the person's name — and everything on it is also spoken. The driver never needs it.
- If the voice chain can't complete hands-free, the app **waits or queues** — it never demands the screen. Anything that needs eyes gets: pull over for this one.
- A red light is still driving. Careless driving law sits over everything. Know your province's law (the design target is Alberta's hands-free rule, AR 113/2011: voice, or one touch to transmit). The app never claims "legal" or ticket-proof as a promise — the name is Carson's; the claim on screen is only: *built for voice and one touch*.
- Bare counts only: the app counts event kinds, never words, names, or numbers. No server, no account, nothing leaves the phone.

## Screen

Dark cab face. Parked: title, the queue first (READY TO SEND), START DRIVE, driving people, the command card. Driving: one state, whole-screen colour (green listening), giant words, slim hideable command strip ("Help" brings it back by voice), red STOP LISTENING always visible. Confirm: the whole screen is the button. Unique icon (dark cab, green whole-screen circle, amber road, mic).

## Proven / not proven (Design Law §4)

1. **Last failure:** new app, none of its own. Family failures designed against: build-42 mic gate (generation controller + unconditional teardown), build-44 giant-button screen (content-first, slim controls), build-45 empty first touch (no people = ADD YOUR PEOPLE FIRST; queue survives cold open and shows first).
2. **Real rendered screenshots: NOT YET.** This box is Linux — no Xcode, no simulator, no swiftc. `renders/` holds the Dec 11 lane's layout renders (labelled, not proof). Real screenshots come off the Codemagic Mac / Carson's phone viewport, normal and large text, before any phone sitting is offered.
3. **Cold open + saved state:** engine-proven (JSON round-trip; cold open forces parked, mic dead, people + queue intact). On-device owed.
4. **First-touch walk:** harness walks Carson's order — start → Text Jim → which Jim → dictate → I'm done → tones → fix a word → send it → tap anywhere → I'm parked → Apple's sent clears the queue.
5. **Stop and silence:** engine + controller paths proven in harness/code (voice stop, button, background kill, mic closes before TTS so the app never hears itself). Cab/Bluetooth/interruption proof is owed on a real phone.
6. **Surgical:** VoicePerfect code was copied read-only in the Dec 11 lane and never edited there; this v1's changes are the rebrand, the bundle ID, and additions-only polish in the engine (harness grew 47 → 56, nothing removed).

**Swift has NOT been compiled** (no swiftc here). The first Codemagic run is the compile gate; small fixes may be needed.

## Gates before TestFlight (exact, in order)

1. **GitHub repo creation** — `pastorcarsoncole/text-while-you-drive` does not exist yet and `gh` on this box is not logged in. Creating it needs Carson's GitHub sign-in (Google SSO) in a browser — a parent-agent/desk step, NOT a password ask. Once the repo exists, the proven SSH route (CONNECT tunnel via `~/workspace/github-push/proxy-connect.py`, key `/home/hatch/.ssh/id_ed25519`, `UserKnownHostsFile=/home/hatch/.ssh/known_hosts`) pushes this code.
2. **App Store Connect record** (desk sitting, Carson's Apple ID): Apps → + → New App → iOS, name **Text While You Drive Legally** (review risk on the name is Carson's call, flagged in the locked design doc), English (Canada), bundle ID `com.victoryontherock.textwhileyoudrive` (register in Certificates, Identifiers & Profiles first if the dropdown lacks it), SKU `text-while-you-drive`, full access.
3. **Codemagic onboarding** (web UI): add the repo as its own app, reuse the "Codemagic" ASC integration. Then start **Build branch = main**, check the created build's commit hash immediately, cancel if stale. `codemagic.yaml` in this repo is ready (harness step first, TestFlight only).
4. **Ears refresh:** before the build that goes to a phone, swap in VoicePerfect's current DictationController/Core once the VoicePerfect polish lane (Job 1) lands, re-run the harness. This snapshot's controller is the phone-proven build-43 lineage — safe, not newest.

## The first phone test must prove (parked, driveway, engine on, passenger observing)

1. Cold open → parked, queue + people intact, mic dead. START DRIVE → "Text Morgan" → dictate at cab noise → "I'm done" → read-back is the cleaned text (think/thank + dedupe right on Carson's real sentences).
2. Tone by voice → auto read-back → "Original" recovers his exact words. Fix a word → learned → next dictation comes out right.
3. "Send it" → whole green screen → one blind tap → "Queued for Morgan" — and the app never says sent. "I'm parked" → SEND TO MORGAN → Apple's sheet → Apple's Send → queue empties.
4. Scrap + Undo by voice. "What's queued?" spoken. STOP LISTENING by voice and button; mic provably dead on background, on a Siri interruption, and on an incoming call — and clean recovery after.
5. Bluetooth/car-audio handoff: mic closes while the app speaks, reopens after; no self-commanding.
6. Large text (his bigger letters) — parked screen and driving screen unbroken, one screen at a time, no stacking or ghosting on scroll.

**Never tested by Carson while driving.** Passenger-operated observation only on later drives.

## Addendum — the Android car build (Dec 29, 2026)

On Carson's Dec 29 order ("Finish and perfect Texting While Driving.
It needs its own screen"), the Car Screen Kit's Road 1 was built: a
complete signed Android APK of this same app — same byte-identical
`DrivingEngine.js` (Node harness 56/56 + a new Rhino harness 15/15),
motion-lock per the kit package §4, the parked send via SmsManager
under the same confirmed-send honesty contract, in-motion queueing
unchanged. Full record: `ANDROID-BUILD-2026-12-29.md`; code in
`android/`. Gates above are unchanged for iOS, except gate 1 (GitHub
repo) which is CLOSED — the repo exists and is pushed (Dec 26). The
car proof on a real device is still owed before anything is called
working; Carson's unit-#1 tablet is his purchase (kit package §7).

## Pricing (standing recommendation, Carson decides)

Unchanged from the Dec 11 lane: CA$24.99/year standalone (7-day free trial) once it can ship; the real road is the VoicePerfect Family bundle CA$59.99/year. No free tier with ads — a driving app with ads is a safety and review problem. Command card free forever.
