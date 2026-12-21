# VoicePerfect Driving — TONIGHT'S VERIFICATION PASS, Dec 11, 2026 (21:26 CST direction)

Carson's direction tonight: now that VoicePerfect basics are perfected, Texting While Driving Legally is next. Build 1 already existed from earlier today (see `BUILD1-REPORT-2026-12-11.md`); this pass re-verified it end to end, closed what could be closed from this box, and wrote the field-proof plan. Read first, whole: `CARSON-DESIGN-LAW.md`, `DRIVING-APP-LOCKED-DESIGN-2026-12-10.md`, skills `shipped_build_proof` + `real_device_field_proof`.

## What stands built (unchanged this pass — verified, not rewritten)

Native iOS app at `~/workspace/voiceperfect-driving/`, bundle `com.victoryontherock.voiceperfectdriving`, build 1, unique icon. One job: Carson's locked flow — parked START DRIVE → "Text Jim" (short driving-people list; two matches asked aloud, never guessed; learned names and learned word-fixes on-phone) → dictate → "I'm done" (or an honest 4-second silence) → automatic read-back → Professional / Heartfelt / Bold (light on-phone shaping, auto-read-back, Original always recovers, numbers never touched) / Read it back / Fix a word (two tries max at speed) / Add more / Scrap it + Undo / "Send it" → **the whole screen becomes one green button** → queued → "I'm parked" hands everything back as a simple list; parked, one big SEND TO per message opens Apple's pre-filled sheet and only Apple's `.sent` clears it. Always-visible red STOP LISTENING in Drive Mode; "Stop listening" by voice; mic dies on background, stop, and before every spoken line; cold open is always parked with people + queue intact. Bare counts only (event kinds — no words, names, or numbers in logs). No server, no account, no spend. Printable COMMAND-CARD.pdf + in-app card.

## Two places tonight's brief and the locked design differ — the locked design governs, said plain

1. **"Incoming texts read aloud as they arrive."** No app can read incoming SMS/iMessage — Apple's wall, verified in the feasibility research and stated in one plain sentence inside the app. On this road, incoming is Siri's job ("Hey Siri, read my messages"), and the app says so parked. The banking/code rule is therefore satisfied the strong way: this app never reads an incoming message aloud at all, so it can never read a code aloud. If Carson ever funds Road 2 (our network) or Road 3 (relay), in-app read-aloud arrives with those roads and the code-type suppression rule must be built and proven then — it is written into the locked design's NEVER PROMISE list until then.
2. **"The driver says SEND."** He does — "Send it" is the voice command. What it triggers is Carson's own locked whole-screen tap (the deliberate safety confirm), and the tap queues honestly; nothing claims "sent" until Apple's sheet reports `.sent` parked. Voice-only send exists only on Roads 2/3, which remain Carson's priced business decision.

## Verified tonight (sandbox line — what this box actually proved)

- **Harness re-run by this lane: 47 passed, 0 failed** (`harness-driving.js`, Node, the exact `DrivingEngine.js` bundled in the app — no mirror). Covers: mid-sentence commands never firing, "send it tomorrow" inside a message staying words, curly apostrophes, duplicate names asked aloud, Tim ≠ Jim, misheard long names, two-try fix cap, scrap/undo, honest queued wording, bare counts.
- **Code audit of the full loop** (`ContentView.swift`, `DictationController.swift`, `DrivingEngine.js` read whole): mic closes before TTS and reopens only after speech finishes (`tick()` gates on `isSpeaking`); `stopEverything()` stops the synthesizer at `.immediate` and tears the session down; AVAudioSession interruption observer present; scene-phase change stops everything; denied mic never loops (`phase == .failed` parks listening); idle timer held only in Drive Mode; state persists across cold opens with mode forced to parked.
- **Renders checked against the code's own words and colours** (`renders/` 1–6 + icon + command card): parked queue, WHO?, dictating, menu/read-back, whole-screen queue, large text. These are layout renders from the exact shipping strings/type — **labelled NOT proof**, per Design Law §4.2. Real screenshots require the Codemagic Mac or the phone; neither exists on this Linux box.
- **codemagic.yaml reviewed**: harness step runs before the build; TestFlight only; no App Store submission. Correct as queued.

## NOT proven (field line — held words)

Swift has **not been compiled** (no swiftc/Xcode here) — the first Codemagic run is the compile gate. Cab-noise recognition, Bluetooth mic⇄voice handoff, interruption recovery, STOP immediacy on device, background/close silence, resumed state, Siri incoming road, whole-screen tap in a moving vehicle, battery/heat: **all unproven by any sandbox**, each named with its exact proof in `FIELD-PROOF-PLAN.md`. The words *working*, *live*, and *finished* are held for all of them until the one consolidated sitting passes.

## Gates still open (unchanged from Build 1, re-checked tonight)

1. **Merge build-56+ ears.** The driving app carries the build-45-era `DictationController/Core` (byte-identical to the local repo snapshot, itself of phone-proven build-43 lineage). The b56 keeper/colours/accent ears live with the b57 lane / GitHub `pastorcarsoncole/voiceperfect`. **Attempted tonight: `git fetch` failed both ways (direct SSH reset; proven CONNECT-proxy form refused)** — GitHub is unreachable from this session, so the merge could not be done or verified tonight. Do NOT ship Driving on the older ears; swap in b56+ when reachable, re-run harness.
2. **ASC record** for the bundle ID — desk sitting with Carson's Apple ID (exact steps in the Build 1 report). Not done; not askable tonight.
3. **Codemagic app + GitHub push** of this repo — blocked by the same unreachable GitHub; queue behind b57/HBS, one heavy build at a time.
4. **Store name** — "Texting While Driving Legally" carries Guideline 1.4.5 / misleading-claim risk; recommended "VoicePerfect Driving — Hands-Free Texts." Carson's call, at submission time, not tonight.

## Design Law §4, item by item

1. Last failure: new app — family failures designed against and re-walked in the field plan (b42 mic gate, b44/45 first touch, DONE doorway, sent-means-gone).
2. Real rendered screenshots of the actual app: **owed** (no Mac/simulator here); layout renders labelled not-proof stand in the folder, honestly named.
3. Cold open / saved state / big letters: engine + code-path tested (JSON round-trip, parked-forced cold open, queue survives; large-text render reviewed); on-device owed.
4. First-touch walk: harness walks Carson's order end to end; on-device owed.
5. Stop and silence: code paths verified (immediate synthesizer stop, background kill, interruption observer); on-device owed — named in the field plan, Part C.
6. Surgical: no VoicePerfect code edited; the engine is one bundled file, harness-proven as shipped.

**Bottom line:** the app is built and engine-proven as far as this box can prove anything. What remains is not more code — it is the b56+ ears merge (GitHub unreachable tonight), the desk-sitting ASC record, the first Codemagic compile, and then the one consolidated phone sitting in `FIELD-PROOF-PLAN.md`, when Carson says so. Nothing was asked of Carson.
