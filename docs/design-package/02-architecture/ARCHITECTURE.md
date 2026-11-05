# Focus Budget for macOS — Architecture

Version 0.5 · 5 Nov 2026 · Companion to `01-spec/focus-budget-macos-spec.md` (section numbers below refer to it).
Everything marked **verify** must be confirmed in the week-0 spike (spec M0) before it is relied on.

---

## 1. Constraints that shape the design

| Constraint | Consequence |
|---|---|
| All data stays on the Mac, no account, no analytics | No backend. One process, one local database. The app makes no network calls of its own |
| First release is on the Mac App Store (spec 10.1) | App Sandbox is on. No Accessibility API, so no window-title rules in this build. Browser host reading depends on Automation entitlements (verify) |
| A direct build may follow | Platform-specific code sits behind small protocols so the same core runs in both builds |
| Trial and Pro purchase (spec 10.2) | One `Entitlements` interface decides what is unlocked. StoreKit in the store build, licence key in the direct build |
| Menu-bar app that runs all day | Under 1% CPU, under 80 MB, no timer faster than 2 s while idle, crash loses under 30 s of data |
| Solo developer | Few modules, pure and testable logic, no framework beyond Apple's and GRDB |

## 2. System context

```
                        ┌───────────────────────── macOS ─────────────────────────┐
                        │  NSWorkspace (frontmost app, sleep/wake, screen lock)    │
                        │  Idle timer (seconds since last input)                   │
                        │  Browsers via Automation (host only)          [verify]   │
                        │  EventKit (Calendar, Reminders)               optional   │
                        │  StoreKit (purchase, trial offer)             store build│
                        │  UserNotifications, SMAppService, App Intents            │
                        └───────────────┬─────────────────────────────────────────┘
                                        │ events in, notifications and UI out
                              ┌─────────▼──────────┐
                              │  Focus Budget app   │  one process, menu bar + dashboard window
                              │  (SwiftUI/AppKit)   │
                              └─────────┬──────────┘
                                        │
                         ┌──────────────▼──────────────┐
                         │ SQLite file (GRDB)           │  app container, FileVault expected,
                         │ key in Keychain               │  extra encryption with a Keychain key
                         └──────────────────────────────┘
```

Nothing leaves this box. The only outbound traffic is Apple's own (App Store updates and purchases), handled by the system, not by app code.

## 3. Runtime targets

| Target | Purpose | Phase |
|---|---|---|
| `FocusBudget` (app) | Menu bar item, popover, dashboard window, onboarding, Settings, nudge panels | MVP |
| Login item (`SMAppService.mainApp`) | Start at login, no helper bundle needed | MVP |
| App Intents (in the app) | Start/End block, Toggle Productive Mode, Get budget remaining, Focus Filter | P2 |
| Widget extension | Today score and budget remaining, reads aggregates through an App Group | P2 |
| Direct build variant | Same sources, different entitlements, licence-key `Entitlements` implementation, Accessibility rules (T5) | Later |

One process owns tracking. Widgets and intents only read aggregates and never write raw activity.

## 4. Module architecture

```
┌────────────────────────── Menu bar app (single process) ──────────────────────────┐
│                                                                                    │
│  EventSources ──► Tracker ──► Classifier ──► Accountant ──► Store (GRDB)           │
│   (OS signals)    (activities)  (category)    (slices)          │                  │
│                                                  │              ├──► Aggregator ──►│
│  PlanEngine (EventKit) ─► window/meeting/block   │              │    (summaries)   │
│        rules ───────────────► Accountant ◄───────┘              │                  │
│                                                  ▼              ▼                  │
│                                            BudgetEngine ──► Coach ──► Nudge UI     │
│                                                  │                                 │
│  Entitlements (trial/StoreKit) ──► gates Pro features at the edges                 │
│  RewardsEngine (reads summaries only) ──► ledger ──► Journey UI                    │
└────────────────────────────────────────────────────────────────────────────────────┘
```

