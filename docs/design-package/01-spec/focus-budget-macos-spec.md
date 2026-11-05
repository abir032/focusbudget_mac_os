# Focus Budget for macOS — Product & Technical Spec

Version 0.5 · 4 Nov 2026 · Status: draft for review
Change in 0.5: adds the business model (free trial and one-time Pro purchase through in-app purchase), section 10.2. Distribution now starts with the Mac App Store.
Change in 0.4: adds the optional Today plan (Calendar and Reminders), section 5.9 and Appendix E.
Change in 0.3: adds the optional playful layer (companion, coins, journey, quests), section 5.8 and Appendix D.
Supersedes the macOS parts of `focus-budget-feasibility-and-spec.md` (that doc's iOS sections are out of scope now).

---

## 1. Summary

**Focus Budget** is a menu-bar app for macOS that measures where your computer time goes, lets you set a **daily budget for non-productive time**, nudges you when you drift, and reminds you to get back to work when the budget runs out. It keeps **all data on the Mac**: no account, no analytics, no servers.

**One-line pitch:** "Allow yourself 45 minutes of distraction a day. We'll keep count and tell you when it's up, and nothing ever leaves your Mac."

**Playful layer (optional):** a small companion walks a journey as you do real work. Focused time, staying under budget and finishing a "Gym 2h" block earn coins you spend on cosmetics. It is single-player, works offline and can be switched off entirely. See section 5.8.

**Today plan (optional):** the app reads your Calendar to find the free stretches between meetings and offers to protect them as focus windows, and reads your Reminders so you can pick the one to three tasks that matter today. Meetings never count against you, and when the budget runs out the reminder names the task to go back to. Read-only, off until you turn it on, and titles are never stored. See section 5.9.

**Business model:** free to download, with a full 14-day trial of Pro that starts the first time you use a Pro feature. After that the core stays free and Pro is a one-time in-app purchase. No account, and the app itself makes no network calls. See section 10.2.

### Why this can win (honest positioning)

| Competitor type | What they lack |
|---|---|
| Local trackers (Timing, ActivityWatch, TimeScribe, Chronoid) | No budget, no nudges, no coaching |
| Cloud trackers with alerts (RescueTime, Rize) | Account/cloud-oriented; budget is a side feature |
| Blockers (Freedom, Cold Turkey, Focus, one sec, Opal) | Block, don't measure; all-or-nothing |
| Apple Screen Time | Easy to ignore; no productive vs. distracting judgement; no coaching |

Our combination: **local-only + budget model + gentle escalation + custom life blocks ("Gym 2h") + useful stats**.

### Goals

1. Accurate automatic tracking of app (and website) usage with no manual timers.
2. A budget model that people actually stick to (nudge ladder, not hard lock).
3. Stats that answer: *How productive was I today / this week / this month, and where did the wasted time go?*
4. Verifiable privacy: works with zero network access.
5. Setup in under 3 minutes; useful on day one thanks to pre-classified defaults.
6. Make a good day feel good: an optional, calm reward layer that never costs focus time.
7. Know what the work is: use the calendar and reminders already on the Mac to protect focus time and name the task to return to, without storing anything about them.

### Non-goals (v1)

- iPhone/iPad, Windows, Linux, Android.
- Team or manager dashboards, employee monitoring of any kind.
- Cloud sync, accounts, social features, leaderboards.
- Real-money consumables, paid chests or boosters, online friends and races. The playful layer is single-player and offline.
- Hard system-level blocking (kernel/network extensions).
- Invoicing/billing time tracking (Timing, Timemator already do this).
- Writing to the user's calendar, creating or editing reminders (marking one done is the only optional write, W10), or acting as a task manager.

---

## 2. Users and jobs to be done

| Persona | Situation | Job |
|---|---|---|
| Knowledge worker / developer | Slack, YouTube and news pull them off task | "Stop me from losing 2 hours without noticing." |
| Student | Studies on a Mac, phone not in scope | "Let me watch some videos but not all evening." |
| Freelancer / maker | Mixed work and personal browsing | "Show me honestly how many real work hours I did." |
| Privacy-minded user | Distrusts cloud trackers | "Same insight, no data leaves my computer." |

---

## 3. Product principles

1. **Local-first.** The app functions fully offline. There is no backend to run.
2. **Nudge, don't nag.** Interrupt less than a competitor would; every nudge is dismissable and tunable.
3. **Honest numbers.** Show data-quality notes (e.g., "idle time excluded") rather than fake precision.
4. **Minimum data.** Store the least needed: app ID and website host. Never store window titles, page content, keystrokes or screenshots.
5. **User owns the rules.** Every classification is editable, and every automation has an off switch.
6. **Fun never costs focus.** Rewards come only from real work and healthy habits, never from opening the app. Nothing in the playful layer creates a reason to come back more often.
7. **Plan from what's already there.** The calendar and reminders belong to the user and to macOS. We read them live, never copy their titles into our database, and never ask the user to re-enter a plan.

---

## 4. Core concepts and exact definitions

| Term | Definition |
|---|---|
| **Activity** | A continuous span where one app (or one website host inside a browser) is frontmost and the user is not idle. |
| **Category** | Each Activity is **Productive**, **Distracting**, **Neutral**, or **Offline** (from custom blocks / away time). |
| **Productive Mode** | A toggle. When ON, nudges and budget enforcement are active. When OFF, the app only tracks. Can be scheduled. |
| **Distraction budget** | Max Distracting minutes per day (default 60). Counts only Distracting time that occurs inside the **budget scope** (see 5.4). |
| **Budget remaining** | `budget − distractingTimeInScope(today)`, floored at 0. |
| **Focus Score (0–100)** | `round(100 × P / (P + D))` where P = productive seconds, D = distracting seconds for the period. Neutral and Offline are excluded. If `P + D < 10 min`, show "Not enough data". |
| **Focus Time** | Longest uninterrupted productive stretch; gaps of ≤ 60 s on non-productive apps do not break it. |
| **Context switches** | Number of changes between different apps per active hour. |
| **Custom block** | A user-named timed activity ("Gym 2h") that pauses classification and logs the time as Offline (or optionally Productive). |
| **Away time** | Idle gap above the idle threshold, optionally labeled by the user. |
| **Day boundary** | Configurable "day starts at" (default 04:00) so late-night work counts to the previous day. |
| **Coins** | Local reward currency earned from focused time, balanced days, focus stretches, rewarded blocks and quests. Spent only on cosmetics. |
| **Companion** | An original illustrated character that reflects your day. It has no needs and never shows a sad or shamed state. |
| **Journey** | A map of regions the companion walks along. Distance = productive hours (capped per day). |
| **Balanced day** | A day with distracting time inside the budget **and** at least 60 minutes of productive time (both thresholds are editable). |
| **Streak** | Consecutive Balanced days, with rest tokens so one off day never wipes it out. |
| **Quest** | A small optional daily or weekly goal generated locally from your own 14-day baseline. |
| **Focus window** | A free stretch of at least 45 minutes between calendar events, inside work hours. The app suggests it; the user accepts it to "protect" it. |
| **Meeting** | A calendar event that has at least one other attendee or a video-call link, and is marked Busy and not declined. |
| **Focus list** | The one to three reminders the user picks for today. The first is the **current task**. |
| **Protected focus time** | Productive time inside accepted focus windows, divided by the elapsed length of those windows. |

---

## 5. Feature specification

Priority: **P0** = MVP, **P1** = v1.0 launch, **P2** = v1.x, **P3** = later.

### 5.1 Tracking engine

| ID | Feature | Detail | Priority |
|---|---|---|---|
| T1 | Frontmost-app tracking | Observe app activation events. Record `bundleID`, start, end. No special permission needed. | P0 |
| T2 | Idle detection | Pause tracking when no keyboard/mouse input for the idle threshold (default 3 min, range 1–30). Per-app override "Count as active while idle" (default ON for video players, conferencing apps, and presentation apps). | P0 |
| T3 | Sleep, lock, screensaver | Close the current Activity when the Mac sleeps, locks or starts the screensaver. Resume on wake/unlock. | P0 |
| T4 | Website tracking | For supported browsers (Safari, Chrome, Arc, Brave, Edge, Firefox where possible) read the active tab's **host only** (e.g., `youtube.com`). Needs per-browser Automation permission. If unreadable (private window, permission denied), fall back to the browser's app-level category. | P1 |
| T5 | Optional window-title rules | Opt-in, needs Accessibility permission. Rules like "Safari + title contains 'Jira' → Productive". Titles are evaluated in memory and **never stored**, only the resulting category. | P2 |
| T6 | Tracking schedule | Track always, or only on chosen days/hours. | P1 |
| T7 | Pause tracking | Menu bar: pause for 15 min / 1 h / until tomorrow / until I resume. Paused time is not recorded. | P0 |
| T8 | Exclusions | Apps/sites never recorded at all (e.g., password manager, banking). | P0 |
| T9 | Multi-display / full-screen / Spaces | Frontmost app logic works regardless of display. Full-screen apps are tracked normally. | P0 |
| T10 | Crash-safe recording | Activities are flushed to disk at least every 30 s so a crash loses < 30 s. | P0 |

### 5.2 Classification

| ID | Feature | Detail | Priority |
|---|---|---|---|
| C1 | Pre-classified defaults | Ship a bundled, offline list of ~300 popular apps and ~300 domains with default categories (Xcode, VS Code, Terminal, Figma, Notion = Productive; Netflix, TikTok, Steam, Reddit = Distracting; Finder, System Settings = Neutral). Updated with app releases only. | P0 |
| C2 | Role templates | Onboarding picks a starting profile: Developer, Designer, Writer, Student, Generic. Each tweaks defaults (e.g., YouTube = Neutral for Students, Distracting for Developers). | P1 |
| C3 | Easy re-classify | In any list, one click to change an app/site category. Changes apply to history optionally ("recalculate past data?"). | P0 |
| C4 | "I'm working on this" override | From a nudge or menu bar: treat the current app/site as Productive for 15 min / 1 h / today. Does not change the permanent rule. | P0 |
| C5 | Unclassified prompts | First time a new app is used for more than 2 minutes, show a quiet menu-bar badge (no popup): "3 new apps to classify". | P1 |
| C6 | Per-mode categories | Optional second ruleset ("Evening") where categories differ. | P3 |

### 5.3 Productive Mode and nudges

| ID | Feature | Detail | Priority |
|---|---|---|---|
| N1 | Productive Mode toggle | Menu bar click, global hotkey (default ⌃⌥F), Shortcuts action, or schedule (e.g., Mon–Fri 09:00–17:30). | P0 |
| N2 | Live drift nudge | When Productive Mode is ON and a Distracting app/site is frontmost for **more than the grace delay** (default 15 s, range 0–120 s), show a small non-modal banner near the menu bar: "Drifting? 32 min of budget left. [Back to work] [This is work] [Snooze 10 min]". Auto-dismiss after 8 s. Max once per 5 min per app. | P0 |
| N3 | Budget thresholds | System notifications at 50%, 80%, 100% of budget (each individually toggleable). | P0 |
| N4 | Budget-exhausted reminder | At 100%: persistent but dismissable card: "Budget used up. Time to get back to work." Actions: **Back to work** (re-activates the last Productive app), **5 more minutes** (limited to N per day, default 2), **I'm working** (reclassify for 1 h). With the Today plan on, the card also names the current task (W8). | P0 |
| N5 | Escalation levels | **Gentle** (banner and notification only), **Firm** (after 100%: translucent overlay card reappears every 2 min while on distracting apps), **Strict** (after 100%: distracting app is hidden each time it is activated; 3-minute cooldown after "Back to work"). User picks one, default Gentle. | P1 |
| N6 | Focus-friendly suppression | No nudges while: a screen-sharing/presentation app is frontmost (user-listed apps), system Do Not Disturb/Focus is on and "respect DND" is enabled (default ON), or the user is in a custom block. | P0 |
| N7 | Menu-bar status icon | Icon changes tint/shape by state: productive (green ring), distracting (amber), budget exhausted (red), paused (gray). Optional live text, e.g., "32m left". Colour-blind safe (shape plus colour). | P0 |
| N8 | System Focus integration | A Focus Filter lets the user say "when my Work Focus is on, turn on Productive Mode". | P2 |
| N9 | Break reminders | Optional: after X minutes of continuous productive time, suggest a break (default off). | P2 |
| N10 | Tone setting | Choose message tone: Neutral, Friendly, Direct. Copy lives in a local string table. | P2 |

**Escalation sequence (default):**

```
Distracting app frontmost > 15 s in Productive Mode  → banner (N2)
Budget reaches 50% / 80%                              → notification (N3)
Budget reaches 100%                                   → reminder card (N4)
Gentle: stop here.  Firm: card returns every 2 min.  Strict: hide the app.
```

### 5.4 Budget rules

| ID | Feature | Detail | Priority |
|---|---|---|---|
| B1 | Daily budget | Minutes per day with a slider and numeric field. Separate values for weekday vs. weekend. | P0 |
| B2 | Budget scope | **Work hours only** (default; user sets hours) or **All day**. Distracting time outside scope is recorded in stats but doesn't consume the budget. | P0 |
| B3 | Per-category sub-budgets | e.g., Social media 20 min, Video 30 min, within a total. | P2 |
| B4 | Per-app caps | Cap for a single app/site (e.g., Reddit 15 min). | P2 |
| B5 | Budget reset | At the day boundary. Show "resets in 3 h 12 m". | P0 |
| B6 | Carry-over (optional) | Unused budget carries over up to X min to the next day. Default off. | P3 |
| B7 | Budget history | Show budget vs. actual per day, with a streak of "days under budget". | P1 |

### 5.5 Custom blocks (the "2h gym" feature)

| ID | Feature | Detail | Priority |
|---|---|---|---|
| K1 | Start a block | Menu bar → "Start block…" → pick a preset or type a name + duration (or "until I stop"). | P0 |
| K2 | Block behavior | While a block runs: nudges are off, the budget does not consume, and time is logged as **Offline** (or **Productive** if the template says so). Mac activity during a block is still recorded but flagged, and shown in stats as "used Mac during block". | P0 |
| K3 | Presets | Gym, Walk, Lunch, Meeting, Call, Reading (offline), Study (offline, counts as Productive), Break. All editable, plus custom templates with name, icon, colour, default duration and category mapping. | P0 |
| K4 | End of block | Notification at the end: "Gym finished. Back on the clock?" with [Extend 15 min] [Done]. | P0 |
| K5 | Schedule blocks | Recurring blocks (e.g., Gym Mon/Wed/Fri 18:00–20:00) that start automatically. | P1 |
| K6 | Away-time labeling | When idle exceeds a threshold (default 10 min) and the user returns, show: "You were away 2 h 5 m. What was it?" with chips (Gym, Lunch, Meeting, Break, Other…) or Discard. Unlabeled gaps stay as "Away". | P1 |
| K7 | Calendar-driven blocks | Optional, read-only calendar access. Events can auto-start blocks (match by keyword, e.g., "Gym", "Lunch"). Local only, no calendar data is stored beyond event title match rules. Specified in W4 (section 5.9). | P1 |
| K8 | Shortcuts / App Intents | Actions: Start Block, End Block, Toggle Productive Mode, Get Budget Remaining. | P2 |

### 5.6 Stats and insights

| ID | View | Content | Priority |
|---|---|---|---|
| S1 | **Today** | Focus Score ring; productive / distracting / neutral / offline totals; budget bar with remaining time; hourly stacked timeline; top 5 apps/sites; current streak. | P0 |
| S2 | **Week** | Daily stacked bars; score line; budget adherence markers; best focus day; compare with the previous week. | P0 |
| S3 | **Month** | Calendar heatmap by Focus Score; totals; average score; days under budget; trend line. | P1 |
| S4 | Day detail | Click any day for its timeline and a sortable list of apps/sites with time, category and share. | P0 |
| S5 | Top distractions | Ranked apps/sites by wasted time, with a one-click "set a cap" action. | P1 |
| S6 | Focus quality | Focus Time (longest streak), context switches per hour, average length of productive stretch. | P1 |
| S7 | Best hours | Heatmap of hour-of-day × day-of-week by Focus Score, to find when the user focuses best. | P2 |
| S8 | Custom range | Pick any date range and compare two ranges. | P2 |
| S9 | Weekly review | Monday notification + a summary card: hours worked, score vs. last week, biggest distraction, one suggested tweak (rule-based, local). | P1 |
| S10 | Block stats | Time spent in each custom block over the period. | P1 |
| S11 | Export | CSV/JSON export of daily summaries and (optionally) activities for a date range. | P1 |
| S12 | Widgets | Desktop/Notification Centre widgets: today's score, budget remaining. | P2 |

Insights are generated by **local rules** (e.g., "Most distraction happens 14:00–16:00") and never by a cloud model.

### 5.7 Settings and data controls

| ID | Feature | Priority |
|---|---|---|
| D1 | Launch at login (login item) | P0 |
| D2 | "Never store" switches: website hosts, per-app detail (store only category totals) | P1 |
| D3 | Data retention: raw activities kept 90 days by default (30 / 90 / 365 / forever); daily summaries kept forever | P1 |
| D4 | Delete data: all, or by date range, or by app/site | P0 |
| D5 | Encrypted backup file export/import (user-chosen location) for moving to a new Mac | P2 |
| D6 | Permission status page: shows each permission, why it's needed, and a button to open System Settings | P0 |
| D7 | Menu bar only / Dock icon / both | P1 |
| D8 | Keyboard shortcuts configuration | P1 |
| D9 | Playful layer on/off (asked in onboarding; can be changed any time; turning off hides everything but keeps progress) | P1 |
| D10 | Reward notifications and sounds (both **off** by default) | P1 |

### 5.8 Playful layer (companion, coins, journey)

Optional. Inspired by step-counter apps like Walkie: steps from Apple Health move a cat along a journey map, coins buy outfits, and daily quests, streaks and badges keep it fun. What we borrow and what we leave out:

| Borrow | Leave out, and why |
|---|---|
| Automatic: nothing to start or stop, rewards come from tracking that already runs | Friends, leaderboards, races and accounts: they need a server and personal data, which breaks the privacy promise |
| A companion that reflects how your day is going | A pet that cries or looks sad when you fall behind: that is guilt, not motivation |
| A journey map where progress unlocks places and chests | Diamond packs, subscription coin boosters and paid chests: paying for progress is the wrong incentive in a focus tool |
| Coins and a wardrobe for cosmetics | Rotating limited-time shops and event countdowns: fear of missing out pulls people into the app |
| Daily quests sized to your own baseline | Mini-games and anything that needs daily care |
| Streaks that forgive breaks | Streak-loss alarms |
| Badges and titles | Public profiles |

#### Rules the layer must follow

| # | Rule |
|---|---|
| R1 | Rewards come only from tracked work and healthy habits. Opening the app earns nothing. |
| R2 | The companion has no needs: no hunger, no decay, nothing to feed, it can't leave or die. |
| R3 | No shaming. No sad states, no "you lost your streak" messages. Wording is neutral and warm. |
| R4 | Healthy limits. Coins from focused time stop at 8 productive hours a day, and total coins stop at 100 a day. Working longer earns nothing extra. |
| R5 | Balance is rewarded: completed blocks (Gym, Walk, Lunch) earn coins, and taking a break after a long stretch counts toward a quest. |
| R6 | Single-player and offline. No data about rewards ever leaves the Mac. |
| R7 | Cosmetics only. Nothing bought changes tracking, budgets or nudges. |
| R8 | Quiet. Reward notifications and sounds are off by default. At most one reward notification a day when enabled. |
| R9 | Original art by a human illustrator. The character, names and items are our own; we do not imitate Walkie's cat or any other app's characters. |
| R10 | One switch turns it off. When off, the app looks and behaves like the plain tracker, and progress is kept for later. |

#### Features

| ID | Feature | Detail | Priority |
|---|---|---|---|
| G1 | Companion | Lives in the popover strip and the Journey tab only (the menu bar keeps the budget capsule). States come from real data: **calm** (default), **focused** (in a 45+ minute stretch), **proud** (Balanced day reached), **sleepy** (before the day starts or after hours), and **joins your block** (stretching during Gym, walking during Walk, eating during Lunch). Name and look are chosen in onboarding. | P1 |
| G2 | Coins | Earned by the rules in Appendix D. A "Why did I get these coins?" list shows every ledger entry. Coins show up live for the day so far, in 10-minute steps. | P1 |
| G3 | Journey | A map of regions. 1 productive hour = 1 unit of distance, up to 8 per day. A chest appears every 10 hours; finishing a region (40 hours) unlocks the next region and a new backdrop. Journey tab shows the map, the next chest and the last five finds. | P1 |
| G4 | Chests | Journey chests plus one free weekly chest. Contents are cosmetics. Tier depends on Balanced days that week (1–3 small, 4–5 medium, 6–7 large). Contents odds are shown before opening. The opening animation is 1–2 seconds and skippable. | P1 |
| G5 | Shop and wardrobe | A fixed catalogue (no rotating shelf, no countdowns). Categories: companion outfits and accessories, backdrops, menu-bar capsule skins, day-ribbon textures, app icon variants. Capsule and ribbon skins must keep the data colours and contrast rules from the UI guideline. | P1 |
| G6 | Daily quests | Three optional quests a day, generated on the Mac from the user's last 14 days (target = about the user's median, never a stretch). Examples: stay under budget; one 45-minute focus stretch; first 30 minutes productive before any distraction; finish a Gym or Walk block; take a 10-minute break after 90 minutes of work; classify 3 new apps; finish above your usual score. Missing a quest has no penalty. | P1 |
| G7 | Weekly quests | One or two longer goals per week (for example, 4 Balanced days). | P2 |
| G8 | Streak with rest tokens | Balanced-day streak. You earn one rest token every 7 days (bank up to 2). A rest token is used automatically on an off day. Days outside your tracking schedule (for example weekends) don't count either way. Screens show "best: N days" and never announce a loss. | P1 |
| G9 | Badges and titles | Positive milestones only: lifetime focus hours (10, 50, 100, 500, 1000), longest stretch, early start, a full week of Balanced days, 30 days under budget, block variety, comeback (a Balanced day after 7 off days). Titles appear in the Journey tab. | P1 |
| G10 | Weekly recap | A card with the companion, the week's score, Balanced days and the biggest win. Optional "Save as image" is a local export the user triggers. App names are excluded unless the user switches them on. Nothing is uploaded. | P2 |
| G11 | Seasonal items | Date-based cosmetics shipped inside app updates and unlocked by the Mac's calendar. No server. | P3 |
| G12 | Challenge a friend (decision needed) | No live leaderboard. A challenge is a small file or link shared through the system Share sheet; each person keeps their own result and can compare by sharing a result card. Needs a privacy review before we commit. | P3 |
| G13 | Reduce playful UI | A setting that hides the companion, coin counter and chest dots while keeping stats unchanged. | P1 |
| G14 | Optional sound | A soft sound for chest opening and quest completion. Off by default. | P2 |

