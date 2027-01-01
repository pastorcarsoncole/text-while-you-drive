# Text While You Drive Legally — Build Record, Dec 31, 2026

Carson's order (Dec 31, 2026): "let's get them done." This record covers the
unblock-and-build run for the iOS side. (The Android car-screen APK was
built Dec 29 and lives in `android/dist/` — untouched by this record.)

## Verified state (checked Dec 31, 2026, this run)

- Repo HEAD: **c52598d** ("Android car build (Road 1): same engine
  byte-identical, motion-lock, honest SmsManager send"), on top of f24cda0
  ("Text While You Drive Legally v1 (build 2): Carson's settled name, new
  bundle com.victoryontherock.textwhileyoudrive").
  `git ls-remote origin HEAD` = c52598d — fully pushed. (One untracked file,
  CAR-KIT-PACKAGE.md, is sales material, not app code.)
- Bundle ID: **com.victoryontherock.textwhileyoudrive** (codemagic.yaml and
  `ios/App/App.xcodeproj/project.pbxproj` agree).
- CURRENT_PROJECT_VERSION = **2** in both pbxproj configs — the first
  TestFlight build will be build 2; no prior ASC builds exist, so no bump
  is needed.
- codemagic.yaml workflow is complete: harness-driving.js gate →
  fetch-signing-files --create → build-ipa → submit_to_testflight via the
  "Codemagic" integration. NOTE: unlike Receipt Organizer, this yaml has NO
  APP_STORE_APPLE_ID field and needs none — the integration publishing step
  finds the app by bundle ID. The only gate is that the ASC app record
  exists.
- Design law intact: v1 is honest voice-writing — it NEVER claims a message
  was sent while the car is in motion. Do not change that behaviour.

## Remaining steps — ALL require the live browser (parent agent)

A subagent cannot drive the browser; these are queued for the parent
agent's browser task. Carson is present tonight: if Apple demands a fresh
verification code, ask ONCE and use it in the same session.

1. **Create the ASC app record** (appstoreconnect.apple.com, signed in as
   pastorcarsoncole@gmail.com, Team W97RZ5QBU7):
   - My Apps → + → New App. Platform: iOS. Name: **Text While You Drive
     Legally** (Carson's settled name; 29 characters, inside the 30-char
     App Store limit). Primary Language: English (U.S.).
   - Bundle ID: **com.victoryontherock.textwhileyoudrive**. If it is not in
     the dropdown, register it first under Certificates, Identifiers &
     Profiles → Identifiers → + (App ID, explicit, same bundle ID).
   - SKU: **text-while-you-drive-001**. User Access: Full Access.
   - No codemagic.yaml edit follows from this (see above) — record creation
     alone unblocks the build.
2. **Add the repo in Codemagic** (codemagic.io): pastorcarsoncole/
   text-while-you-drive, workflow from codemagic.yaml, integration
   "Codemagic" (ASC API Key ID 2FZYV4NTR6).
3. **Start the build**: Build branch = **main**. IMMEDIATELY verify the
   created build's reported commit = **c52598d**; cancel at once if stale.
4. **When the build reaches TestFlight**: assign it to the **First
   Testers** group (227e33f0-d489-4b88-9dab-22d9582cdeb9) in App Store
   Connect — every build is assigned, not just uploaded. If an
   export-compliance question appears, the app uses only standard/exempt
   encryption (HTTPS).

## Not claimed

No phone proof, and no on-device car-screen proof for the Android APK
either. Carson's phone walk is the proof and comes after TestFlight
assignment.

## Signing fix — Build 3 (Dec 31, 2026, after build index 1 failed)

**Failure:** Codemagic build index 1 (commit c52598d) failed at archive:
`"App" requires a provisioning profile... (in target 'App')` — the archive
ran with CODE_SIGN_STYLE=Manual and no provisioning profile wired into the
App target. The "Set up code signing" step completed; the profile simply
never existed to be wired in.

**Diagnosis (diffed against Receipt Organizer, whose iOS build succeeded
the same night, and Hearing by Sight / Watchman, same pattern):**
- The Xcode projects are signing-identical (CODE_SIGN_STYLE = Automatic,
  no DEVELOPMENT_TEAM, no profile specifier in either pbxproj). The gap was
  in the workflow, not the project.
- Every working app's "Set up code signing" step exports
  `CERTIFICATE_PRIVATE_KEY="$(cat signing/certificate_private_key.pem)"`
  BEFORE `app-store-connect fetch-signing-files $BUNDLE_ID --type
  IOS_APP_STORE --create` — the shared team certificate private key,
  committed in each repo (identical file in receipt-organizer,
  hearing-by-sight, watchman; md5 43a57ef4e4ad5298db2a2f8256654b6b).
- TWYD had NO signing/ folder and NO export line. Without the private key,
  fetch-signing-files --create could not produce the distribution
  certificate + App Store provisioning profile for
  com.victoryontherock.textwhileyoudrive, so `xcode-project use-profiles`
  had no profile to assign to the App target → the archive error.

**Fix (smallest, mirrors the working apps exactly):**
1. Added `signing/certificate_private_key.pem` — the same shared team key
   file the other apps carry (byte-identical, mode 600, git-tracked like
   theirs).
2. `codemagic.yaml`: added the one export line to the "Set up code
   signing" step, before fetch-signing-files.
3. CURRENT_PROJECT_VERSION bumped 2 → 3 in BOTH pbxproj configs.
No app code or behaviour changed; the honest-motion law is untouched.

**Next:** parent starts the Codemagic build in the browser (branch main,
verify the new commit, cancel if stale), then assigns the build to First
Testers in App Store Connect when it reaches TestFlight.