| Module | Responsibility | Depends on | Pure (no OS calls)? |
|---|---|---|---|
| EventSources | Turn OS signals into one ordered stream of `SystemEvent` values | AppKit, IOKit, Automation | No (protocol-hidden) |
| Tracker | Build `Activity` spans from the stream, merge blips under 2 s, flush every 30 s | EventSources, Clock | Yes |
| Classifier | `(bundleID, host)` to category: user rules, then bundled defaults, then Neutral | Rules, defaults file | Yes |
| Accountant | Apply idle, pauses, exclusions, blocks, meetings, day boundary; emit classified time slices | Tracker, Classifier, PlanEngine | Yes |
| Store | Persist activities, buckets, summaries, rules, settings, ledger. Single writer | GRDB | No |
| Aggregator | Incrementally maintain `HourBucket` and `DailySummary`, focus score, streaks of focus | Store | Yes |
| BudgetEngine | Budget used and remaining, threshold events (50/80/100%), extensions | Aggregator, Settings | Yes |
| Coach | Decide whether and how to nudge: grace delay, cooldowns, suppression, escalation level, heads-up | BudgetEngine, PlanEngine, Entitlements | Yes |
| PlanEngine | EventKit read, focus windows (Appendix E), Meeting and keyword rules, focus list, current task | EventKit | Window maths is pure, store access is not |
| RewardsEngine | Append-only coin ledger from `DailySummary` and `HourBucket` only | Store | Yes |
| Entitlements | `isProUnlocked`, trial days left, restore. Sources in order: verified StoreKit transaction, active trial, free | StoreKit, Keychain | Logic yes, sources no |
| UI | SwiftUI views and AppKit panels. No business logic | all read-only view models | n/a |

**Rule:** the pure modules take a `Clock` and plain values in, and return plain values out. All OS access is behind a protocol (`SystemEventSource`, `IdleProvider`, `BrowserHostProvider`, `CalendarProvider`, `PurchaseProvider`) so tests can script a whole day.

## 5. Data flow, one event end to end

1. `NSWorkspace` reports that Xcode became frontmost. `EventSources` emits `appActivated(bundleID, t)`.
2. `Tracker` closes the previous `Activity` and opens a new one. Spans under 2 s are merged into the previous one.
3. `Classifier` assigns a category from user rules, then defaults.
4. `Accountant` splits the span into slices and applies, in this order: pause, exclusion, sleep or lock, idle, active block, Meeting, day boundary. A slice that falls in a block or a Meeting is flagged "Mac used".
5. `Store` writes the slice in a short transaction. Open activity is flushed at least every 30 s.
6. `Aggregator` adds the slice to the hour bucket and the daily summary.
7. `BudgetEngine` recomputes budget remaining and emits a threshold event if one was crossed.
8. `Coach` decides: show a banner, a notification, the reminder card, or nothing (Do Not Disturb, block, presenting app).
9. Dashboard and popover observe the summaries and redraw. The menu-bar capsule updates in place.

## 6. Concurrency model (Swift 6)

| Actor / queue | Owns | Notes |
|---|---|---|
| `@MainActor` UI | Views, panels, menu-bar item | Reads immutable snapshots, sends intents |
| `TrackingActor` | EventSources subscription, Tracker, Accountant state | The only place activities are built. Injected `Clock` |
| `StoreActor` | The GRDB `DatabaseQueue` writer | Single writer. Readers use `DatabasePool` snapshots for charts |
| `CoachActor` | Cooldowns, snooze, escalation state | Receives budget and plan events, emits `NudgeCommand` |
| `PlanActor` | EventKit store, in-memory event and reminder titles | Titles never cross into `StoreActor` |

Communication uses `AsyncStream` of value types. No shared mutable state. Timers: one 1 s tick while the screen is on and the user is active, none while idle or asleep. Browser host polling runs every 2 s only while a supported browser is frontmost.

## 7. Persistence

SQLite through GRDB, WAL mode, migrations by `DatabaseMigrator`. The file lives in the app container. The database key is generated once, kept in the Keychain, and used for file encryption. This blocks casual copying only, not malware running as the same user, and the docs say so (spec 9.2).