#### Where it appears

| Surface | Playful content |
|---|---|
| Menu bar | None. Only the budget capsule. |
| Popover | A one-line strip: companion, today's coins, the active quest. Never larger than the Focus Score. |
| Dashboard | A **Journey** item in the sidebar (hidden when the layer is off): map, chests, quests, wardrobe, badges. |
| Nudges and reminders | Unchanged and neutral. An optional "companion voice" setting is off by default. |
| Notifications | Only if enabled: the weekly chest is ready. |

#### Engine behaviour

- A **RewardsEngine** reads HourBucket and DailySummary (it never reads raw activities) and writes an append-only ledger.
- Every ledger entry is keyed by (day, kind, reference), so recalculating never double-pays. Changing the Mac's clock cannot create a second payout for the same day.
- Deleting activity history does **not** remove coins, items or badges. Resetting the playful layer is a separate action.
- Apps the user has not classified earn no coins until classified.
- Because classification is set by the user, mislabelling an app as productive only fools the user. The daily caps and the "unclassified earns nothing" rule are the only guards, and we say so openly.
- The first 7 days use default quest sizes until there is a baseline.

#### Acceptance criteria (examples)

- Given 9 productive hours in a day, coins from focused time are 48 (the 8-hour cap), not 54.
- Given a tracked day of 4 hours productive and 70 minutes distracting with a 60-minute budget, no "under budget" bonus is paid.
- Given a Balanced day followed by a day marked off, a rest token is used and the streak number stays the same.
- Given the layer is turned off and on again, coins, items and streak are unchanged.
- Given a day tracked with no network at all, every reward still works.

