# Focus Budget for macOS

A menu-bar app that measures where your Mac time goes, gives you a daily budget for distracting time, nudges you when you drift, and keeps everything on your Mac. Built to design package 0.11. The older package 0.5 is in [`docs/design-package`](docs/design-package).

- Swift 6.4 toolchain, SwiftUI + AppKit, **macOS 26 and later** (the UI guideline's recommended minimum, so Liquid Glass needs no fallback)
- No third-party code. SQLite is the system library, charts are drawn with SwiftUI Canvas
- The app makes no network calls of its own

## Build and run

```bash
scripts/build-app.sh            # release build -> build/Focus Budget.app (ad-hoc signed, hardened runtime)
open "build/Focus Budget.app"
```

| Command | What it does |
|---|---|
| `CONFIG=debug scripts/build-app.sh` | Debug build |
| `scripts/build-app.sh store` | Mac App Store flavour: sandbox entitlements, `-DSTORE` |
| `SIGN_ID="Developer ID Application: …" scripts/build-app.sh` | Real signing (default is ad-hoc) |
| `swift test` | 53 unit tests for the engines and the store |
| `.build/debug/FocusBudget --selftest` | 15 model-level checks with a fake clock (spans, blocks, away labels, rewards, trial) |
| `open -n "build/Focus Budget.app" --args --demo --open` | Demo mode: the recorded day from the design canvas (separate database, clock fixed at 15:42) |
| `… --args --demo --snapshot=/tmp/shots` | Renders every screen to PNG and quits |
| `… --args --scene-frames=/tmp/frames` | Draws the living scene in each light, prints its drawing cost and quits |

You can also open `Package.swift` in Xcode. A bundle with an `Info.plist`, icon and entitlements comes from `scripts/build-app.sh`.

The first run has nine pages. The app lives in the menu bar (capsule icon); the popover opens the dashboard.

## Layout

```
Sources/FBCore       pure engines: Classifier, Accountant, Aggregator, BudgetEngine, Coach, PlanLogic, Rewards, Entitlements
Sources/FBStore      SQLite (system sqlite3): activities, summaries, rules, blocks, ledger, plan identifiers
Sources/FocusBudget  app: tracking + EventKit + StoreKit adapters, AppModel, SwiftUI views, the character on the desktop
Tests/FBCoreTests    spec acceptance criteria as tests
Resources            Info.plist, entitlements (direct and store), privacy manifest
scripts              build-app.sh
docs/design-package  the spec, architecture, UI guidelines, tokens and canvas this was built from
```

## What is built

Everything below follows the spec section noted.

| Area | State |
|---|---|
| Tracking T1 to T3, T6 to T10 | Frontmost app, idle (span ends at last input), sleep, lock, screensaver, fast user switching, pause, schedule, exclusions, 30 s flush, blip merge, day boundary split |
| Website tracking T4 | Host only, by Automation (Safari, Chrome, Brave, Edge, Arc, Vivaldi). Pro |
| Classification C1 to C5 | About 150 bundled apps and 180 domains, five role templates, re-classify with "apply to past data?", "This is work" overrides, new-app badge |
| Productive Mode and nudges N1 to N7, N10 | The character or a plain card after a grace delay, 50/80/100% reminders with extensions, Gentle/Firm/Strict, DND and presenting-app suppression, ⌃⌥F hotkey, tone, menu-bar glyph told by shape |
| Budget B1, B2, B4, B5, B7 | Weekday and weekend budgets, scope, reset, per-app caps (Pro), history |
| Blocks K1 to K6 | Presets and custom blocks, idle time inside a block is logged as offline, end-of-block notification with Extend, scheduled blocks (Pro), away labelling |
| Stats S1 to S6, S10, S11 | Today, Week, Month (Pro), day detail, top apps, insights, focus quality, block stats, CSV and JSON export |
| Settings and data D1 to D4, D6, D7, D9, D10 | Launch at login, never-store switches, retention, delete all/range/app, permission page, display mode |
| The Crew 5.10, 5.12 | Four characters or your own, 12 gestures, 13 feelings, errands on the desktop, staying on screen and moving around by itself, activity corner, guided break |
| Coins and Journey 5.8 | Coins ledger with caps, journey, chests with odds, quests, streak with rest tokens, badges, wardrobe, "Why did I get these coins?" |
| Today plan 5.9 | Calendar and Reminders via EventKit, focus windows (Appendix E), meeting awareness, event-to-block rules, meeting heads-up, focus list, current task, time per task, mark-done, meeting-aware budget |
| Business model 10.2 | 14-day trial in the Keychain with rollback freeze, StoreKit 2 purchase and restore, locked-feature states, sidebar footer, Licence tab |
| UI | Menu-bar popover, Today, Week, Month, Plan, Apps & Sites, Blocks, Journey, Settings, first run, reminder panels; light and dark; one live colour, categories by pattern |

## Verification

- `swift test`: 53 tests, including the spec's acceptance examples (focus windows 10:05 to 10:55, 48-coin cap, rest tokens, trial clock rollback, no titles in the database).
- `--selftest`: 15 checks on the model glue.
- Every screen was rendered with `--snapshot` and compared with the design canvas. The demo day reproduces the canvas numbers (86, 4h 57m, 49m, 1h 05m, 2h 29m of 3h 03m protected).

## Not verified here, and why

- **Live tracking, idle, browser host, EventKit, StoreKit and notifications.** They were built but not exercised: the Mac used for the build was locked and idle, calendar and reminder access were not granted, and an ad-hoc signed app has no App Store products. Test each one on an unlocked Mac before relying on it. The spec's week-0 spike checklist still applies.
- **Glass.** Snapshots do not capture Liquid Glass, so button and card glass was not seen in a rendered image.
- **VoiceOver, Reduce Motion, Increase Contrast and RTL** are handled in code (labels, patterns, reduced animations) but not audited.

## Where it differs from the spec

| Spec | This build |
|---|---|
| GRDB, database encrypted with a Keychain key (9.2) | System SQLite, no encryption. Relies on FileVault and, in the store build, the sandbox container |
| Swift 6 strict concurrency, `TrackingActor`, `StoreActor` (architecture 6) | Swift 5 language mode; tracking runs on the main actor; the store serialises with a lock |
| Package layout with five packages (architecture 13) | Three targets |
| String Catalog (UI guideline 12) | English strings inline, not yet extracted |
| Hand-drawn art (R9) | The companion and items are simple vector placeholders drawn in code, original to this project |
| Xcode project | Swift package plus a bundle script |

## Specified but not built

Window-title rules T5 (not allowed in the sandbox anyway), sub-budgets B3, carry-over B6, break reminders N9, Focus Filter N8, Shortcuts K8, widgets S12, best-hours heatmap S7, custom ranges S8, Monday weekly review notification S9, encrypted backup D5, weekly quests G7, weekly recap card G10, seasonal items G11, challenge a friend G12, reward sounds G14, end-of-day summary W12. Pro lists in the app leave out the unbuilt ones.