```sql
CREATE TABLE activity (
  id INTEGER PRIMARY KEY, start_utc INTEGER NOT NULL, end_utc INTEGER NOT NULL,
  bundle_id TEXT NOT NULL, host TEXT, category TEXT NOT NULL,
  idle_excluded INTEGER NOT NULL DEFAULT 0, block_id INTEGER, flagged_mac_used INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX activity_start ON activity(start_utc);

CREATE TABLE hour_bucket (
  day_key TEXT NOT NULL, hour INTEGER NOT NULL,
  productive_sec INTEGER NOT NULL, distracting_sec INTEGER NOT NULL,
  neutral_sec INTEGER NOT NULL, offline_sec INTEGER NOT NULL,
  PRIMARY KEY (day_key, hour)
);

CREATE TABLE daily_summary (
  day_key TEXT PRIMARY KEY, productive_sec INTEGER, distracting_sec INTEGER,
  neutral_sec INTEGER, offline_sec INTEGER, budget_min INTEGER,
  distracting_in_scope_sec INTEGER, focus_score INTEGER, longest_focus_sec INTEGER,
  context_switches INTEGER, top_items_json TEXT
);

CREATE TABLE rule (id INTEGER PRIMARY KEY, kind TEXT NOT NULL, pattern TEXT NOT NULL,
  category TEXT NOT NULL, applies_to TEXT);
CREATE TABLE block_template (id INTEGER PRIMARY KEY, name TEXT, icon TEXT, color TEXT,
  default_min INTEGER, category_map TEXT);
CREATE TABLE block_instance (id INTEGER PRIMARY KEY, template_id INTEGER, name TEXT,
  start_utc INTEGER, end_utc INTEGER, planned_min INTEGER);
CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT);

-- playful layer
CREATE TABLE ledger_entry (
  id INTEGER PRIMARY KEY, created_utc INTEGER, day_key TEXT NOT NULL, kind TEXT NOT NULL,
  ref_id TEXT NOT NULL, coins INTEGER NOT NULL, UNIQUE (day_key, kind, ref_id)
);
CREATE TABLE quest (id INTEGER PRIMARY KEY, period_key TEXT, template_id TEXT, target INTEGER,
  progress INTEGER, reward_coins INTEGER, status TEXT);
CREATE TABLE streak_state (id INTEGER PRIMARY KEY CHECK (id = 1), current INTEGER, best INTEGER,
  rest_tokens INTEGER, last_qualified_day_key TEXT);
CREATE TABLE journey_state (id INTEGER PRIMARY KEY CHECK (id = 1), region_id TEXT,
  distance_hours REAL, next_chest_at_hours REAL);
CREATE TABLE inventory (item_id TEXT PRIMARY KEY, acquired_utc INTEGER, equipped_slot TEXT);
CREATE TABLE badge (id TEXT PRIMARY KEY, unlocked_utc INTEGER);

-- today plan: identifiers and seconds only, never titles
CREATE TABLE calendar_rule (id INTEGER PRIMARY KEY, keyword TEXT NOT NULL, block_template_id INTEGER);
CREATE TABLE focus_window (day_key TEXT, start_utc INTEGER, end_utc INTEGER,
  state TEXT NOT NULL, productive_sec_inside INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (day_key, start_utc));
CREATE TABLE plan_item (day_key TEXT, reminder_id TEXT, position INTEGER, focus_sec INTEGER DEFAULT 0,
  state TEXT NOT NULL, PRIMARY KEY (day_key, reminder_id));
```

Retention (spec D3): a nightly job deletes `activity` older than the chosen period. Summaries and buckets stay. Deleting data (D4) removes activities, then recomputes buckets and summaries from what remains. Coins, items and badges are not touched by deleting activity history.

## 8. Key algorithms

**Accounting order.** Slices are cut at every boundary event and classified once: `paused → excluded → asleep/locked → idle → block → meeting → category`. Idle threshold default 3 min, with a per-app "count while idle" override.

**Day boundary.** Timestamps are UTC. The day key is computed in the user's current time zone with a configurable start (default 04:00). A span that crosses the boundary is split. A time-zone change recomputes summaries for the affected days.

**Focus score.** `round(100 × P / (P + D))`, shown as "Not enough data" when `P + D < 10 min`.

**Budget.** `remaining = max(0, budget − distractingInScope)`. Scope is work hours or all day. Extensions are counted per day and still count as distracting time.

**Nudge state machine (Coach).**

```
idle ──distracting app frontmost──► watching ──grace delay (15 s)──► banner shown
banner ──dismiss / back to work / this is work / snooze──► cooldown (5 min per app)
any ──budget crosses 50/80/100%──► notification (100% also shows the reminder card)
Gentle: stop. Firm: card returns every 2 min while on a distracting app.
Strict: hide the app on activation, 3 min cooldown after "Back to work".
Suppressed while: Do Not Disturb (if respected), presenting app frontmost, active block, Meeting.
```

**Focus windows (PlanEngine, Appendix E).** Work hours minus merged busy stretches, 5 min buffer each side, keep gaps of 45 min or more, split above 3 h, show at most 3, longest first. Pure function of (events, work hours, settings), tested against recorded calendars.

**Protected focus time.** Productive seconds inside accepted windows divided by elapsed seconds of those windows.

**Entitlement resolution.**

```
isProUnlocked = verifiedStoreKitTransaction != nil
             || (trialStart != nil && now < trialStart + 14 days && !clockRolledBack)
```
The trial start is stored in the Keychain the first time a Pro feature is turned on. A clock that moves backwards freezes the trial instead of extending it. Locked features degrade, they never delete data (spec P5).

**Rewards.** Each ledger entry is unique on `(day, kind, reference)`, so recalculation never pays twice and a clock change cannot create a second payout. Caps: 8 productive hours of focus coins and 100 coins a day.

## 9. OS integration and permissions