### 5.9 Today plan (Calendar and Reminders)

Optional. Two separate connections, each off until the user turns it on: **Calendar** gives the shape of the day, **Reminders** gives the work. The plan answers the question the rest of the app cannot: what was I supposed to be doing, and when?

#### Rules the plan must follow

| # | Rule |
|---|---|
| Q1 | Read-only. The app never creates or edits calendar events. The only optional write is marking a reminder done (W10), behind its own switch. |
| Q2 | Titles are used live and never stored. The database keeps only an item identifier, a matched rule and counted seconds. |
| Q3 | Everything works without the plan. Turning it off, or revoking access in System Settings, leaves tracking, budgets and stats exactly as they were. |
| Q4 | Each permission is explained before the macOS prompt, asked at the moment the user turns the feature on, and never during first launch unless the user chooses it in onboarding. |
| Q5 | No coins for finishing reminders. Completion is self-reported, so the plan feeds focus and context, not the reward economy. |
| Q6 | The user chooses which calendars and which reminder lists are read. Nothing is read from the others. |
| Q7 | Nothing is sent anywhere. If the user's calendar syncs through iCloud, Google or Exchange, that is macOS doing it, not this app. |

#### Features

| ID | Feature | Detail | Priority |
|---|---|---|---|
| W1 | Calendar connection | Settings switch with a plain explanation, then the macOS full-access prompt for events. The user picks which calendars count (for example Work yes, Birthdays no). Read-only. | P1 |
| W2 | Focus windows | Finds free stretches of 45+ minutes inside work hours using the rules in Appendix E and shows up to 3 as suggestions on the Plan screen. **Accept** protects a window; ignoring it costs nothing. An accepted window can turn Productive Mode on at its start (default on). | P1 |
| W3 | Meeting awareness | A Meeting (see section 4) automatically behaves like a Meeting block: no nudges, nothing counted against the budget, time logged as Neutral (or Productive if the Meeting template says so). Apps used during it are still recorded and flagged. | P1 |
| W4 | Event-to-block rules | The user maps keywords to block templates ("Gym" → Gym, "Lunch" → Lunch). A matching event starts the block at its start time and ends it at its end time. Only the keyword rule is stored, never the event title. This delivers K7. | P1 |
| W5 | Meeting heads-up | If a Distracting app is frontmost and a Meeting starts within 10 minutes, the drift nudge reads "Drifting? Your Design review starts in 10 min." Once per event. It gives a break a natural end. | P1 |
| W6 | Reminders connection | Settings switch, then the macOS full-access prompt for reminders. The user picks which lists count. Read-only by default. | P1 |
| W7 | Focus list | The user picks 1 to 3 reminders for today. Suggestions come from overdue, due today and flagged items in the chosen lists (up to 5 shown). Reorder by dragging. The first item is marked **Now**. The list clears at the day boundary and is never auto-filled. | P1 |
| W8 | Current task everywhere it helps | The popover shows a "Now" row with the task and when the next focus window ends. The budget-exhausted card (N4) adds "Back to: Draft Q4 proposal" above its buttons. Nothing about the task appears in the menu bar. | P1 |
| W9 | Time per task | While a task is current and Productive Mode is on, productive time accrues to it. The Plan screen shows today and the last 14 days. Stored as reminder identifier plus seconds. | P2 |
| W10 | Mark done | A check button on the focus list marks the reminder done in the Reminders app. Needs the user to allow it separately in Settings. | P2 |
| W11 | Meeting-aware budget | Optional, off by default. On a day with a lot of meetings the distraction budget scales down to the real free time, with a floor of half the normal budget (formula in Appendix E). The change is shown on the capsule: "Budget 30m today, 5h of meetings". | P2 |
| W12 | End-of-day summary | Optional notification at the end of work hours: protected focus time against the windows, and how many focus-list tasks were finished. Off by default, max one a day. | P2 |
| W13 | Plan screen | A **Plan** item in the dashboard sidebar (shown only when Calendar or Reminders is connected). See the UI guidelines, section 9.8. | P1 |

