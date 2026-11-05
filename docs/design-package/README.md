# Focus Budget for macOS: project package

Package date: 5 Nov 2026. A menu-bar app that tracks where your Mac time goes, gives you a daily budget for non-productive time, nudges you when you drift, and keeps everything on your Mac.

## Contents

| Folder | What is inside |
|---|---|
| `01-spec/` | `focus-budget-macos-spec.md` (v0.5): features, rules, UX, data model, privacy, distribution and business model, roadmap, risks, open questions, appendices |
| `02-architecture/` | `ARCHITECTURE.md`: modules, data flow, concurrency, SQLite schema, algorithms, permissions, build variants, testing, repository layout, week-0 spike checklist |
| `03-ui/` | `ui-design-guidelines.md` (v0.5): Liquid Glass rules, craft rules, colour, type, charts, screens, localisation, accessibility |
| `03-ui/design-tokens/` | `design-tokens.json`, `tokens.css`, `DesignTokens.swift`, `palette.html` (swatches with contrast ratios) |
| `03-ui/design-canvas/` | Source files of the 8-screen UI canvas, with a README |
| `04-research/` | The first feasibility study and spec (macOS and iOS, 28 Oct), kept for the competitor survey and the iOS findings |

## Where the product stands

- Scope is macOS only. The iOS parts of the first study are out of scope now.
- Layers: the core tracker and budget, an optional playful layer (companion, coins, journey), and an optional Today plan (Calendar and Reminders).
- Business model: free core, 14-day trial of Pro, then a one-time in-app purchase. First release on the Mac App Store, a direct build later.

## Open decisions (spec section 14)

Minimum macOS (14 or 13), one-time or subscription, price, store-first versus direct, default nudge level, window-title rules, name availability, playful layer timing, companion character, challenge a friend, paid cosmetic packs, Today plan timing, mark-done permission, meeting-aware budget, meeting definition, which feature to lock.

## Known gaps and cautions

- The palette passed the validator except one warning: aqua on white is 2.82:1, so Offline always needs a text label and a table view.
- A recomputed contrast check gives the exceeded red as 4.80:1 on white and 3.47:1 on #1E1E1E. The guidelines quote 4.68 and 3.62 from the reference status palette. Re-check on your final surfaces.
- The dark-mode heatmap ramp is not defined yet.
- Nothing in the canvas has been checked in a browser by me. Platform details (entitlements, EventKit behaviour, sandbox limits for browser host reading) are marked "verify" and need the week-0 spike.
- Prices, coin values and thresholds are starting values to tune with real use.
