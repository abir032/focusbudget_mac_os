# Focus Budget — Feasibility Study & Product Spec (macOS + iOS)

Working name: **Focus Budget** · Date: 28 Oct 2026 · Status: draft v0.1

---

## 1. Verdict

**Feasible, but the two platforms are very different.** Mac is easy. iPhone is possible but heavily restricted by Apple, by design.

| Requirement | macOS | iOS |
|---|---|---|
| Track app usage | Yes, easy | Partly. Apple counts time only for apps the user picks, and never tells your app their names |
| Live "you're getting distracted" nudge | Yes (frontmost app) | No. There is no real-time foreground-app API. You can only react when a usage threshold is crossed |
| Distraction time budget + "get back to work" reminder | Yes | Yes (threshold events + shield screen + notification) |
| Day / week / month stats | Yes, stored locally | Shown only inside a sandboxed Apple view. Your app cannot read, store or merge the numbers |
| Zero data collected | Yes | Yes, and Apple's design enforces it |
| Custom blocks ("2h gym") | Yes | Yes |
| Distribution | Direct download (notarized). Mac App Store is unlikely if you want window titles | App Store, but only after Apple approves a special entitlement |

**Biggest consequence:** one unified Mac + iPhone dashboard is not realistic. Plan for two native dashboards that share *settings, goals and custom blocks*, not raw usage data.

---

## 2. Technical findings

### 2.1 iOS (Screen Time API: FamilyControls, DeviceActivity, ManagedSettings)

- **Opaque tokens.** The app picker returns tokens, not app names or bundle IDs. Your app can pass them to the system for shielding and monitoring, but never learns which apps the user chose. The system draws the app name/icon for you.
- **Usage data is trapped.** The report extension that draws charts runs in a sandbox with no network access and no way to write data out. Developers confirm that App Groups, shared files and UserDefaults all fail to carry usage totals to the main app. Apple Security reportedly called one workaround "expected behavior", so do not build on it.
- **No live foreground detection.** Apple Developer Technical Support answered "No" to whether any API reveals the current foreground app on iOS.
- **What you CAN do:** schedule time windows, fire an event when the user passes N minutes on a chosen set of apps/categories, and shield (block) those apps with your own branded screen. The monitor extension can trigger a notification at that moment. This covers "distraction budget used up, get back to work".
- **Entitlement gate.** The Family Controls entitlement works in development, but for the App Store you must request distribution approval from Apple, and you need an app record first (you cannot pre-approve from a mockup). Developers report waits of weeks, and extension targets needing separate approval. Plan for this as schedule risk.
- **Reliability.** The APIs have a history of bugs. Reports include threshold events firing immediately after the iOS 26.2 RC, and the report extension crashing.
- **Region note (unverified).** A forum answer says the "usage data access" authorization status only applies in the EU on the store. Treat as unconfirmed until tested.
- **Not on Mac.** Apple engineers confirmed these three frameworks work only on iOS and iPadOS.

### 2.2 macOS

- **Frontmost app** is available with no special permission through `NSWorkspace` (observe app activation). Idle time can come from the system's last-input timer.
- **Window titles / browser URLs** need the Accessibility permission. Apple engineers say Accessibility cannot be used from a sandboxed app, so an app that needs it can't be sandboxed and therefore can't ship on the Mac App Store. Timing, the leading Mac tracker, distributes outside the Mac App Store for this kind of reason.
- **Alternative for websites:** a browser extension that reports only the domain to the local app (no Accessibility needed).
- **Screen Recording permission** also exposes window titles but is far too invasive for a privacy-first app. Avoid.

### 2.3 Privacy goals vs. reality

| Goal | How it is met |
|---|---|
| No data collected | No accounts, no analytics SDKs, no crash-reporting SDK, no network entitlement on the Mac app or iOS extensions. Everything stays on device |
| Fully secure | Hardened runtime, notarization, encrypted local store, privacy manifest, no third-party SDKs. Offer to open-source the tracking engine so the claim can be audited |
| Sync between devices | Settings, goals and custom blocks only, via the user's own private iCloud (the developer cannot see it). No usage data syncs |

Avoid saying "100% secure" in marketing. Say "never leaves your device" instead, which is true and checkable.

---

## 3. Competitive landscape

| Product | Platforms | Strengths | Gap vs. this idea |
|---|---|---|---|
| Apple Screen Time | iPhone, iPad, Mac | Free, built in, cross-device reports | Limits are easy to ignore; no productive/unproductive judgement; no coaching |
| RescueTime | Mac, Windows, Android, iOS | Automatic tracking of apps and websites across platforms | Cloud and account based, weak fit with a no-collection promise |
| Timing | Mac | Automatic tracking, local-only, productivity score, rules, imports iPhone Screen Time | Mac only; no distraction budget or live nudges; direct sale |
| ActivityWatch | Mac, Windows, Linux, Android | Free, open source, local | Developer-oriented UX; no iOS; no coaching |
| TimeScribe | Desktop | Local storage, productivity scoring, goals | Desktop only |
| Opal | iOS, Mac | Focus sessions, Focus Score, strong iOS blocking | Account-based; Mac app does not yet offer Focus Score editing; blocker-first, not a budget model |
| Freedom | Mac, Windows, iOS, more | Cross-device scheduled blocking | Blocker, not a tracker or coach |
| Forest | Mobile | Gamified focus | Not a usage tracker |