#### Where it appears

| Surface | Plan content |
|---|---|
| Menu bar | None. |
| Popover | A "Now" row: current task and "Window ends 15:55". Hidden when there is no focus list. |
| Dashboard | **Plan** item: calendar lane, focus windows, your day, focus list, protected focus time. |
| Nudges and reminders | Meeting heads-up wording (W5). Task name on the budget-exhausted card (W8). |
| Notifications | Only W12, and only if enabled. |

#### Engine behaviour

- **PlanEngine** reads events and reminders through EventKit, reacts to the store-changed notification, and recalculates windows when events change. It runs only while at least one connection is on.
- Event and reminder titles live in memory for display. After a restart they are read again from the system.
- If a calendar or list the user chose is deleted, it is dropped from the choice silently and shown as "Not found" in Settings.
- Time per task is keyed by (day, reminder identifier). If the reminder is deleted, the seconds stay under "Removed task" and drop out after the retention period.
- Completing a reminder in the Reminders app removes it from the focus list within a few seconds. Its counted time stays.

#### Acceptance criteria (examples)

- Given Busy meetings 09:00 to 10:00 and 11:00 to 12:00 and a 5-minute buffer, a 50-minute window (10:05 to 10:55) is suggested. A 40-minute gap is not.
- Given an event marked Free, a declined event, or an all-day event the user has not set as busy, none of them removes a focus window.
- Given a Distracting app in front at 14:20 and a Meeting at 14:30, the nudge shows the heads-up wording once, and not again for that event.
- Given the user revokes Calendar access in System Settings, the Plan screen shows "Calendar access is off" with a button to open System Settings, and all other features work unchanged.
- Given Calendar and Reminders are both off, the Plan item is not in the sidebar and the Today screen is identical to a build without section 5.9.
- Given a database export, no event title or reminder title appears in it.

