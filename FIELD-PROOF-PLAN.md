# VoicePerfect Driving — FIELD-PROOF PLAN (written Dec 11, 2026)
## For the ONE consolidated phone sitting, when Carson says so. Nothing here is asked of Carson until then.

Design Law §4 + `real_device_field_proof` + `shipped_build_proof` govern this plan. The sandbox has proven the command engine (harness 47/47 on the exact bundled `DrivingEngine.js`, re-run Dec 11, 2026). Everything below is what **only Carson's real phone, in a real vehicle,** can prove. Until this sitting passes, the words *working*, *live*, and *finished* are held for every behaviour on this page.

## What the sandbox cannot prove (named before the build is ever offered)

1. **Ears in a real cab** — recognition of "Text Jim", "I'm done", and the seven menu commands over engine/road noise, through the vehicle's Bluetooth or car audio, at Carson's real speaking volume.
2. **Mic ⇄ voice handoff** — the mic fully closing before the app speaks and reopening after, over Bluetooth, every time, with no self-hearing and no deaf gap (the family has bled here before: VoicePerfect build 42).
3. **Interruption recovery** — a real phone call, Siri, or a navigation prompt mid-dictation and mid-read-back: audio yields, nothing is lost, listening resumes or says plainly why it can't.
4. **Stop and silence on the device** — STOP LISTENING (button and voice) killing speech *mid-word*; backgrounding mid-speech; closing mid-listen; in every case total silence at once, and the mic provably dead afterwards.
5. **Resumed state** — leave the app mid-drive (fuel stop), come back: cold open is parked, people and queue exactly as left, nothing auto-listens.
6. **Incoming texts (Road 1 truth)** — the app cannot read incoming SMS (Apple's wall, said plain in the app). The sitting proves the *Siri* road the app points to: "Hey Siri, read my messages" over the same Bluetooth, while Driving stays out of the way.
7. **The whole-screen tap in the real world** — mount vibration, a gloved or cold hand, one blind tap landing the queue confirm; and the parked Apple sheet: SEND TO opens it pre-filled, Apple's Send tapped, only `.sent` clears the queue.
8. **Battery and heat** on a real drive with the screen held awake in Drive Mode.

## The sitting (three parts, one appointment, passenger present)

**Part A — Parked, driveway, engine on, Bluetooth connected (≈15 minutes).**
Seed first: Carson's real driving people added parked; one message already queued from a previous session (saved state, not clean slate); phone text size at Carson's normal **and** one pass at his largest.
Walk in Carson's order: START DRIVE → "Text Jim" (a name he actually says weekly; if two Jims, the which-one question) → dictate a real message → "I'm done" → hear it read back → one tone ("Heartfelt") → hear the rewrite → "Original" → "Fix a word" (a name he corrects often) → "Send it" → whole-screen tap → "What's queued?" → "I'm parked" → parked SEND TO → Apple's sheet → Apple's Send → confirm the queue empties and nothing claims "sent" before Apple's `.sent`.

**Part B — One short real drive, passenger operating and observing (≈15 minutes).**
The driver never touches or looks at the phone. Passenger starts Drive Mode before moving off. Two full loops to two different people, one dictated while turning/accelerating (noise change), one incoming text handled by Siri. Passenger notes only: did every command land first try; was the read-back clear over road noise; did anything speak over the driver; did the mic ever stay hot after a stop.

**Part C — Stop and silence battery (parked, 5 minutes).**
STOP while the app is mid-read-back → silence at once. Background mid-speech → silence. Close mid-listen → silence, and reopening shows parked with the mic dead. A real incoming call mid-dictation → after the call, the app says where it stands or stays parked-quiet; it never resumes listening on its own. Repeat the STOP check once more after all of the above (a stop that works once and fails later is a fail).

## Permanent regression walk (every future field proof of this app, for its life)

- Build-42 gate: after any app speech, the mic must be live again within the spoken flow — never a dead listener with no plain statement.
- Build-44/45 first touch: his people findable by voice first try; no empty screen where a match exists; no dead label on cold open.
- DONE doorway: after "I'm done," commands spoken immediately must act; none of their words land in the message.
- Sent means gone: a parked-sent message never reappears in the queue; a cancelled Apple sheet leaves it queued, honestly labelled.

## Pass marks

Every Part A step lands first try or is named a defect in the shipped build. Part B: zero touches, zero glances needed, both loops complete. Part C: silence at once, every time, twice. Any failure reopens the defect in the build — the phone's report is the verdict, never explained away — and the fix is re-proven in a fresh real run before the word *working* is used.
