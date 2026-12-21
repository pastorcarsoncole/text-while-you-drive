# VoicePerfect Driving — BUILD 1 CODE + PROOF, Dec 11, 2026
Carson: "start building all of the VoicePerfect apps." This lane: Driving + Translation gate. Read whole first: CARSON-DESIGN-LAW.md, DRIVING-APP-LOCKED-DESIGN-2026-12-10.md, DRIVING-APP-FEASIBILITY-2026-12-10.md. No VoicePerfect b57/HBS code touched; load was 6–15 from other lanes, so no heavy build was started — Codemagic is queued honestly, below.

## What was built (Road 1 Drive Queue — the only no-spend honest road)
Native iOS app, `~/workspace/voiceperfect-driving/`, bundle `com.victoryontherock.voiceperfectdriving`, build 1, unique icon (dark cab, green whole-screen circle, amber road, mic).

Carson's locked flow, whole: parked **START DRIVE** → "Listening. Who are we texting?" → **"Text Jim"** (short driving list; two Jims asked aloud by last name/number, never guessed; aliases like "Babes"; long-name mishear tolerance, never Jim-vs-Tim) → dictate → **"I'm done"** (end-of-message only; 4-second silence also ends it and says so) → spoken menu: **Professional / Heartfelt / Bold** (VoicePerfect's light on-phone shaping, auto-read-back, "Original" always recovers, numbers never touched) / **Read it back** / **Fix a word** (wrong→which one if twice→right, sentence read back, fix learned on-phone, two failed tries max at speed) / **Add more** / **Scrap it + Undo** / **Send it** → **the WHOLE SCREEN becomes one green button**. Plus "What's queued?", "I'm parked", "Help" (brings the small command strip back), "Hide commands", "Stop listening" + always-visible red STOP LISTENING.

**The Apple wall, in the app's own words:** the whole-screen tap **queues** — "Queued for Jim. It sends from your number when you're parked." Parked, one big SEND TO JIM opens Apple's pre-filled sheet; only Apple's `.sent` removes it from the queue. Nothing ever says "sent" early, reads incoming texts (parked screen sends people to Siri for that), or claims legal/ticket-proof. Parked screen + command card carry: mount, plugged in, never in hand, red light is still driving, pull over if it needs eyes, know your province's law (Alberta AR 113/2011 voice/one-touch is the design target; careless driving sits over everything).

Engine: `DrivingEngine.js` bundled in the app and run via JavaScriptCore — the exact file the harness runs, no mirror to drift. Commands fire only as whole spoken chunks; "send it tomorrow" inside a message is words. Mic fully closes before TTS and reopens after; mic dies on background/interruption/stop; cold open always parked with people+queue intact; denied mic never loops. Bare counts only (kinds, no words/names/numbers). No server, no account, no spend. Printable `COMMAND-CARD.pdf` (huge type, "learn it parked") + in-app card.

## Proven / not proven (Design Law §4, item by item)
1. Last failure: new app, none — but the family failures are designed against (build-42 mic gate: generation controller + unconditional teardown; vanishing lines: see gate 1 below; empty first touch: no people = big ADD YOUR PEOPLE FIRST, queue first on cold open).
2. **Real rendered screenshots: NOT YET.** This box is Linux, no Xcode/simulator/swiftc. `renders/` are layout renders from the exact colours/type/words at 393×852 (parked+queue, WHO?, TALK live words, menu/read-back, whole-screen, large text) — looked at, overlaps fixed — labelled NOT proof. Real screenshots come off the Codemagic Mac/phone.
3. Cold open/saved state: engine-tested (JSON round-trip, cold-open forces parked, queue survives); on-device still owed.
4. First-touch walk: harness walks Carson's order start→Text Jim→which Jim→dictate→I'm done→tones→fix→send it→tap anywhere→I'm parked.
5. Stop/silence: engine + controller paths (stop listening whole-chunk and button, background kill, mic-before-TTS); cab/Bluetooth/interruption proof owed on a real phone.
6. Surgical: VP code copied read-only, never edited.

**Harness: 47/47 passed** (`harness-driving.js`, exact bundled engine, messy speech: mid-sentence commands, curly apostrophes, rambling menu speech queues nothing, Tim≠Jim, "Morgam", duplicate numbers, two-try cap, learned Hendrix, stray taps, cancel from confirm, honest queued wording, bare counts).

Swift has NOT been compiled (no swiftc here). First Codemagic run is the compile gate; expect small fixes possible.

## Gates before TestFlight (exact)
1. **Merge build-56 ears.** The repo snapshot copied is build-45-era (`CURRENT_PROJECT_VERSION 45`); the b56 keeper/colours/accent work lives with the b57 lane. Do NOT ship Driving on older ears — swap in b56+ DictationController/Core when that lane lands, re-run harness.
2. **ASC record (desk sitting, Carson's Apple ID):** App Store Connect → Apps → + → New App → iOS, name (see naming below), primary language English (Canada), bundle ID `com.victoryontherock.voiceperfectdriving` (register it first in Certificates, Identifiers & Profiles if the dropdown lacks it), SKU `voiceperfect-driving`, full access. No price/IAP needed for TestFlight.
3. **Codemagic:** add this repo as its own app (needs a GitHub repo push — not done this lane), reuse the "Codemagic" ASC integration; signing via same team certificate road as VoicePerfect (no private key was copied by this lane). `codemagic.yaml` ready: harness step first, TestFlight only. Queue behind b57/HBS — one heavy build at a time.
4. **Name for the Store (Carson's call, review risk plain):** "Texting While Driving Legally" invites Guideline 1.4.5 + misleading-claim rejection. Recommend **"VoicePerfect Driving — Hands-Free Texts"**, subtitle "Talk it on the road. Send it parked." Family name kept in our documents either way.
5. **Parked phone test only** (never Carson testing while driving): driveway, engine on, Bluetooth, passenger observing later drives only. Siri/App Shortcut launch, Voice Control "Tap Send", Shortcuts bridge = named experiments after V1 proves, never promises.

Roads 2/3 (own network / paid relay, where the whole screen truly sends) remain Carson's priced business decision — this build spends nothing and fakes nothing.

## Pricing recommendation (Baruch decides, CAD)
Driving alone is a queue, not a messaging service — do not price it like one. **CA$24.99/year standalone (7-day free trial), and the real money road: VoicePerfect Family bundle CA$59.99/year** (Text to Talk $39.99 + Driving + Write Out Loud as it lands; HBS ministry pricing stays its own call). Rationale: $39.99 anchors the flagship; Driving at $24.99 feels honest for Road 1 and makes the $59.99 bundle the obvious yes (second app for $20). If Road 2/3 ever makes the whole screen truly send, Driving re-prices to $39.99/yr+ with message costs inside. Free tier: none beyond trial — a driving app with ads is a safety and review problem. Command card free forever.

## Translation (#7)
Prototype module built, app not promised: `~/workspace/voiceperfect-translation/` (gate doc + `CaptionTranslatePrototype.swift`). Apple TranslationSession iOS 18+, on-device, no signup/spend, ~20 languages (ES/FR/UK/AR yes; Cantonese/Cree/Tagalog no — say it plain), simulator cannot run it so quality is untested and unclaimed. Next step: hidden test screen in the HBS interpretation spike, Carson's iPhone, fluent speakers read 8 ministry phrases cold.