---

## 6. UX

### 6.1 Surfaces

1. **Menu bar item** (always on): state icon, optional "32m left" text. Click opens a popover.
2. **Popover:** Productive Mode toggle, budget bar, today's score, quick "Start block", "Pause", "Open dashboard". With the playful layer on, a one-line strip shows the companion, today's coins and the active quest. With the Today plan on, a "Now" row shows the current task and when the next focus window ends.
3. **Dashboard window:** sidebar with Today · Plan (only when Calendar or Reminders is connected) · Week · Month · Apps & Sites · Blocks · Journey (only when the playful layer is on) · Settings.
4. **Nudge banner / reminder card:** lightweight floating panel that does not steal keyboard focus.
5. **Notifications:** standard macOS notifications with action buttons.

### 6.2 Onboarding (target < 3 min)

1. Welcome and the privacy promise ("Nothing leaves your Mac. Here's how to verify.").
2. Pick role template.
3. Set daily budget and work hours.
4. Choose nudge style: Gentle (default) / Firm / Strict.
5. Review 10 suggested app classifications; confirm.
6. Enable notifications; optionally enable website tracking (explains the per-browser prompt).
7. Optional: connect Calendar and Reminders for the Today plan. Each is a separate choice, explained before the macOS prompt, and skippable.
8. Choose a companion, or pick "No companion" (one tap; the layer can be turned on later).
9. Done: first nudge preview so users see what to expect.

Accessibility permission is **not** asked in onboarding. It is offered only when the user turns on window-title rules.

### 6.3 Example copy

| Moment | Copy |
|---|---|
| Drift banner | "Drifting? 32 min of budget left." |
| 80% budget | "80% of today's budget used. 12 min left." |
| 100% budget | "Budget used up. Back to work?" |
| Block end | "Gym finished. Ready to get back?" |
| Away prompt | "You were away 2 h 5 m. What was it?" |
| Empty stats | "Not enough data yet. Use your Mac for a bit and check back." |

### 6.4 Visual and accessibility requirements

- Native SwiftUI look; Light/Dark; follows system accent.
- Full VoiceOver labels; all charts have text alternatives and a data table view.
- Colour is never the only signal (icons/patterns too); contrast ≥ 4.5:1.
- Respect Reduce Motion and Increase Contrast.
- All shortcuts remappable.

---

## 7. Behavior rules and edge cases

| Case | Rule |
|---|---|
| Rapid app switching (< 2 s) | Activities shorter than 2 s are merged into the previous one to avoid noise. |
| Watching video with no input | Per-app "count while idle" handles this. Default ON for known media/conferencing apps. |
| Mac sleeps mid-activity | Activity ends at sleep time, not wake time. |
| Clock change / DST / time zone travel | Store timestamps in UTC and the day-boundary computation in the user's current time zone. Daily totals recompute on time-zone change. |
| Midnight/day-boundary crossing | An Activity spanning the boundary is split. |
| Budget exceeded outside work hours | Not counted when scope = Work hours. |
| App renamed/updated | Identity = bundle ID. Display name refreshes from the installed app. |
| App uninstalled | Keep history with the last known name and generic icon. |
| Browser URL unavailable | Fall back to app-level category. Show "limited data" note for that period. |
| Multiple user accounts on the Mac | Each macOS user has their own separate data. |
| Fast User Switching | Tracking pauses while the session is inactive. |
| Meetings (Zoom/Meet/Teams) | Default category Neutral/Productive per role template; idle override applies. |
| Reclassify with history | Ask whether to apply to past data. Recompute daily summaries accordingly. |
| User force-quits the app | Tracking stops. On next launch show "Tracking was off from 14:02 to 14:40". |
| Budget "5 more minutes" abuse | Limited per day; counter visible; extension time still counts as distracting in stats. |
| Overlapping events | Treated as one busy stretch. The earlier start and later end are used. |
| Event time zone changes (travel) | Events are read in the Mac's current time zone; windows recalculate. |
| Event runs longer than planned | The app follows the calendar, not the clock. If the user ends the Meeting block early, tracking resumes from that moment. |
| Meeting while Productive Mode is off | Nothing changes; the Meeting block still logs the time. |
| Same item in two calendars (invites) | Deduplicated by the event identifier. |

---

## 8. Technical architecture

### 8.1 Platform and stack

- Swift 6, SwiftUI (AppKit where needed), **macOS 14 Sonoma and later** (recommended; confirm in open questions).
- Persistence: SQLite via GRDB.
- Charts: Swift Charts.
- Notifications: UserNotifications. Login item: `SMAppService`. Shortcuts/Focus Filter: App Intents.
- No third-party analytics or crash SDKs.

### 8.2 Modules

```
┌────────────── Menu bar app (single process) ──────────────┐
│ EventSources → Tracker → Classifier → Accountant → Store  │
│     │                                       │             │
│  (app activation,                      BudgetEngine ──► Coach (nudges, reminders)
│   idle, sleep/lock,                         │             │
│   browser host)                         Stats Aggregator ─► Dashboard UI
└───────────────────────────────────────────────────────────┘
```

| Module | Responsibility |
|---|---|
| EventSources | Normalise OS signals into a stream: `appActivated`, `appTerminated`, `userIdle(Bool)`, `systemSleep/Wake`, `screenLock/Unlock`, `browserHostChanged`. Injectable clock and fake sources for tests. |
| Tracker | Builds Activities from the stream; merges blips; flushes every 30 s. |
| Classifier | Maps `(bundleID, host)` → Category via user rules, then defaults, then Neutral. |
| Accountant | Applies idle, blocks, pauses, exclusions and the day boundary. Produces classified time slices. |
| BudgetEngine | Computes budget used/remaining; emits threshold events. |
| Coach | Decides whether and how to nudge (grace delay, cooldowns, suppression rules, escalation level). |
| Aggregator | Maintains DailySummary and hourly buckets incrementally. |
| PlanEngine | Reads Calendar and Reminders through EventKit, finds focus windows, applies Meeting and keyword rules, tracks the focus list and current task. Read-only unless W10 is enabled. |
| UI | SwiftUI views: popover, dashboard, onboarding, nudge panel. |

### 8.3 Data model

```
Activity(id, startUTC, endUTC, bundleID, host?, category, idleExcluded Bool,
         blockID?, mode)               -- raw, retained per retention setting
HourBucket(dayKey, hour, productiveSec, distractingSec, neutralSec, offlineSec)
DailySummary(dayKey, productiveSec, distractingSec, neutralSec, offlineSec,
             budgetMin, distractingInScopeSec, focusScore, longestFocusSec,
             contextSwitches, topItemsJSON)
Rule(id, kind[app|host|titleContains], pattern, category, appliesTo?)
Budget(id, weekdayMin, weekendMin, scope[work|all], workHours, extensionsPerDay)
BlockTemplate(id, name, icon, color, defaultMin, categoryMap)
BlockInstance(id, templateID?, name, startUTC, endUTC?, plannedMin)
Settings(key, value)

-- Playful layer (all local)
LedgerEntry(id, createdUTC, dayKey, kind[focus|underBudget|stretch|block|quest|chest|purchase],
            refID, coins)               -- append-only, unique on (dayKey, kind, refID)
Wallet(coins, lifetimeCoins)            -- derived from the ledger
Quest(id, dayKey|weekKey, templateID, target, progress, rewardCoins, status)
StreakState(current, best, restTokens, lastQualifiedDayKey)
JourneyState(regionID, distanceHours, nextChestAtHours)
Inventory(itemID, acquiredUTC, equippedSlot?)
Badge(id, unlockedUTC)
CompanionPrefs(name, characterID, enabled, voiceEnabled)

-- Today plan (no titles are stored)
PlanSettings(calendarsEnabled, remindersEnabled, calendarIDs[], listIDs[],
             windowMinLen, bufferMin, autoProductiveMode, meetingAwareBudget, markDoneEnabled)
CalendarRule(id, keyword, blockTemplateID)        -- the keyword only, never event titles
FocusWindow(dayKey, startUTC, endUTC, state[suggested|accepted|ignored], productiveSecInside)
PlanItem(dayKey, reminderID, position, focusSec, state[open|done|removed])
```