**Honest read:** the space is crowded. Closest combination is Timing (Mac) plus Opal (iPhone). Your differentiation would be:

1. **Distraction budget model:** "I allow myself 45 min of non-work today" instead of all-or-nothing blocking.
2. **Zero-collection by design**, no account at all.
3. **Gentle coaching** (nudge, then reminder) instead of hard locks.
4. **Custom life blocks** ("gym 2h") that count as neither work nor waste.
5. One simple app across Mac and iPhone sharing the same goals.

---

## 4. Product spec

### 4.1 Principles

1. Local-first. No servers owned by us.
2. Nudge, don't nag. User can always override.
3. Honest numbers. If a platform can't measure something, say so.
4. Simple defaults. Useful after 2 minutes of setup.

### 4.2 Core concepts

- **Productive set / Distracting set:** apps (and on Mac, websites) the user labels. Everything else is *Neutral*.
- **Mode:** *Productive Mode* (focus on, nudges active) or *Free* (tracking only).
- **Distraction budget:** minutes of distracting time allowed per day (default 60). Optional per-mode budgets.
- **Custom block:** user-named activity with a duration, e.g. "Gym, 2h". Tracking pauses and the block is logged as *Offline activity*.
- **Productivity score:** `productive time ÷ (productive + distracting time)` for the period. Neutral and offline time are excluded.

### 4.3 Features