| Capability | API | Permission or entitlement | Store build | Direct build |
|---|---|---|---|---|
| Frontmost app | `NSWorkspace` activation notifications | None | Yes | Yes |
| Idle | Seconds since last input event | None | Yes | Yes |
| Sleep, lock, screensaver | Workspace and distributed notifications | None | Yes | Yes |
| Browser host | Automation to Safari and Chromium browsers | Apple Events entitlement and a per-browser prompt | Limited, verify | Yes |
| Window-title rules (T5) | Accessibility API | Accessibility prompt | **No** (sandbox) | Yes |
| Calendar and Reminders | EventKit full access | Calendars entitlement and usage strings, separate prompts | Yes, verify | Yes |
| Notifications | `UserNotifications` | Standard prompt | Yes | Yes |
| Start at login | `SMAppService` | None | Yes | Yes |
| Shortcuts, Focus Filter | App Intents | None | Yes | Yes |
| Purchase and trial | StoreKit 2 | In-app purchase capability | Yes | Not used (licence key) |

Verify in the spike: that the store build needs no network entitlement for StoreKit, that Automation prompts and review notes pass App Review, and that EventKit works with iCloud, Google and Exchange accounts and after access is revoked.

## 10. Build variants

| Concern | Store build | Direct build |
|---|---|---|
| Sandbox | On | Hardened runtime, notarized |
| Entitlements implementation | StoreKit 2 | Offline-verified signed licence key |
| Updates | App Store | Update check is the only network call, one toggle to turn off |
| Window-title rules | Absent | Present |
| Compile switch | `STORE` | `DIRECT` |

All shared code compiles in both. Only `PurchaseProvider`, `AccessibilityRules` and `Updater` differ.

## 11. Reliability and failure handling

| Failure | Behaviour |
|---|---|
| Crash or force quit | At most 30 s lost. On next launch show "Tracking was off from 14:02 to 14:40" |
| Database write fails | Keep slices in a bounded in-memory queue, retry with back-off, show a quiet error in the popover after 3 failures |
| Database corrupt | Move the file aside, restore from the last encrypted backup if present, otherwise start fresh and say so |
| Permission revoked | Feature turns off, rest of the app unchanged, Settings shows the state with a button to open System Settings |
| Browser host unreadable (private window, denied) | Fall back to the browser's app-level category, mark "limited data" for that period |
| Clock change or DST | UTC storage, day key recomputed, trial and ledger protected against rollback |
| Calendar or list deleted | Dropped from the user's choice, shown as "Not found" |

## 12. Testing strategy

| Layer | Approach |
|---|---|
| Accountant, BudgetEngine, Aggregator, Coach, window maths, Rewards, Entitlements | Pure unit tests with a fake clock and scripted event streams (sleep mid-activity, DST, midnight split, idle overrides, overlapping blocks and meetings). Over 90% coverage on Accountant and BudgetEngine |
| Golden days | Recorded synthetic days with expected daily totals |
| Store | In-memory GRDB, migration tests from every released schema |
| UI | Snapshot tests for the popover, cards and dashboard in light, dark, Increase Contrast; UI tests for onboarding, budget setup, block start and stop, locked-feature flow |
| Privacy | Run under a network monitor for 7 days and confirm no data connections. Export the database and grep it for event and reminder titles (must find none) |
| Soak | 7 days continuous, check CPU, memory and database growth against spec 8.5 |
| Matrix | macOS 14, 15, 26, Apple Silicon and Intel, multi-display, full-screen apps, Safari, Chrome, Arc, Firefox, Fast User Switching |

## 13. Repository layout

```
FocusBudget/
  App/                    SwiftUI app, scenes, menu bar, Settings, onboarding
  Packages/
    FBCore/               Models, Clock, SystemEvent, pure engines
      Tracker/ Accountant/ Classifier/ BudgetEngine/ Coach/ Aggregator/
      PlanLogic/ Rewards/ EntitlementLogic/
    FBPlatform/           OS adapters behind protocols
      SystemEvents/ BrowserHost/ EventKitProvider/ StoreKitProvider/ Notifications/
    FBStore/              GRDB schema, migrations, queries
    FBUI/                 Reusable views: BudgetCapsule, DayRibbon, ThreeLaneTimeline, charts
    FBDesignTokens/       Colours, spacing, type from 03-ui/design-tokens
  Resources/              Default classification lists, String Catalog, privacy manifest
  Tests/                  One test target per package, plus GoldenDays
```

## 14. Week-0 spike checklist

1. Frontmost app, idle, sleep and lock events running for a day, CPU and memory measured.
2. Browser host in Safari and Chrome from a sandboxed build. Record exactly what App Review would see.
3. EventKit read with iCloud, Google and Exchange calendars. Revoke access mid-run.
4. StoreKit 2 purchase and a trial flow in the sandbox environment, offline entitlement check, no network entitlement.
5. Keychain-stored trial date and clock-rollback detection.
6. Write 1,000 slices per hour into GRDB and check flush cost and database growth.
7. Decide, from items 2 and 3, whether website tracking can be a Pro feature in the store build.
