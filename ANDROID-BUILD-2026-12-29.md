# Text While You Drive Legally — ANDROID CAR BUILD (Dec 29, 2026)

Carson's order, Dec 29, 2026, 04:59 CST: "Finish and perfect Texting
While Driving. It needs its own screen." This build is Road 1 of the
Car Screen Kit (`CAR-KIT-PACKAGE.md` §8) — the package's named top
open item ("the Android car build does not exist yet", §9.2) — now
built. The iOS v1, its SPEC, and its gates are untouched.

## What was built

A complete, signed, installable Android app in `android/`:

- **APK:** `android/dist/text-while-you-drive.apk` (688,751 bytes),
  package `com.victoryontherock.textwhileyoudrive`, version 1.0
  (versionCode 2, matching the iOS build number), minSdk 26,
  targetSdk 34. Signed with the project's own new key
  (CN=Victory on the Rock; SHA-256 a2dcc4b7…f1e41 — custody below).
- **One engine, byte-identical.** The APK's bundled
  `assets/DrivingEngine.js` md5 `e4add2c23832ae46ed29e112b520fc5c`
  equals the iOS bundle's exactly (verified from inside the APK).
  build.sh copies it fresh from the iOS bundle on every build,
  hash-checks it, and refuses to build on drift.
- **The shell mirrors the Swift shell** (`MainActivity.java`,
  `Voice.java`): speak → listen → engine → speak on a 250 ms tick;
  mic destroyed before TTS speaks (never hears itself); mic dead on
  background and on Stop; cold open always parked, people + queue
  intact; utterance ends on the engine's own "I'm done" rule or on
  silence (4.0 s dictating / 2.2 s commands); the driving face is the
  v1 face (one giant word, name, words, queue count, hideable strip,
  STOP LISTENING always visible); confirm is the whole green screen.
- **MOTION-LOCK** (`MotionGate.java`) per package §4: GPS > ~8 km/h
  ⇒ the parked surface cannot open; release only at <2 km/h
  sustained 10 s, or "I'm parked" spoken while stopped ≥5 s;
  "I'm parked" while moving is refused out loud by the shell and
  never reaches the engine. Crawling never releases it — a red light
  is still driving.
- **The parked send, honestly** (package §9.4 honoured): Android's
  SmsManager sends from the driver's own number; the message leaves
  the queue ONLY on the phone's send confirmation (the engine's
  platform-confirmed-send door, the same contract as Apple's .sent);
  a failed send is spoken and the message stays queued. **In motion
  nothing sends** — the whole-screen tap queues, in the engine's own
  words. The stronger in-motion road is not spent before the car
  proof.
- **Kiosk shape:** boot receiver, lock-task when device-owner
  provisioned, `AdminReceiver` present for the bench provisioning
  command (README), screen awake while a drive is live, permissions
  asked in-app on the parked screen, **no internet permission at
  all** — no server, no account, bare counts on-device.

## Verification (evidence, not claims)

- Node harness on the exact bundled engine: **56 passed, 0 failed**
  (re-run Dec 29, 2026, and on every build via build.sh).
- **Rhino harness: 15 passed, 0 failed** — a new harness
  (`android/tools/RhinoHarness.java`, runs on every build) replaying
  the core walk through the engine's JSON doors under Rhino, the
  JS runtime the Android build actually ships: two-Jims ambiguity,
  dictation + polish, the full honesty chain (confirm never claims
  sent; one tap queues; only a confirmed send clears the queue),
  stop-and-silence, stripDone edges.
- **Compiled from clean on this box** (JDK 17 + SDK platform 34 /
  build-tools 34, command-line aapt2/javac/d8 — no Gradle, the only
  dependency is the vendored Rhino 1.7.15 jar). Toolchain note:
  sdkmanager cannot cross this VM's authenticated proxy (Java
  CONNECT failure), so the SDK components were fetched as direct
  zips from dl.google.com and laid out by hand under
  `~/tools/android-sdk`; keytool's first key generation is slow on
  this box (minutes, not a hang).
- APK inspected after signing: package/version/permissions as above;
  engine asset hash matches the iOS bundle (above).

## Design Law §4 accounting

1. **Last failure:** new platform, none of its own; the family
   failures (build-42 mic gate, build-44 giant buttons, build-45
   empty first touch) are designed against exactly as the iOS v1
   was — same engine, same face, generation-safe mic discipline.
2. **Real rendered screenshots: NOT YET** — no Android device or
   emulator exists on this box; screenshots come off the first real
   tablet/phone the APK is installed on, normal and large text,
   before any proof sitting is offered. The APK is NOT claimed
   working on a device.
3. **Cold open + saved state:** engine-proven (JSON round-trip,
   harness); the shell forces parked on cold open as iOS does.
   On-device owed.
4. **First-touch walk:** harness walks Carson's order end to end on
   both JS runtimes. On-device owed.
5. **Stop and silence:** engine + shell paths proven in harness and
   code (voice stop, button, background kill). Cab/Bluetooth proof
   is owed on a real device in a real car.
6. **Surgical:** the iOS code was not touched. `codemagic.yaml` was
   not touched. Everything here is a new `android/` tree.

## Signing-key custody

`android/signing/twd.keystore` + `keystore-password.txt` were
generated by build.sh on first build and are **gitignored, on this
box only**. Every future kit APK must be signed with THIS key or
updates will not install over unit #1. If the box is ever replaced,
the key must be carried over from backup — losing it means
uninstall/reinstall on every shipped screen. Flagged for the parent
agent: consider moving custody into the family credential store.

## Gates — what remains, and whose step each is

1. **ASC record for the iOS app** (SPEC gate 2) — UNCHANGED, still
   owed: a browser step on App Store Connect with Carson's Apple ID
   session; if Apple demands a verification code, it becomes
   Carson's tap in a batched desk sitting. **Not attempted here: a
   generic subagent has no live browser.** Parent agent to run it
   as a browser task.
2. **Codemagic onboarding for the iOS app** (SPEC gate 3) — same
   status and same road as (1). The GitHub repo already exists and
   is pushed (origin `pastorcarsoncole/text-while-you-drive`,
   local main == origin/main at f24cda0 before this build), so gate
   1 of the SPEC is CLOSED — the SPEC text predates the Dec 26 repo
   creation.
3. **This Android work is committed locally, NOT pushed.** Push via
   the proven SSH route when the parent agent/Carson wants it on
   GitHub (Codemagic does not need it — the kit road is direct
   install — but the repo is the family's record).
4. **First device install + the car proof** — needs a physical
   Android device: Carson's unit-#1 tablet purchase is his step
   (package §7; no purchase was made here). After that, the proof
   is `FIELD-PROOF-PLAN.md` adapted to the kit screen (package
   §9.1), passenger-observed, never Carson driving solo.
5. **Ears refresh** (SPEC gate 4) still applies to the build that
   goes to a phone: swap in VoicePerfect's current
   DictationController/Core on the iOS side when the VoicePerfect
   polish lane lands, re-run the harness. The Android shell's ears
   are Android's own SpeechRecognizer — their cab proof rides gate 4.