Window titles, URLs beyond host, page content and keystrokes are **never** persisted.

### 8.4 OS signals (verify each in the week-0 spike)

| Need | Approach |
|---|---|
| Frontmost app | `NSWorkspace` activation notifications; read `frontmostApplication` on launch |
| Idle | Seconds since last input event from the system event source |
| Sleep / lock | Workspace sleep/wake and screen-sleep notifications; the system's screen-locked distributed notification |
| Browser host | AppleScript/Automation for Safari and Chromium browsers; per-browser permission; poll every 2 s only while the browser is frontmost |
| Titles (optional) | Accessibility API, only when T5 is enabled |
| Focus Filter | App Intents `SetFocusFilterIntent` |
| Calendar and Reminders | EventKit. Request full access to events and to reminders separately (the macOS 14 APIs `requestFullAccessToEvents` and `requestFullAccessToReminders`), with usage descriptions in Info.plist. React to the event-store-changed notification. Needs the Calendars and Reminders entitlements if the build is sandboxed. Verify prompts, revoked-access behaviour and Google/Exchange accounts in the week-0 spike |

### 8.5 Performance budgets

| Metric | Target |
|---|---|
| CPU (idle, tracking) | < 1% average |
| Memory | < 80 MB resident |
| Disk | < 50 MB per year of raw data at typical use |
| Launch to menu bar | < 1 s |
| Energy impact | "Low" in Activity Monitor; no timers firing faster than 2 s while idle |
| Dashboard load (90 days) | < 300 ms from aggregates |

---

## 9. Privacy and security

### 9.1 Promises (each testable)

1. The app has **no outgoing network connections** about user data. The Mac App Store build declares no network entitlement.
2. No accounts, analytics, ads, crash-reporting SDKs or third-party code that touches data.
3. Window titles, page content, keystrokes and screenshots are never read or stored by default.
4. All data can be exported and deleted in-app at any time.
5. Uninstalling removes everything (documented path for leftovers).
6. The playful layer is single-player: rewards are computed on the Mac, with no accounts, friends or leaderboards, and nothing about them is sent anywhere.
7. The Today plan is read-only, off by default, and never stores event or reminder titles. Revoking access in System Settings turns it off without affecting anything else.

### 9.2 Hardening

- Hardened runtime; notarized; signed with Developer ID (direct build) or App Store signing.
- Database in the app's container/support folder with FileVault expected; additionally encrypt with a key stored in the Keychain (protects against casual file copying; it does not protect against malware running as the same user, and the docs say so).
- Privacy manifest included. Minimal entitlements. No scripting beyond browser Automation.
- Verifiability: publish the privacy design and optionally open-source the tracking/accounting engine; tell users how to confirm with a network monitor (e.g., Little Snitch or Activity Monitor) that nothing is sent.

### 9.3 Updates and licensing without breaking the promise

- **Auto-update (direct build):** an update check is the only network call. It sends no user data and is off with one toggle ("Check for updates manually"). In the Mac App Store build, the store updates the app and the app makes no network calls at all.
- **Licensing:** in the Mac App Store build, purchases and the entitlement check go through StoreKit (section 10.2), and the app itself needs no account and no network permission. In a later direct build, an offline-validated signed licence key replaces StoreKit behind the same entitlement interface (no phone-home), and the licence can't be revoked remotely, which is an intentional trade-off. The trial is a local counter in both.

### 9.4 Threat model (short)

| Threat | Mitigation |
|---|---|
| Other app reads our DB | Keychain-keyed encryption, minimal stored detail |
| Someone with Mac access sees habits | Optional app-lock (Touch ID) for the dashboard |
| Spyware misuse (partner/employer monitoring) | No remote access, no hidden mode, visible menu-bar icon, can't run without the user's consent. Marketing states it is for self-use. |
| Supply chain | No third-party analytics, pinned dependencies, notarized builds |

---

## 10. Distribution and business model

### 10.1 Distribution

| Option | Pros | Cons |
|---|---|---|
| **Mac App Store (StoreKit in-app purchase)** — recommended first | Discovery and trust, Apple handles payment, tax, refunds and Family Sharing, the trial and purchase live inside the app | Sandbox: Accessibility API can't be used by sandboxed apps (per Apple engineers), so no window-title rules; browser host reading needs per-browser Automation entitlements and may be limited. Apple takes a fee (15% under the Small Business Program if you qualify, otherwise 30%) |
| Direct (Developer ID, notarized) | Full features (Accessibility, browser Automation), flexible pricing, lower fees through a merchant of record | You build payments, updates and trust yourself |
| Both | Wider reach | Two feature tiers to maintain |

**Recommendation:** ship first on the Mac App Store with in-app purchase, using app-level tracking and the browser host where the sandbox allows (verify in the week-0 spike). Add a direct build later for the features the sandbox blocks (window-title rules) and for buyers who prefer to pay outside the store. This changes the earlier "direct first" advice, because the in-app purchase and trial are the chosen way to earn money.

### 10.2 Business model: free trial and Pro

**Shape.** Free download. The core stays free forever. A full 14-day trial of every Pro feature starts the first time the user turns on a Pro feature, not at install. After it ends, Pro features lock and the user can buy Pro once.

| Free forever | Pro (one-time purchase) |
|---|---|
| App tracking, one daily budget, Productive Mode, Gentle nudges and the budget reminder | Website tracking (T4) |
| Today and Week views, day detail, top apps | Firm and Strict escalation (N5) |
| Custom blocks with presets (K1–K4) | Scheduled blocks (K5), sub-budgets and per-app caps (B3, B4) |
| Pre-classified defaults and manual reclassifying | Month view, weekly review, block stats (S3, S9, S10) |
| All privacy controls, exporting your data (S11) and deleting it | Today plan: Calendar and Reminders (5.9) |
| | Widgets, Focus Filter, Shortcuts actions |
| | The playful layer (5.8) |

Rule: nothing that protects the user's data or privacy is ever locked. Exporting data, deleting data and the permission page are always free, which keeps privacy promise 4 true.

**Product and price (starting values).**

| Item | Value |
|---|---|
| Product | One non-consumable in-app purchase, "Focus Budget Pro" |
| Price | About $39, with Apple's regional price tiers. Test $29, $39 and $49 during the beta |
| Family Sharing | On |
| Promo | Offer codes for press and beta testers |
| Updates | All 1.x updates included. A future 2.0 may be a paid upgrade |

**Alternative to decide (see open questions):** a subscription (for example $3.99 a month or $29 a year) with Apple's built-in introductory free trial, and a lifetime option next to it. A subscription gives recurring income and a native trial that Apple enforces, but it fits a privacy-first, no-account product less well and users resist it.

**How the trial works.**

