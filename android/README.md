# Text While You Drive Legally — Android (the Car Screen build)

Built Dec 29, 2026, on Carson's order: "Finish and perfect Texting While
Driving. It needs its own screen." This is Road 1 of the Car Screen Kit
(`../CAR-KIT-PACKAGE.md` §8): our own signed Android build, installed
directly on the kit screen — no store stands between us and the driver.

## What this is

The same app as the iOS v1 (`../SPEC.md`), on the same brain:

- **`DrivingEngine.js` runs byte-identical.** build.sh copies it fresh
  from the iOS bundle on every build, hash-checks it, runs the Node
  harness (56/56) against it, and runs a second harness
  (`tools/RhinoHarness.java`) proving the same file gives the same
  answers under Rhino — the JS runtime this build ships
  (`EngineBridge.java`, interpreted mode, as Android requires).
- **The shell mirrors the Swift shell's discipline:** speak → listen →
  engine → speak; mic destroyed before the app talks (it never hears
  itself); mic dead on background, interruption, and Stop; cold open
  always parked with people and queue intact; silence ends an
  utterance at 4s (dictating) / 2.2s (commands); "I'm done" ends
  dictation only at the end of the words, by the engine's own rule.
- **The driving face is the v1 face:** one state at a time, one giant
  word (WHO? / WHICH ONE? / TALK / FIX IT / SAY IT), the person's
  name, the words, the queue count, the hideable command strip, and
  STOP LISTENING always visible. Confirm is Carson's whole screen:
  green, TAP ANYWHERE, one touch, no aiming.

## The Android differences (the platform's own, stated plainly)

1. **MOTION-LOCK — headline feature** (`MotionGate.java`, package §4).
   GPS speed above ~8 km/h = moving: the parked surface (queue,
   people, anything to read) **cannot open**. The lock releases only
   when the car is truly parked: speed under 2 km/h sustained 10
   seconds, or the driver says "I'm parked" while stopped ≥5 seconds
   (the package's voice-override road). Saying "I'm parked" while
   moving is refused out loud by the shell and never reaches the
   engine. A red light is still driving — crawling keeps the lock on.
2. **The parked send is real, and "sent" is still earned.** Android
   lets an app send an SMS itself, so parked, SEND TO (NAME) sends
   the text from the driver's own number via SmsManager. The message
   leaves the queue **only** when the phone reports the send went
   through (the engine's platform-confirmed-send door — the same
   honesty contract as Apple's `.sent` on iOS). A failed send is
   spoken plainly and the message stays queued. **In motion nothing
   sends:** "Send it" + the whole-screen tap queues, in the engine's
   own words. The stronger in-motion road (package §9.4) is not spent
   before it is proven in Carson's car.
3. **Kiosk shape** (package §5): boots toward the app
   (`BootReceiver`), lock-task mode when the tablet is provisioned
   device-owner, screen held awake while a drive is live. Full
   device-owner provisioning is a bench step when a tablet exists:
   `adb shell dpm set-device-owner com.victoryontherock.textwhileyoudrive/.AdminReceiver`
   (an admin receiver is the one piece that lands with provisioning —
   the app runs identically without it; it just can't pin itself).
4. **Permissions are asked in-app, parked** — mic, texts, location —
   from the parked screen's one button, never a trip to Settings.
   No internet permission exists in this app: no server, no account;
   nothing leaves the phone but the driver's own texts. Bare counts
   only, on-device, exactly as the engine keeps them.

## Build

```
./build.sh        # -> dist/text-while-you-drive.apk
```

Needs JDK 17 on PATH and an Android SDK at `$ANDROID_SDK_ROOT`
(default `~/tools/android-sdk`) with `platforms;android-34` and
`build-tools;34.0.0`. No Gradle, no Maven: the only dependency is the
vendored Rhino jar (`libs/rhino-1.7.15.jar`, Mozilla Public License
2.0 — the engine runtime). Signing uses the project's own key in
`signing/` (generated on first build; password beside it; neither is
in git — custody note in the Dec 29 build report).

Install on a kit tablet or test phone: `adb install -r dist/text-while-you-drive.apk`
— or copy the APK to the device and tap it. This is Carson's unit-#1
road; the phone companion copy still goes through the stores later.

## Not proven (held words, on purpose)

A compiled APK is not a proven app. Still owed, in Carson's car, per
`../FIELD-PROOF-PLAN.md` adapted to the kit screen (package §9.1):
parked driveway sitting, passenger-observed drives, motion-lock
engage/release on real roads (and NOT at a red light), mount and cold
proofs, mic⇄voice handoff over the car's Bluetooth, stop-and-silence
battery. Nothing is marketed and no kit is sold before that proof
lands and Carson says go.