| # | Feature | macOS | iOS | Priority |
|---|---|---|---|---|
| F1 | Onboarding: pick productive/distracting apps, set daily budget | App list from installed apps | System app picker (user picks the **distracting** set) | P0 |
| F2 | Productive Mode toggle (menu bar / widget / Control Center) | Yes | Yes | P0 |
| F3 | Live distraction nudge | Gentle banner when a distracting app comes to front during Productive Mode | Not possible. Replaced by F4 | P0 (Mac) |
| F4 | Budget tracking and warning at 80% | Yes, exact | Threshold events at 50/80/100% | P0 |
| F5 | End-of-budget reminder: "Time's up, back to work" | Notification + optional overlay | Notification + branded shield screen on the distracting set | P0 |
| F6 | Stats: day / week / month, time per app, score, trend | Own charts from local store | Apple-hosted report view (read-only, look and feel limited) | P0 |
| F7 | Custom blocks ("Gym 2h") | Timer in menu bar | Timer + Live Activity | P1 |
| F8 | Idle detection (don't count away-from-keyboard) | Yes | n/a | P1 |
| F9 | Website tracking | Optional browser extension (domain only) | Domain tokens via picker (blocking only) | P2 |
| F10 | Weekly summary | Local notification | Local notification (qualitative, no numbers if unreadable) | P2 |
| F11 | Settings sync via private iCloud | Yes | Yes | P2 |
| F12 | Export own data (CSV) | Yes | Not possible | P2 |

### 4.4 Key flows

**Set a budget:** Settings → Distraction budget → choose minutes → choose apps → done.

**Productive Mode on Mac:** user toggles on → each app switch is classified → if Distracting: soft banner ("Focus Budget: 32 min left. Back to Xcode?") with *Snooze 5 min* / *Dismiss*. Time keeps counting against the budget.

**Budget used up on Mac:** notification + dimmed overlay with *Back to work* and *Take 5 more min* (limited extensions per day, user-configurable).

**Budget used up on iPhone:** threshold event fires in the monitor extension → distracting apps get shielded with a custom message and a *Back to work* button → notification. User can unlock via the shield's secondary action if "allow override" is on.

**Custom block:** tap "+ Block" → name, duration → tracking pauses, auto-ends, logs the block.

### 4.5 Screens

1. Today (score ring, budget bar, current mode, quick toggle)
2. Stats (Day / Week / Month segmented control, bar chart per app, trend line)
3. Apps (productive / distracting / neutral lists)
4. Blocks (templates + history)
5. Settings (budget, nudge style, override rules, permissions status, privacy statement)
6. Onboarding (permissions explained in plain language, one at a time)

### 4.6 Permissions UX

- **Mac:** none for core tracking. Ask for Accessibility only if the user enables window-title rules. Ask for Notifications.
- **iOS:** Screen Time authorization (Individual). Explain upfront that the app never sees which apps are chosen. Notifications.
- Show a "What this app can and cannot see" screen. It is also the best marketing page.

---

## 5. Architecture

**Mac app (Swift/SwiftUI, menu bar app + window)**
- Tracker: observes frontmost-app changes and idle state, writes sessions.
- Rules engine: classifies session as Productive / Distracting / Neutral.
- Coach: applies mode, budget, nudges.
- Store: local database encrypted at rest. Raw sessions kept N days (default 90), then rolled into daily summaries.
- No network entitlement.

**iOS app (SwiftUI) + extensions**
- Main app: settings, budget, onboarding, custom blocks.
- DeviceActivityMonitor extension: schedules and threshold events, applies shields, posts notifications.
- ShieldConfiguration / ShieldAction extensions: branded block screen and its buttons.
- DeviceActivityReport extension: renders all statistics (display only).
- App Group shared container for settings and tokens between app and extensions.
- No network entitlement.

**Shared**
- Settings model (budget, schedules, block templates) synced through the user's private iCloud container.

### Data model (Mac)

```
Session(id, appBundleID, startedAt, endedAt, category[productive|distracting|neutral|offline], mode)
DailySummary(date, productiveSec, distractingSec, neutralSec, offlineSec, topApps[])
Rule(id, matcher{bundleID|domain|titleContains}, category)
Budget(id, minutesPerDay, weekdays, overridesAllowed)
CustomBlock(id, name, durationSec, startedAt, endedAt)
```

---

## 6. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Apple denies or delays Family Controls distribution entitlement | Blocks iOS launch | Request early (create app record first), clear single-purpose self-control use case, ship Mac first |
| Screen Time API bugs and OS regressions | Wrong reminders | Test on every beta, show "approximate" labels, fallback notification |
| iOS stats unreadable, so no unified dashboard | Feature gap vs. competitors | Be upfront, use Apple's report view, emphasize privacy as the trade-off |
| Mac App Store can't be used with Accessibility | Distribution and trust | Notarized direct download, optional MAS-lite version with app-level tracking only |
| Crowded market | Adoption | Lead with the distraction budget plus zero-data promise |
| Users bypass limits | Low effectiveness | Accept by design (nudge model); optional stricter "Deep Focus" later |

---

## 7. Roadmap

1. **Week 0–1: validation.** Create iOS app record and submit the Family Controls distribution request. Spike the Mac tracker (frontmost app + idle) and an iOS threshold-event prototype on a real device.
2. **Phase 1 (Mac MVP, ~6–8 weeks):** F1, F2, F3, F4, F5, F6, F7 (menu bar), F8. Beta via direct download.
3. **Phase 2 (iOS MVP, ~6–8 weeks, depends on entitlement):** F1, F2, F4, F5, F6 via report extension, F7.
4. **Phase 3:** settings sync, website tracking, weekly summary, optional paid tier.

Estimates are rough and assume one developer.

## 8. Open questions

1. Pricing: one-time purchase, subscription, or free? No-data apps can't use account-based growth tricks, so price likely carries the business.
2. Should distraction time ever be allowed to be "earned back" by productive time?
3. Do you want a Mac-only first release to avoid the entitlement wait?
4. Is a hard-block "Deep Focus" mode in scope, or strictly gentle nudges?

---

## Sources

- [Apple: FamilyControls documentation](https://developer.apple.com/documentation/familycontrols.md)
- [Apple: DeviceActivityReport](https://developer.apple.com/documentation/deviceactivity/deviceactivityreport.md)
- [WWDC21: Meet the Screen Time API](https://wwdcnotes.com/documentation/wwdc21-10123-meet-the-screen-time-api/)
- [Apple forums: no API for foreground app on iOS](https://developer.apple.com/forums/thread/837850)
- [Apple forums: usage data cannot leave the report extension](https://developer.apple.com/forums/thread/818174)
- [Apple forums: send device activity data to external server](https://developer.apple.com/forums/thread/727958)
- [Apple forums: Screen Time API not on Mac](https://developer.apple.com/forums/thread/721295)
- [Apple forums: Accessibility API in sandboxed apps](https://developer.apple.com/forums/thread/749494)
- [Apple forums: distribution entitlement pre-approval](https://developer.apple.com/forums/thread/774620)
- [Apple forums: usage-data authorization status after App Store build](https://developer.apple.com/forums/thread/844541)
- [Why Family Controls entitlement requests stall (drobinin.com)](https://drobinin.com/consulting/screen-time-family-controls/building-with-screen-time-and-family-controls/)
- [Timing press kit](https://timingapp.com/presskit/)
- [MacSparky: Timing 2 leaves the Mac App Store](https://www.macsparky.com/blog/2017/5/timing-2-for-mac)
- [Opal vs RescueTime](https://www.opal.so/blog/opal-vs-rescuetime)
- [Opal Focus Score help](https://opalapp.com/help/what-is-focus-score)
- [AlternativeTo: ActivityWatch, TimeScribe, RescueTime alternatives](https://www.alternativeto.net/software/screen-time/)