- A local counter stored in the Keychain records the date the first Pro feature was turned on. Day count uses the Mac's clock, with simple rollback detection (a clock that moves back freezes the trial rather than extending it).
- A determined user can bypass a local trial. We accept that and say so, because the alternative needs a server.
- During the trial every Pro feature works fully. There is no watermark and no reduced mode.
- When the trial ends, Pro features switch off but nothing is deleted. History, rules, windows and focus lists stay and come back on purchase.

**Entitlement.**

- A single `Entitlements` interface answers "is Pro unlocked?" from three sources, in order: a verified StoreKit transaction, an active trial, otherwise free. A later licence-key build plugs into the same interface.
- StoreKit 2 verifies the signed transaction on the Mac and caches it, so the check works offline. The app makes no network calls of its own for this. Verify in the week-0 spike that the Mac App Store build needs no network entitlement.
- A **Restore purchases** button is always present, as the App Store requires.
- Refunds and Family Sharing changes arrive through StoreKit and are applied the next time the app checks.

**Paywall rules.**

| # | Rule |
|---|---|
| P1 | Never interrupt focus. No paywall, upsell or trial message inside a nudge, reminder card, popover or menu bar. |
| P2 | The trial starts when the user first uses a Pro feature, and the app says so before it starts. |
| P3 | Locked features say what they are and what Pro includes in one plain sentence. No countdown timers, no "limited offer", no repeated popups. |
| P4 | One quiet trial notice in the dashboard sidebar. One notification at the start of the last 3 days, only if notifications are on. None after the trial ends. |
| P5 | Free users keep everything they already had: data, rules and history are never held back. |
| P6 | Buying takes two clicks from any locked feature, and the Licence page in Settings shows the status, Restore purchases and a plain explanation of what was bought. |

**Acceptance criteria (examples).**

- Given a new install, no Pro feature is on and the sidebar shows no trial message. Turning on website tracking shows a sheet that starts the 14-day trial, and the sidebar then reads "Pro trial: 14 days left".
- Given the trial has ended, Firm and Strict fall back to Gentle, website tracking stops, and history and rules are kept. Buying Pro restores them with no re-setup.
- Given the Mac is offline, a previous purchase still unlocks Pro.
- Given the Mac's clock is moved back during the trial, the day count does not increase.
- Given a nudge or reminder card is on screen, it contains no purchase or trial text.

---

## 11. Quality and testing

- **Accounting engine:** pure, deterministic unit tests with a fake clock and scripted event streams (sleep mid-activity, DST, midnight split, idle overrides, blocks overlapping budgets). Target > 90% coverage on Accountant and BudgetEngine.
- **Golden day tests:** recorded synthetic days with expected daily totals.
- **Coach tests:** grace delay, cooldowns, suppression, escalation.
- **UI tests:** onboarding, budget setup, block start/stop.
- **Manual matrix:** macOS 14/15/26, Apple Silicon and Intel, multi-display, full-screen apps, Safari/Chrome/Arc/Firefox, Fast User Switching.
- **Soak test:** 7 days continuous run, check CPU/memory, DB growth.
- **Privacy test:** run under a network monitor and confirm zero data connections.

### Success metrics (measured without telemetry)

Because nothing is collected, use opt-in surveys, support feedback and App/Store reviews. Qualitative targets: setup under 3 min (observed in user tests), users report fewer "lost hours" after 2 weeks (survey of 20+ beta users), nudge dismiss feedback via an optional "was this helpful?" button stored **locally** and exported by the user if they choose to send it.

---

## 12. Roadmap (single developer, rough)

| Milestone | Scope | Weeks |
|---|---|---|
| M0 Spike | Frontmost app, idle, sleep/lock, browser host on Safari/Chrome; confirm permission flows and CPU budget | 1 |
| M1 Core | Tracker, Classifier with defaults, Accountant, SQLite store, tests | 3 |
| M2 Budget and coaching | Menu bar, Productive Mode, budget engine, N2–N7, pause, exclusions | 3 |
| M3 Stats | Today / Week / Day detail, top apps, export | 3 |
| M4 Blocks | Custom blocks, presets, away-time labeling, block stats | 2 |
| M5 Launch prep | Onboarding, role templates, Month view, weekly review, settings, notarization, licensing, private beta | 3 |
| M5a Purchase and trial | StoreKit 2 product, Entitlements interface, trial counter, Licence page, locked-feature states, App Store submission and review notes | 1 |
| M6 Playful layer (recommended as v1.1) | RewardsEngine and ledger (1 wk), companion + Journey + shop UI (3 wk), quests, streak and badges (1.5 wk), balance pass using the team's own data (1 wk). Art production by an illustrator runs in parallel for 4–6 weeks | 6–8 |
| M7 Today plan (recommended with or just after v1.1) | EventKit access and PlanEngine with focus-window rules (1.5 wk), Plan screen, popover row and card wording (1.5 wk), Meeting awareness and keyword rules (1 wk), time per task and polish (1 wk) | 4–5 |
| Post-launch | Window-title rules, sub-budgets, caps, widgets, Focus Filter, Shortcuts, calendar blocks, App Store Lite | ongoing |

Total to launch (M0–M5a): about 16 weeks, assuming one experienced Swift developer. M6 adds 6–8 weeks of development plus parallel illustration, and M7 adds 4–5 weeks. Treat as an estimate to refine after M0.

---

## 13. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| macOS updates change permission behavior (Automation/Accessibility) | Broken website tracking | Test every beta; degrade gracefully to app-level tracking |
| Misclassification annoys users | Bad nudges, uninstalls | Good defaults, role templates, "This is work" in every nudge, easy reclassification |
| Nudges feel naggy | Churn | Grace delay, cooldowns, DND respect, Gentle default |
| Crowded market | Slow adoption | Lead with budget + local-only; free trial; publish privacy design |
| Users bypass limits | Lower effectiveness | Accept by design; optional Strict level |
| Browser URL access varies by browser/private windows | Partial website data | Show "limited data" notes; offer a browser extension later |
| Solo-dev scope creep | Delay | Strict P0/P1 cut; M0 spike before committing |
| The fun layer becomes a distraction itself | Undermines the product | Rules R1–R10: no daily-care mechanics, no countdown shops, no notifications by default, one switch to turn it off |
| Reward gaming by mislabelling apps as productive | Rewards lose meaning | Daily caps, unclassified apps earn nothing, and an honest note that only the user is fooled |
| Illustration cost and time | Delay or weak art | Hire an illustrator early; launch with one companion and about 40 items |
| Copying another app's look | Legal and brand risk | Original character, names and items (R9) |
| Gambling-like mechanics | Ethics and store review risk | No paid chests, odds shown, cosmetics only |
| Calendar or Reminders access feels invasive | Users skip the feature or distrust the app | Off by default, read-only, separate switches, a plain explanation before each prompt, titles never stored, a visible "Read-only. Titles are never stored." line on the Plan screen |
| Wrong focus windows (busy events misread, all-day events) | Bad suggestions, lost trust | Conservative rules (Appendix E), one-tap ignore, user-chosen calendars, tested against recorded real calendars during dogfooding |
| EventKit behaviour differs by account type (iCloud, Google, Exchange) | Missing or duplicate events | Deduplicate by event identifier; test with all three in the week-0 spike |
| The plan turns into a task manager | Scope creep | Focus list capped at 3, no creating or editing reminders, no due-date tools |
| Local trial can be bypassed (clock changes, reinstalling) | Some lost sales | Rollback detection, trial stored in the Keychain, accept the loss rather than add a server |
| Sandbox limits website tracking and window rules in the store build | Weaker Pro value in the first release | Verify in the week-0 spike, price Pro on what works, add a direct build later |
| App Review rejects the app for permissions (Automation, Calendar) | Launch delay | Usage descriptions in plain words, per-feature prompts, review notes that explain the privacy design |
| Paywall feels pushy and breaks the calm brand | Bad reviews | Rules P1–P6, nothing in nudges, a free core that is genuinely useful |

---

## 14. Open questions for you

1. **Minimum macOS version:** 14 (recommended) or 13?
2. **Pricing model:** the spec now assumes free core plus a one-time Pro purchase with a 14-day trial (section 10.2). Confirm, or see question 16.
3. **Distribution first:** Mac App Store with in-app purchase (now recommended), with a direct build later. See question 18.
4. **Default escalation:** is Gentle right, or should Firm be the default?
5. **Window-title rules:** keep as optional P2, or drop to keep the privacy story simpler?
6. **Calendar integration:** is read-only calendar access acceptable for the "no data collected" promise, or should it stay out?
7. **Name:** is "Focus Budget" the final name? Check availability before you invest in branding.
8. **When to ship the playful layer:** with v1.0 (needs the illustrator in parallel from week 1) or as v1.1 (recommended: launch the core first)?
9. **Companion concept:** pick an original character. A cat is the obvious echo of Walkie, so consider something different (for example a small animal or creature that fits the capsule shape).
10. **Challenge a friend (G12):** worth the privacy review, or drop it for good?
11. **Paid cosmetic packs:** allowed later, or is everything earned only?
12. **Today plan timing:** with the playful layer in v1.1, or earlier because it is more directly useful than the fun layer?
13. **Marking reminders done (W10):** worth the extra write permission, or keep the plan strictly read-only?
14. **Meeting-aware budget (W11):** useful default-off option, or too clever? It changes the number the user set.
15. **Meeting definition:** is "another attendee or a video link" right, or should solo calendar blocks ("Focus time") also count as protected?
16. **One-time Pro or subscription:** one-time (recommended, fits the no-account promise) or a subscription with Apple's native free trial?
17. **Price:** test $29, $39 and $49, or fix a price now?
18. **Store-first:** accept the sandbox limits in the first release, or delay until a direct build can carry window-title rules?
19. **Free tier line:** is website tracking the right thing to lock, or should it stay free because it is central to the value?

---

## Appendix A — Default classification examples (illustrative)

| Productive | Neutral | Distracting |
|---|---|---|
| Xcode, VS Code, Terminal, iTerm, Figma, Sketch, Notion, Obsidian, Pages, Word, Excel, GitHub, Stack Overflow | Finder, System Settings, Messages (default), Calendar, Mail (default), Spotify | Netflix, YouTube (non-Student templates), TikTok, Instagram, X/Twitter, Reddit, Facebook, Steam, Discord (default), Twitch |

## Appendix B — Focus Score example

Day totals: Productive 4 h 30 m, Distracting 1 h 30 m, Neutral 1 h, Offline (Gym) 2 h.
`Score = 100 × 270 / (270 + 90) = 75`. Budget 60 min → over by 30 min (90 min used). Neutral and Gym are excluded from the score.

## Appendix C — Evidence behind key technical decisions

- Frontmost app can be observed with `NSWorkspace` and needs no special permission; window titles and URLs need Accessibility. Apple engineers state that Accessibility can't be used from a sandboxed app, which is why window-title rules would only come in a later direct build, while the first release is on the Mac App Store.
- The leading local Mac tracker, Timing, distributes outside the Mac App Store and keeps data local. Choosing the store first is a business decision (in-app purchase and trial), accepted with the sandbox limits above.
- RescueTime and Rize already offer time-threshold alerts on distracting activity, so the budget idea alone is not unique. The differentiation is the local-only guarantee plus the nudge ladder and custom blocks.

Sources: [Apple forums: Accessibility in sandboxed apps](https://developer.apple.com/forums/thread/749494) · [Apple forums: frontmost app events](https://developer.apple.com/forums/thread/726704) · [mado: macOS active-window monitoring notes](https://docs.rs/crate/mado/latest) · [Timing press kit](https://timingapp.com/presskit/) · [MacSparky on Timing 2](https://www.macsparky.com/blog/2017/5/timing-2-for-mac) · [RescueTime alerts](https://help.rescuetime.com/article/459-using-alerts) · [Rize Distraction Blocker](https://docs.rize.io/distraction-blocker/use-distraction-blocker) · [Timing: Mac time tracking apps (pricing)](https://timingapp.com/blog/mac-time-tracking-apps/)

## Appendix D — Reward economy (starting values, tune after dogfooding)

| Source | Coins | Limits |
|---|---|---|
| Focused time | 1 per 10 productive minutes | Stops at 8 productive hours a day (48 coins) |
| Focus stretch | +5 per uninterrupted 45+ minute stretch | Max 3 a day |
| Under budget | +10 | Distracting time in scope within budget **and** at least 60 productive minutes |
| Rewarded block | +5 per completed block of 30+ minutes (Gym, Walk, Lunch templates carry the flag) | Max 2 a day |
| Daily quest | +10 easy, +20 harder | 3 quests a day |
| Weekly chest | Free, cosmetics only | One a week; tier by Balanced days |
| **Daily total cap** | 100 | Across all sources |

Typical income: about 40–70 coins on a normal day, 300–400 a week.

Suggested prices: small accessories 60–120 (one to two days), outfits 200–400, backdrops 300–500, capsule and ribbon skins or icon variants 600–800 (about two weeks).

Journey: 1 productive hour = 1 distance unit (8 a day at most), a chest every 10 hours, a region every 40 hours. At about 3 productive hours a day, a region takes roughly two weeks. These are planning assumptions to check against real data.

Quest templates are sized to the user's 14-day median (never above it by more than 10%). All values live in one local configuration file so they can be changed without code changes.

## Appendix E — Today plan rules (starting values, tune after dogfooding)

**Which events count as busy**

| Event | Busy? |
|---|---|
| Marked Busy, not declined, timed | Yes |
| Tentative | Yes (setting: "Treat tentative as busy", default on) |
| Marked Free, or declined | No |
| All-day | No, unless the user marks that calendar's all-day events as busy |
| Overlapping events | Merged into one busy stretch |

**Focus window detection**

1. Take work hours for today (from the budget scope settings) and subtract busy stretches.
2. Add a 5-minute buffer before and after each busy stretch.
3. Keep gaps of 45 minutes or more.
4. Split a gap longer than 3 hours into windows of at most 3 hours.
5. Show at most 3 suggestions, longest first. Accepted windows stay.
6. Recalculate when events change. An accepted window that a new event cuts into is shortened, and the user sees "Window now 10:05 to 10:35".

**Protected focus time**

`protected = productive seconds inside accepted windows ÷ elapsed seconds of accepted windows`. Distracting and Neutral time inside a window lowers it. Meeting time inside a window cannot happen (windows exclude meetings).

**Meeting-aware budget (W11, optional)**

`budgetToday = max(50% × baseBudget, baseBudget × freeMinutes ÷ workMinutes)`, rounded to 5 minutes.
Example: base 60 minutes, work hours 8 h, meetings 5 h → free 3 h → 60 × 3 ÷ 8 = 22.5, floor 30, so the budget today is 30 minutes.

**Meeting detection:** an event is a Meeting if it has at least one other attendee, or a Zoom, Meet or Teams link. Everything else is a plain busy event and only matters if a keyword rule (W4) matches it.

**Reminders suggestions:** overdue first, then due today, then flagged. Up to 5 shown. Lists the user did not choose are never read.
