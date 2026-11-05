# Focus Budget — UI Design Guidelines (macOS 26 · Liquid Glass)

Version 0.5 (adds section 9.9, Trial and Pro; 0.4 added section 9.8, Plan screen; 0.3 added section 1B, Playful layer) · 4 Nov 2026 · Companion to `focus-budget-macos-spec.md`
Audience: designer + developer. Platform: macOS 26 "Tahoe" and later, SwiftUI first, AppKit where needed.

> **Rule zero:** use the system. Standard SwiftUI/AppKit controls adopt Liquid Glass automatically when built with the current SDK. Every custom pixel we add must earn its place. If a system component does the job, we use it.

---

## 1. Design principles

| # | Principle | What it means here |
|---|---|---|
| 1 | **Native first** | Looks and behaves like an Apple app: system controls, SF Symbols, system fonts, standard window chrome, standard shortcuts. |
| 2 | **Content is the hero** | Charts and numbers are the content. Glass is for navigation and controls floating above them, never the chart itself. |
| 3 | **Calm by default** | A productivity tool must not be a distraction. Quiet colour, little motion, no flashing, no guilt-trip language. |
| 4 | **One glance, then depth** | Menu bar = 1-second answer. Popover = 5-second answer. Dashboard = full exploration. |
| 5 | **Honest data** | Axes start where they should, units are visible, "not enough data" is shown instead of fake precision. |
| 6 | **Never colour alone** | Every status or category also has a label, icon or pattern. |
| 7 | **Accessible and international from day one** | Dark/Light, Increase Contrast, Reduce Transparency, Reduce Motion, VoiceOver, Dynamic text sizing where available, RTL, and localisation are acceptance criteria, not polish. |
| 8 | **Designed, not generated** | One signature element (the capsule), structure from type and spacing instead of cards, no decorative effects, real-world copy and data. See section 1A. |

---

## 1A. Craft: it must look designed, not generated

This app has to look like a person with taste designed it for the Mac. The system gives us the native base. Everything we add on top is where generated-looking design creeps in, so this section sets the rules.

### 1A.1 One memorable element, everything else quiet

The signature of the app is **a capsule**: a horizontal pill that represents time.

- **Menu bar:** the *budget capsule*, a thin pill that drains as the distraction budget is used.
- **Dashboard:** the *day ribbon*, one continuous strip from the start of the day to now. Segment lengths are real time (productive, distracting, offline). Gaps are visible: away, paused, asleep.
- **App icon:** the same capsule, about two-thirds filled.

One shape, three scales, each doing real work. Nothing else in the UI gets a custom treatment. Controls, lists, tables and settings stay plainly system.

### 1A.2 Structure comes from type, alignment and spacing, not boxes

| Do | Don't |
|---|---|
| Group with whitespace and a thin separator | Wrap every group in a rounded card |
| Use a plain list or `Table` for rows of data | Show the same data as a row of identical stat tiles |
| Show the score as a large number in plain type with one line of context ("up 6 from yesterday") | Add a ring, glow or gradient behind the number |
| Left-align text and align to one baseline grid | Centre everything |
| Use a card only for a self-contained object (nudge card, a block you can start) | Give every section a card with the same radius and shadow |
| Let radii follow hierarchy (concentric: inner = outer minus inset) | Use one corner radius on everything |
| Rely on system glass for depth | Add soft grey drop shadows, glows or gradient washes |

Spacing has rhythm: tighter inside a group (4 to 8 pt), looser between groups (24 pt or more). Equal spacing everywhere is a tell.

### 1A.3 Patterns we do not use

These are the marks most often seen on machine-made interfaces. None of them appears anywhere in the app.

- Small ALL-CAPS labels above headings or sections.
- Gradient text, gradient backgrounds, glow, sparkle icons, emoji as icons.
- Identical rounded cards in a grid, all with the same soft shadow.
- Meta strings joined with middle dots ("Today · 4h · 75") or labels built as "WORD: fragment" with dashes.
- An arrow appended to buttons and links ("View report →").
- Numbered markers (01, 02, 03) where the content is not a sequence. Onboarding steps are a real sequence, so numbering is allowed there only.
- Monospace type for small labels. We use SF Pro with tabular figures instead.
- One word of a headline emphasised in colour or italics.
- Fade-and-slide entrance on every section, hover lift on every card.
- Rainbow or multi-colour decoration. Colour is reserved for the data colours (section 5.3) and the accent.

### 1A.4 Typography does the work

- SF Pro only, with a clear scale (section 4). Hierarchy comes from size and weight contrast, not from colour.
- Optical alignment: numbers right-aligned in tables with tabular figures; unit suffixes ("m", "h") set one size smaller and secondary colour beside the number.
- Line length for insight text stays under 80 characters.
- Sentence case everywhere. Headings are short nouns ("Top apps"), not slogans.

### 1A.5 Motion answers the user, it does not perform

- Allowed: motion that responds to an action (range change, selecting a bar, starting a block, a nudge appearing).
- Not allowed: staggered load animations, looping or pulsing elements, ambient movement. The capsule updates in place; it does not animate on its own.

### 1A.6 Copy is design too

- Write for the person using the Mac. Name things as they would ("distraction budget", "block"), not by how the system works.
- Buttons say what happens ("Back to work", "Start block"). The same action keeps the same name in the button, the confirmation and the history ("Block started").
- Empty states point to the next action ("Use your Mac for a bit, then check back"). Errors say what happened and how to fix it. They do not apologise and are never vague.
- No marketing voice inside the product: no "Unlock your potential", no "supercharge", no exclamation marks.
- Mockups and prototypes use real, awkward data: a 40-character app name, a day with 11 minutes of data, a day over budget, a day tracked while the Mac was asleep. No lorem ipsum, no round numbers.

### 1A.7 How the work gets made

1. A designer builds the screens by hand in Figma on top of Apple's macOS 26 design resources. They do not paste generated mockups into the library.
2. Design reviews happen against real tracked data from the team's own Macs (a week of dogfooding), not invented numbers.
3. Reference apps to study and match for feel: Apple's Clock, Weather, Health, Activity and Screen Time on Mac. If a screen looks less native than those, it is wrong.
4. Each screen gets a subtraction pass before sign-off: remove one decoration, one border, one colour. If nothing is missed, leave it out.
5. Blind check: show the screens, unlabelled, next to two native Apple apps and two well-regarded indie Mac apps to three people who design for a living. If they flag it as generic or generated, it goes back for another round.

### 1A.8 Review test

A screen fails review if any answer is yes:

- Could this screen belong to any productivity app with the name swapped?
- Is there a card, shadow, gradient or label that no user need requires?
- Is any text smaller or lower contrast than the system would use?
- Does a native Apple app solve the same problem with a simpler pattern?

---

## 1B. Playful layer: visual rules

The optional companion, coins and journey (spec section 5.8) add personality. They follow the same craft rules as the rest of the app and never compete with the data.

| Topic | Rule |
|---|---|
| Where it lives | Popover strip, Journey tab and the weekly recap card only. Never in the menu bar, toolbars, charts or nudges |
| Hierarchy | In the popover the companion is smaller than the Focus Score. Data stays first |
| Art | Hand-illustrated by a person, one consistent style. One companion character and about 40 items at launch. Original work, nothing that resembles another app's character |
| Colour | Illustration has its own palette. It must not use the three data colours (blue, orange, aqua) as large flat fills next to charts, so colour keeps its meaning. Capsule and ribbon skins keep the data colours and the contrast rules in section 5.3 |
| Native feel | The Journey tab uses the standard sidebar, `Table`/`List`, system buttons and glass toolbar. Only the map and companion are illustration. No custom panels, no frames with glow |
| Companion states | Calm, focused, proud, sleepy and "joins your block". No sad, angry or crying state. Every state has a text description for VoiceOver |
| Motion | Static by default. The only celebratory motion is the chest opening (1 to 2 seconds, skippable). No confetti elsewhere, no idle bouncing, and Reduce Motion replaces it with a fade |
| Counters | Coin counts are plain numbers in tabular figures. No pulsing badges, no red dots on tabs |
| Copy | Warm and plain: "Chest ready", "You reached a new region". No exclamation marks, no guilt, no countdown language |
| Quiet by default | No sounds or notifications until the user turns them on |
| Settings | One toggle for the whole layer and a separate "Reduce playful UI" option. Both are in Settings and in onboarding |
| Localisation | Item names, quest text and companion descriptions all go through the String Catalog. No text inside artwork |

Journey tab layout, in words: a sidebar item, then a wide illustrated map across the top with the companion on its tile, a plain list for the next chest and quests below, and the wardrobe as a standard grid with a coin balance in the toolbar. No cards, no gradients.

---

## 2. Liquid Glass: where to use it, where not

Liquid Glass lets content scroll and peek through controls while keeping them legible. Apple's HIG says not to use it in the content layer, and recommends vibrant system colours on top of materials.

### 2.1 Layer model

```
┌─────────────────────────────────────────────┐
│ Layer 3  Floating controls  → GLASS          │  toolbar, segmented range picker, nudge card, popover chrome
├─────────────────────────────────────────────┤
│ Layer 2  Navigation         → GLASS (system) │  sidebar, window toolbar, sheets
├─────────────────────────────────────────────┤
│ Layer 1  Content            → NO GLASS       │  charts, tables, lists, totals (use opaque/standard fills)
└─────────────────────────────────────────────┘
```

### 2.2 Do

- Let the system style: `NavigationSplitView` sidebar, toolbars, sheets, menus, alerts, `Picker`, `Toggle`, `Slider`.
- Use `.buttonStyle(.glass)` for secondary actions and `.buttonStyle(.glassProminent)` for the single primary action in a view.
- For custom floating surfaces (nudge card, floating "Start block" button) use `.glassEffect()` and wrap neighbours in **one** `GlassEffectContainer` so they blend and render efficiently.
- Group toolbar items into glass groups with `ToolbarSpacer` rather than painting custom bar backgrounds.
- Use `.scrollEdgeEffectStyle(.hard, for: .top)` on dense data lists (the hard style suits dense macOS UI); `.soft` on airy views.
- Use `backgroundExtensionEffect()` only for a hero element that should bleed under the sidebar (not needed in v1; we use no decorative gradients, see section 1A.3). Add overlays *after* the modifier so text doesn't extend under the sidebar.
- Tint glass only to emphasise the primary action.
- Gate with availability and always supply a fallback for pre-26 only if we decide to support macOS 14/15 (see §14). If minimum OS is 26, no fallback needed.

### 2.3 Don't

| Don't | Why |
|---|---|
| Put glass on charts, tables, lists, totals | Content layer must stay opaque and legible |
| Stack glass on glass | Elements sitting on glass use fills and vibrancy, not another glass layer |
| Mix Regular and Clear glass in one group | Inconsistent look |
| Add custom toolbar/sidebar backgrounds | Interferes with the system effect, remove `toolbarBackground` overrides |
| Use sharp corners or fixed radii that fight the window | Use concentric/continuous corner shapes |
| Put full-colour imagery under glass text | Legibility drops |
| Use `.interactive()` on non-interactive glass | Reserve for tappable controls |

### 2.4 Glass fallbacks (accessibility)

When **Reduce Transparency** or **Increase Contrast** is on, the system makes glass more opaque. Our custom glass surfaces inherit this automatically if built with the system API. Test every screen in both settings. **Reduce Motion** removes elastic/morph animations, so no feature may depend on a morph to be understood.

---

## 3. Layout and window architecture

### 3.1 Surfaces

| Surface | Component | Size | Notes |
|---|---|---|---|
| Menu bar item | `MenuBarExtra` | 22 pt tall icon (+ optional text) | Template-style monochrome glyph + state tint (see §5.4) |
| Popover | `MenuBarExtra` `.window` style | 320 × ~420 pt, max 480 | Quick glance + controls. Not scrollable if possible |
| Dashboard | `NavigationSplitView` in a `Window` | Min 900 × 600; default 1080 × 720 | Sidebar + detail (+ optional inspector) |
| Nudge card | Borderless `NSPanel`, non-activating | 320 × 96 pt | Top-right under menu bar, glass, never takes keyboard focus |
| Reminder card (100% budget) | Same panel, taller | 360 × 160 pt | Action buttons: Back to work, 5 more min, I'm working |
| Onboarding | Sheet / dedicated window | 560 × 480 | Step-by-step, one decision per page |
| Settings | Standard `Settings` scene (⌘,) | Tabbed, system style | Don't invent a custom preferences window |
| Widgets | WidgetKit | systemSmall / systemMedium | Phase P2 |

### 3.2 Dashboard structure

```
┌────────────┬────────────────────────────────────────────────────┐
│  Sidebar   │  Toolbar:  ‹ ›  [Day | Week | Month]  ⟨date range⟩  ⌕  ⓘ │  ← glass
│ (glass)    ├────────────────────────────────────────────────────┤
│            │  Score · Budget capsule · Day ribbon (signature)   │  ← content
│ • Today    │                                                    │
│ • Week     │  Main chart (timeline / stacked bars / heatmap)    │
│ • Month    │                                                    │
│ ───────    │  Top apps & sites (table)       Insights (text)    │
│ • Apps     │                                                    │
│ • Blocks   │                                                    │
└────────────┴────────────────────────────────────────────────────┘
```

- Sidebar uses the system `List(.sidebar)`; icons are SF Symbols (monochrome, accent-tinted when selected). **Plan** appears only when Calendar or Reminders is connected, between Today and Week. **Journey** appears only when the playful layer is on.
- Toolbar holds the date navigator and the Day/Week/Month segmented control. Items are grouped in separate glass capsules.
- An optional inspector (`.inspector`) on the right shows details of the selected bar/day.

### 3.3 Spacing, grid and shape

| Token | Value | Use |
|---|---|---|
| Grid unit | 4 pt | All spacing is a multiple of 4 |
| `space-xs / s / m / l / xl` | 4 / 8 / 12 / 16 / 24 pt | Inner gaps → section gaps |
| Window content margin | 24 pt (16 pt in popover) | |
| Card padding | 16 pt | |
| Corner radius | **Concentric**: child radius = parent radius − inset | Use `.rect(cornerRadius:)`/`ConcentricRectangle` style shapes; continuous curves |
| Card radius | 16 pt (content cards) | Sheets/panels follow system |
| Minimum hit target | 28 × 28 pt on macOS (44 pt in widgets/touch-like contexts) | Controls from the system already comply |
| Min text size | 11 pt (caption); body 13 pt | macOS standard sizes |

Rules:
- Align to the system's safe areas; don't hard-code toolbar heights.
- Use `Grid`, `LabeledContent`, `Form` with `.formStyle(.grouped)` for settings.
- Resizing: content reflows; charts keep ≥ 480 pt width, then switch to compact mode (§8.6).

---

## 4. Typography

Use **SF Pro** (system font) via text styles. Don't ship custom fonts. Numbers use **SF Pro with tabular digits** so columns don't jitter.

| Role | SwiftUI style | macOS size | Weight | Notes |
|---|---|---|---|---|
| Hero number (Focus Score) | custom `.system(size: 56, weight: .semibold)` | 56 pt | Semibold | `.monospacedDigit()` |
| Large title | `.largeTitle` | 26 pt | Regular/Semibold | Dashboard page titles only |
| Title 2 | `.title2` | 17 pt | Semibold | Card titles |
| Headline | `.headline` | 13 pt | Semibold | Row titles |
| Body | `.body` | 13 pt | Regular | Default |
| Callout / Subheadline | `.callout`/`.subheadline` | 12 pt | Regular | Secondary info |
| Caption | `.caption` | 10–11 pt | Regular | Chart axis labels (not below 11 pt where possible) |

- Always `.monospacedDigit()` on durations, scores, percentages and axis labels.
- Use system text colours: `.primary`, `.secondary`, `.tertiary`/`.quaternary` only for non-essential text. Never colour text with a data series colour.
- Support user text size and Bold Text where the platform allows; don't clip.

### Duration and number formatting

| Value | Format | Example |
|---|---|---|
| Under 1 min | `45s` (rarely shown) | |
| Under 1 h | `32m` | |
| 1 h or more | `2h 05m` (short) or `2 hr 5 min` (long, VoiceOver and wide layouts) | |
| Percent | `75%` | |
| Score | integer 0–100 | `75` |

Use `Duration.formatted(.units(...))` / `FormatStyle` so each locale gets the right units, never hand-built strings.

---

## 5. Colour

### 5.1 System colours and accent

- Use **semantic system colours** for everything except data marks: `Color.primary`, `.secondary`, `Color(nsColor: .windowBackgroundColor)`, `.controlBackgroundColor`, `.separatorColor`.
- **Accent colour:** the app uses `Color.accentColor` for selection, the primary button, toggles, focus rings and links. Default = **Multicolor/system accent**, so it follows the user's System Settings choice.
- **In-app accent picker** (Settings → Appearance): `System (default)`, plus 8 presets — Blue, Purple, Pink, Red, Orange, Yellow, Green, Graphite. Implemented by setting `.tint()` at the root and an `AccentColor` asset with "Any / Dark" variants.

**Hard rule: accent never encodes data.** Chart colours are fixed (§5.3). If a user picks a blue accent, the "Productive" series stays the same blue-family data colour and remains distinguishable because it appears only inside plots with a legend; selection highlights use a ring/outline, not a fill.

### 5.2 Appearance modes

| Setting | Behaviour |
|---|---|
| Appearance | **System (default)**, Light, Dark. Stored in app settings; applied with `.preferredColorScheme` |
| Auto switch | Follows macOS Auto appearance (day/night) with no restart |
| Increase Contrast | Use `@Environment(\.colorSchemeContrast)`: stronger borders, remove subtle tints |
| Reduce Transparency | System handles glass; our custom fills must not depend on blur for contrast |

All colours are defined in the asset catalog with **Any / Dark** variants and (where needed) **High Contrast** variants. No hard-coded hex in views.

### 5.3 Data colours (validated)

These are **fixed per entity**, never reordered or cycled. Three data hues + a neutral keep every chart readable for colour-vision deficiency.

| Category | Meaning | Light | Dark | Icon (never colour-only) |
|---|---|---|---|---|
| **Productive** | Work / focus | `#2A78D6` (blue) | `#3987E5` | `checkmark.circle` |
| **Distracting** | Budgeted waste | `#EB6834` (orange) | `#D95926` | `exclamationmark.triangle` |
| **Offline** | Custom blocks, away | `#1BAF7A` (aqua) | `#199E70` | `figure.walk` / block icon |
| **Neutral** | Neither (recessive) | `secondaryLabelColor` @ 35% (≈ gray) | same token | `minus.circle` |

Validation results (computed with the data-viz palette validator, all-pairs mode, on the actual chart surfaces **#FFFFFF light / #1E1E1E dark**):

| Check | Light | Dark |
|---|---|---|
| Lightness band | pass | pass |
| Chroma floor | pass | pass |
| Colour-vision-deficiency separation (worst pair) | pass, ΔE 9.2 | pass, ΔE 9.4 |
| Normal-vision separation (worst pair) | pass, ΔE 24.0 | pass, ΔE 20.9 |
| Contrast vs surface ≥ 3:1 | **warn: aqua 2.82:1** | pass |

**Consequences of the one warning:** Offline (aqua) on a light surface is 2.82:1, so in light mode every chart that shows Offline **must** have a visible direct label or legend plus a table view. We always ship both, so this is satisfied by default.

Why blue/orange and not green/red: red–green is the most common colour-blindness confusion. Blue vs orange stays distinguishable. We deliberately do not use red/green for productive/distracting. Red is reserved for the **budget exceeded** state (see 5.4) and always comes with an icon and text.

The **Neutral** category is deliberately low-key gray so it recedes behind the three meaningful colours. It is not part of the three-hue check because it carries no emphasis.

### 5.4 State and status colours

| State | Colour | Where | Always with |
|---|---|---|---|
| Healthy (budget < 80%) | Productive blue tint or primary | Menu-bar capsule, budget capsule | Text "32m left" |
| Warning (80–99%) | Amber `#FAB219` (light fill with dark text) | Budget capsule segment, banner | ⚠︎ icon + text |
| Exceeded (≥ 100%) | Red `#D03B3B` in both modes (4.68:1 on light, 3.62:1 on dark, from the reference status palette) | Budget capsule, reminder card | ▲ icon + "Over by 12m" |
| Paused | Gray | Menu-bar glyph | ⏸ icon |
| In block (offline) | Aqua | Menu-bar glyph | Block icon + name |

Status colours are reserved: never reuse them as chart series.

### 5.5 Sequential and diverging scales

| Use | Scale |
|---|---|
| Month heatmap (Focus Score 0–100) | One-hue **blue** ramp, light → dark, `#CDE2FB` → `#0D366B` (light mode); dark mode uses its own stepped ramp, validated on `#1E1E1E`. Missing/no data = hatched gray, not the lightest blue |
| Compare-to-previous (delta) | Diverging blue ↔ orange with neutral gray midpoint. Never a hue at zero |

Never use rainbow scales.

### 5.6 Colour tokens (naming)

```
color.surface.window, color.surface.card, color.text.primary|secondary|tertiary,
color.accent (system/user), color.data.productive|distracting|offline|neutral,
color.status.warning|exceeded|paused, color.chart.grid, color.chart.axis
```

---

## 6. Iconography and imagery

- **SF Symbols** (current version), rendering mode **hierarchical** by default; **palette** for category chips. One weight per surface (regular for toolbars/sidebars).
- Don't fake glass or add custom drop shadows to icons.
- **App icon:** built with Icon Composer as a layered icon (foreground glyph + background) so it gets Liquid Glass lighting and Light/Dark/Tinted/Clear variants. Keep the glyph simple: the budget capsule (section 1A.1), a horizontal pill about two-thirds filled.
- **Menu-bar glyph:** a small horizontal capsule that drains as the budget is used. Monochrome template image so it follows the menu bar tint, plus a small state badge. Optional text mode ("32m").
- No stock photography. Illustrations in empty states are SF Symbols on a soft fill, not custom artwork.

---

## 7. Motion

| Where | Motion | Duration / curve | Reduce Motion |
|---|---|---|---|
| Chart transitions (range change) | Marks morph/fade | 250 ms, ease-in-out | Instant swap |
| Budget capsule fill (when the user changes the budget) | Width animates | 300 ms | Instant |
| Nudge card appear | Fade + 8 pt slide | 200 ms | Fade only |
| Glass morph (e.g., Start Block → active pill) | System glass morph via `glassEffectID` | system default | System disables elastic effects |
| Day ribbon on range change | Segments resize to the new range | 250 ms, ease-in-out | Instant |

Rules: nothing loops; nothing blinks; no attention-grabbing pulses. Haptics: none on Mac (trackpad haptics only for system controls).

---

## 8. Data visualisation

### 8.1 Principles

1. **Pick the chart by the job.** Magnitude → bars. Change over time → line/area or timeline. Parts of a day → stacked bars. Daily pattern over a month → calendar heatmap. A single headline value → a big number in plain type, not a chart.
2. **One axis.** Never dual-axis charts.
3. **Colour follows the entity.** Productive is always blue, Distracting always orange, Offline always aqua, in every chart, filtered or not.
4. **Thin marks, quiet chrome.** Light gridlines, no chart borders, axis labels in secondary text colour.
5. **Show the number that matters.** Direct-label the big value; never a label on every bar.
6. **Zero baseline** for all bar and area charts.
7. **Text uses text colours,** not series colours. A small coloured mark carries identity.
8. Use **Swift Charts** (system) so we get native rendering, VoiceOver audio graphs and system dark mode for free.

### 8.2 Chart catalogue

| Screen | Chart | Marks | Notes |
|---|---|---|---|
| Today hero | **Focus Score** | Large number in plain type, no ring | 0–100 with `monospacedDigit` and one line of context ("up 6 from yesterday"). With too little data it shows "—" and "Not enough data yet" |
| Today hero | **Budget capsule** | Capsule, same shape as the menu-bar glyph | Filled portion = used; tick at 80%; turns amber/red per §5.4 with icon + text |
| Today | **Day ribbon** (signature) | One continuous horizontal strip, segment length = real time | Segments: productive, distracting, offline, neutral. Away, paused and asleep periods show as visible gaps. An hourly stacked-bar view is available beside it as a toggle |
| Week | **Daily stacked bars** | 7 bars | Productive bottom, distracting above; budget line as a dashed rule; today highlighted |
| Week | **Score trend** | Line, 2 pt, round caps | Optional, below bars, same x-axis |
| Month | **Calendar heatmap** | 7 × 5–6 grid of rounded squares | One-hue ramp; cell shows day number; hover shows details |
| Apps & Sites | **Ranked horizontal bars** | Bar per app/site | App icon at left, name, value; category chip. Top 10, then "Other" |
| Focus quality | **Hour × weekday heatmap** | 24 × 7 grid | Best-hours view (P2) |
| Compare | **Delta bars** | Diverging blue ↔ orange | Zero line visible, labelled |
| Plan | **Three-lane day timeline** | Calendar lane, focus-window lane, your-day lane on one shared time axis with a "now" line | See section 9.8. Events are neutral gray, windows are outlines, only productive time inside a window is filled blue |

### 8.3 Mark specs

| Element | Spec |
|---|---|
| Bar width | 60–70% of band; max 40 pt |
| Bar ends | 4 pt rounded on the value end, flat on the baseline |
| Gap between stacked segments | 2 pt surface-coloured gap |
| Lines | 2 pt, round caps and joins |
| Points / markers | ≥ 8 pt diameter, 2 pt surface ring where marks overlap |
| Gridlines | 0.5 pt, `separatorColor` @ 50% |
| Axis labels | 11 pt, `secondary`, max ~6 ticks |
| Today / selected | 2 pt outline in the accent colour (selection ring only, never a fill) |
| Budget rule | 1.5 pt dashed, `secondary` colour, label "Budget 60m" at the right end |

### 8.4 Labelling and legends

- Two or more series → **legend always present** (top-left, horizontal) and, for up to four marks, **direct labels** at the largest values. A single series has no legend box; the title names it.
- Legend items = colour swatch + SF Symbol + text ("Productive"). Swatch is 10 pt rounded square.
- Because aqua on light is under 3:1, **Offline always has a text label** wherever it appears.
- Titles state the takeaway when possible: "You were over budget on 2 of 7 days".

### 8.5 Interaction

| Interaction | Behaviour |
|---|---|
| Hover on a mark | Tooltip (system popover style): category icon, name, duration, % of day. Crosshair on timelines |
| Click a bar/day | Selects it → inspector or day detail opens; selection ring in accent colour |
| Range change | Segmented control in toolbar; ⌘1 / ⌘2 / ⌘3 for Day/Week/Month; ←/→ move the range |
| Keyboard | Chart is focusable; arrow keys move between marks; Return selects |
| Right-click an app row | Context menu: Reclassify, Set cap, Exclude, Show only this app |
| Filter | One row of filters above the charts (category chips, search) |

Hit targets for marks are larger than the visible mark (min 24 pt tall).

### 8.6 Responsive behaviour

| Window width | Layout |
|---|---|
| ≥ 1100 pt | Score, budget capsule and totals in one row; day ribbon below; table and insights side by side |
| 900–1099 pt | Score, budget capsule and totals in one row; day ribbon below; table below; insights collapse into a section |
| < 900 pt (min 780) | Score and budget capsule stack above the totals; the ribbon switches to 12-hour grouped bars; inspector hidden |

### 8.7 Empty, loading and error states

| State | Treatment |
|---|---|
| First launch / no data | Friendly empty chart skeleton + "Use your Mac for a bit and check back" |
| Less than 10 min of data | Score shows "—" and the caption "Not enough data yet" |
| Paused all day | Gray banner "Tracking was paused 09:00–17:00" |
| Permission missing (e.g., website tracking) | Inline note on affected rows: "Limited data: browser access off" with an action button |
| Loading (large ranges) | Redacted placeholder (`.redacted(reason: .placeholder)`), never a spinner over a chart |

### 8.8 Chart accessibility

- Swift Charts builds an accessibility tree and audio graph automatically. Provide a **title, axis titles, units, and a one-sentence summary** (`.accessibilityLabel`/chart descriptor) for every chart.
- Provide a **"Show as table"** toggle on every chart, with sortable columns. This also satisfies the contrast warning for aqua.
- When **Differentiate Without Colour** is on (`accessibilityDifferentiateWithoutColor`), add pattern fills: productive = solid, distracting = diagonal lines (45°), offline = dots. Texture is never decorative and never on by default.
- Never convey state by colour only: budget states carry icon + text.
- All numbers have full spoken forms: "2 hours 5 minutes", never "2h05".

---

## 9. Key screens (wireframes)

### 9.1 Menu-bar popover

```
┌───────────────────────────────────┐
│ Focus Budget              ⚙︎      │
│                                   │
│  75          Productive Mode      │
│  Focus Score        ⬤━━━ On       │
│                                   │
│  Distraction budget               │
│  ▰▰▰▰▰▰▱▱▱▱  32m left of 60m     │
│                                   │
│  Today  4h 30m ■  1h 30m ■  2h ■ │
│                                   │
│  [ ▶ Start block ▾ ]   [ ⏸ Pause ▾ ]│
│  Open Dashboard…                  │
└───────────────────────────────────┘
```

- Primary action is the Productive Mode toggle. "Start block" is a glass button; "Open Dashboard" is a plain link-style button.
- With the Today plan on, a **Now** row sits between the budget and the totals: an empty circle outline, the task title, and "Window ends 15:55" in secondary text. No card, no colour. Hidden when there is no focus list.

### 9.2 Nudge banner and reminder card

```
Nudge (320×96, glass)                  Reminder at 100% (360×160, glass)
┌────────────────────────────────┐     ┌───────────────────────────────────┐
│ ▲ Drifting?  32 min left        │     │ ▲ Budget used up                   │
│ [Back to work] [This is work]  ✕│     │ You've used 60 of 60 minutes today │
└────────────────────────────────┘     │ [Back to work]  [5 more min]       │
                                        │ [I'm working]                      │
                                        └───────────────────────────────────┘
```

- Non-activating panel: never steals focus or interrupts typing. Auto-dismiss nudge after 8 s. Reminder stays until acted on or dismissed.
- Primary button = **Back to work** (`.glassProminent`); the rest are `.glass`.
- Respects Do Not Disturb and the user's nudge level (spec §5.3).
- With the Today plan on, the reminder card adds one line above its buttons: "Now: Draft Q4 proposal" in secondary text. The buttons do not change.
- Meeting heads-up is the same nudge with different words: "Drifting? Your Design review starts in 10 min." The same two buttons, once per event.

### 9.3 Dashboard — Today

Top: the Focus Score as a large number, the budget capsule, and a plain list of totals (productive, distracting, offline, neutral) with right-aligned durations. Below: the day ribbon. Then the Top apps and sites table, and a short list of insights written as sentences ("Most distraction happens between 14:00 and 16:00"), not cards.

### 9.4 Dashboard — Week and Month

Week: stacked daily bars, budget dashed line, score trend below, week-over-week delta chips. Month: calendar heatmap + a short summary list (average score, days under budget, best streak). Click a day opens Day detail.

### 9.5 Apps & Sites

Segmented tabs: **Productive / Distracting / Neutral / Unclassified**. Table columns: icon + name, category (editable popup), today, 7-day avg, cap. Multi-select + drag between tabs to reclassify. Search field in toolbar.

### 9.6 Blocks

List of templates with big "Start" glass buttons, a running-block pill pinned to the toolbar (glass capsule with countdown), and history below with a small timeline.

### 9.7 Onboarding

One decision per page, progress dots, a persistent "Back" and a clear primary button. First page states the privacy promise in plain words with a "How to verify" link. Never ask for a permission before explaining why.

### 9.8 Plan (Today plan, Calendar and Reminders)

Spec section 5.9. A sidebar item that exists only when Calendar or Reminders is connected. Its job is to show, on one time axis, what the day asked for and what actually happened.

```
Plan                                            Calendar: Work, Personal   Reminders: Work   Manage
Read-only. Titles are never stored.

             08   09   10   11   12   13   14   15   16   17   18   19
Calendar     ·    ▇ standup     ▇▇▇ Lunch      ▇ sync       ▇▇ Design review      ▇▇ Gym
Windows           ┌──────────┐      ╌╌╌╌╌╌╌╌╌╌╌╌┐ ┌───────────────┐
Your day     ▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰│ now 15:42

Focus list                                      Protected focus time
 ○ Draft Q4 proposal          Now  1h 41m        2h 29m of 3h 03m so far
 ○ Review Rafi's pull request      12m
 ○ Reply to vendor about licence
```

**Layout in words**

- A header row: the day in large type on the left, and on the right the connection summary with a plain "Manage" link. Under it, one line: "Read-only. Titles are never stored."
- **Three lanes** share one horizontal time axis from the start of work hours to the end of the last event, with hour ticks along the top and a thin "now" line through all three. Lane names sit in a fixed left column in secondary text.
- Below the lanes, the **Focus list** on the left and **Protected focus time** on the right, as a plain list and a number. No cards.
- One or two sentences of insight under that, written like the rest of the app: "Your Design review starts at 16:00. This window ends in 13 minutes."

**The three lanes**

| Lane | What it shows | Style |
|---|---|---|
| Calendar | Events as capsules. Meetings and other busy events | Solid neutral gray, label inside when it fits and below when it does not. Never a data colour. Events tagged by a keyword rule (Gym, Lunch) carry the block icon |
| Focus windows | Accepted windows, and suggested windows | Accepted: a 1.5 pt outline capsule in the primary text colour, with productive time inside it filled in the Productive blue. Suggested: the same capsule with a dashed outline and a small "Protect" button below it. Ignored: not shown |
| Your day | The day ribbon from section 1A.1 | Same segments and colours as Today. Gaps are visible |

Why this encoding: the three data colours keep their meaning everywhere (blue is productive time, orange distraction, aqua offline), so calendar events never use them. A window is a plan, not data, so it is an outline. The only fill is real productive time, which makes "how much of the window did I protect" readable at a glance.

**Components**

| Component | Spec |
|---|---|
| Focus list row | Empty circle outline (28 pt hit area) on the left, task title, list name and due date in secondary text, time today right-aligned. The first row carries a plain text "Now" label. Drag handle appears on hover. When mark-done is enabled the circle is a button, otherwise it is only a marker |
| Add to focus list | A `.glass` button "Add from Reminders" that opens a standard popover with up to 5 suggestions as a plain list with checkboxes |
| Connection summary | Plain text and a link. If access is off: "Calendar access is off" with a button "Open System Settings". No red, no alarm |
| Empty state | `ContentUnavailableView`: "Connect Calendar or Reminders" with one sentence and a button. Nothing is requested until the button is pressed |

**Rules**

- No icons from the calendar apps, no imitation of the Calendar or Reminders look. This is our timeline.
- Event and reminder titles are plain text from the system, shown live, truncated with a tooltip on hover. Mockups use long real-world titles ("Q4 launch readiness review with finance and legal") to test truncation.
- The lanes use `Canvas` or shapes, not images, and have a "Show as table" toggle listing every event, window and segment with start, end and length. The table is the accessible version.
- VoiceOver reads each lane as a list: "Calendar. 4 events. Team standup, 09:40 to 09:52…", and the window lane as "Focus window 09:57 to 11:57, protected, 83 percent productive".
- Reduce Motion: the now line moves in whole-minute steps with no animation.

### 9.9 Trial and Pro

Spec section 10.2. The purchase has to feel like part of a calm Mac app, not a sales page. It is quiet, honest and never near the moment of focus.

```
Sidebar footer                     Locked feature (in Settings or a screen)
┌────────────────────┐             Website tracking
│ Pro trial          │             Shows which sites you spend time on.
│ 9 days left        │             This is part of Pro. [ Try Pro free for 14 days ]
│ Unlock Pro…        │
└────────────────────┘

Licence (Settings tab)
 Focus Budget Pro      Trial, 9 days left
 [ Unlock Pro ]   Restore purchases
 One purchase, no account. Everything you recorded stays on your Mac.
```

**Where it appears**

| Place | What shows |
|---|---|
| Dashboard sidebar footer | One plain text block: "Pro trial, 9 days left" with a link "Unlock Pro". After a purchase it shows nothing. Free users who have not started a trial see nothing |
| Locked feature | The normal control, dimmed, with a small lock symbol and one sentence beneath it. A single `.glass` button: "Try Pro free for 14 days" before a trial, "Unlock Pro" after |
| Settings, Licence tab | Status, the purchase button, "Restore purchases", and one sentence about what was bought |
| Purchase sheet | The system purchase sheet from StoreKit. Our sheet before it lists what Pro includes as a plain list (no cards, no badges, no "best value") |

**Where it never appears:** the menu bar, the popover, nudges, the reminder card, notifications other than the single last-3-days one, and the Today screen. A locked feature on Today (such as the Plan item) simply is not shown until it is used.

**Rules**

- No countdown clocks, pulsing buttons, "limited time", red badges or confetti. The trial length is a plain sentence.
- Locked controls stay readable and keep their place in the layout. Nothing disappears or jumps when the trial ends.
- When the trial ends, show one sentence once in the sidebar footer: "Pro trial ended. Your data and settings are kept." Not a popup.
- The price comes from the system sheet in the user's currency. We do not hard-code a price in text.
- Copy is sentence case, no exclamation marks, no urgency: "Try Pro free for 14 days", "Unlock Pro", "Restore purchases".
- VoiceOver reads the footer as "Pro trial, 9 days left. Unlock Pro, button".

---

## 10. Components

| Component | Spec |
|---|---|
| Primary button | `.buttonStyle(.glassProminent)` + `.controlSize(.large)`; one per view |
| Secondary button | `.buttonStyle(.glass)` |
| Tertiary / link | `.buttonStyle(.plain)` or `.link` |
| Segmented control | System `Picker(.segmented)` for Day/Week/Month |
| Toggle | System switch; label on the leading side |
| Slider (budget) | System slider with numeric field and stepper; value shown as "60 min" |
| Category chip | Capsule, 24 pt tall, icon + text; fill is a 12% tint of the category colour, text uses primary colour |
| Totals list | Plain rows with no card: category mark, label, right-aligned tabular value, thin separators. A card is used only for a self-contained object such as the nudge card |
| Budget capsule | Custom `Capsule` track + fill; 10 pt tall in the dashboard, thinner in the menu bar; accessibility value "32 minutes left of 60" |
| Tooltip | System popover |
| Sheet | System sheet; glass is automatic |
| Alerts | System `alert` / `confirmationDialog`; destructive actions use a destructive role |
| Table | SwiftUI `Table` with sortable columns and row selection |
| Empty state | `ContentUnavailableView` |

---

## 11. Copywriting and tone

- Plain, kind, short. No shaming ("You wasted…" is banned; use "You spent…").
- Sentence case everywhere. Buttons start with a verb.
- Numbers first, then context: "32 min left".
- Same words as the spec: *Productive*, *Distracting*, *Neutral*, *Offline*, *Budget*, *Block*.
- Avoid exclamation marks. Never use emoji in system notifications.
- All user-visible strings come from String Catalog (see §12). No concatenated sentences.

---

## 12. Localisation and internationalisation

### 12.1 Language support

| Phase | Languages |
|---|---|
| Launch | English (source), plus 4–6 priority languages decided from market (suggest: Spanish, German, French, Japanese, Portuguese-BR, Simplified Chinese) |
| Later | Arabic and Hebrew (RTL), Korean, Italian, Dutch, Turkish, Bengali |
| Selector | **System language by default.** Settings → Language shows the macOS per-app language setting link; no in-app override unless required, because the per-app language in System Settings is the native way |

### 12.2 Implementation rules

1. Use **String Catalogs** (`Localizable.xcstrings`), with **Generated Symbols** enabled where available.
2. SwiftUI literal text is automatically localised; elsewhere use `String(localized:comment:)`, and `LocalizedStringResource` for App Intents, widgets and notifications.
3. **Never concatenate** strings. Use interpolation so translators can reorder: `"You have \(count) apps to classify"`.
4. **Plurals** go through the catalog's plural variants (CLDR categories: Arabic has six).
5. **All dates, times, durations, numbers and percentages** via `FormatStyle` / `Duration.formatted`. Never hard-code "h"/"m"/"%".
6. Respect the user's **region** for first weekday (Monday vs Sunday calendars), 12/24 h clocks and number systems.
7. Provide a **comment** for every string saying where it appears and what placeholders mean.
8. Use **pseudo-localisation** (double-length and RTL) in Xcode schemes to find truncation and layout bugs.
9. Avoid text in images. Don't embed strings in charts as images.
10. Allow **up to +40%** text growth (German, Finnish) in buttons and cards; use `.lineLimit` with `.minimumScaleFactor` only for non-critical labels, otherwise wrap.

### 12.3 RTL

- Use `.leading`/`.trailing`, never left/right.
- Mirror layouts, including the sidebar, back/forward chevrons and progress direction. **Open decision:** whether chart time axes should also mirror. Decide with native Arabic/Hebrew reviewers before shipping those languages.
- Keep numerals and units consistent with locale; test with Arabic-Indic digits.
- SF Symbols marked directional flip automatically; check custom symbols.

### 12.4 Localisation QA checklist

- [ ] Every screen reviewed in the longest language and in RTL
- [ ] No truncated buttons, tooltips or chart labels
- [ ] Plurals verified for 0, 1, 2, 5, 11, 21 in every language
- [ ] Dates and durations correct in 24 h and 12 h locales
- [ ] Notification text fits in the system banner
- [ ] Screenshots and marketing localised

---

## 13. Accessibility checklist (acceptance criteria)

| Area | Requirement |
|---|---|
| VoiceOver | Every control labelled; charts have descriptor + audio graph + table view; reading order matches visual order; custom panels (nudge card) announce on appearance |
| Keyboard | Full keyboard access; Tab order logical; every action has a shortcut or menu item; focus ring visible |
| Contrast | Text ≥ 4.5:1; data marks ≥ 3:1 (exception: aqua light, mitigated by labels + table); verify in Increase Contrast |
| Colour | No information by colour alone; Differentiate Without Colour supported |
| Motion | Reduce Motion honoured |
| Transparency | Reduce Transparency honoured; our fills never depend on blur |
| Sizing | Respect text size and Bold Text; no clipping at larger sizes |
| Voice Control / Switch Control | All controls reachable by name |
| Sound | No audio cues by default |

---

## 14. Platform support and fallbacks

- **Recommended minimum: macOS 26** if the target audience is early-adopter Mac users, because Liquid Glass APIs aren't back-deployable and the code stays simple.
- If macOS 14/15 must be supported (broader market), gate glass APIs with `#available(macOS 26, *)` and fall back to `.regularMaterial` backgrounds and `.bordered`/`.borderedProminent` buttons. Content-layer design is identical on all versions.
- Adopting the new design is automatic when built with the current SDK. Apps can temporarily opt out with the compatibility key in Info.plist, but we don't plan to use it.
- Open decision: **which minimum OS?** Pair this with the spec's open question #1 (macOS 14 vs 13). With this guideline, macOS 26 only is simplest; macOS 14+ needs the fallback layer above.

---

## 15. Implementation notes (SwiftUI)

```swift
// Primary action
Button("Back to work") { … }
    .buttonStyle(.glassProminent)

// Group of floating glass controls
GlassEffectContainer(spacing: 12) {
    HStack(spacing: 12) {
        Button("Start block", systemImage: "play.fill") { … }.buttonStyle(.glass)
        Button("Pause", systemImage: "pause.fill") { … }.buttonStyle(.glass)
    }
}

// Custom floating surface (nudge card)
NudgeCard()
    .padding(16)
    .glassEffect(.regular, in: .rect(cornerRadius: 20))

// Chart: category colour is bound to the entity, never to rank
Chart(slices) { s in
    BarMark(x: .value("Hour", s.hour), y: .value("Minutes", s.minutes))
        .foregroundStyle(by: .value("Category", s.category))
}
.chartForegroundStyleScale([
    Category.productive: Color("DataProductive"),
    Category.distracting: Color("DataDistracting"),
    Category.offline: Color("DataOffline")
])
```

- Define data colours in the asset catalog with Any/Dark (and High Contrast) variants: `DataProductive`, `DataDistracting`, `DataOffline`, `DataNeutral`.
- Wrap all sibling glass views in one `GlassEffectContainer`; apply `.glassEffect()` **after** layout and appearance modifiers.
- Remove any custom `toolbarBackground`, sidebar backgrounds and `NSVisualEffectView` wrappers inherited from older designs.

---

## 16. Design QA checklist (per screen)

- [ ] Uses system controls where one exists
- [ ] Glass only on navigation/floating controls; none on charts/tables/cards
- [ ] No glass-on-glass; siblings share a `GlassEffectContainer`
- [ ] Looks right in Light, Dark, Increase Contrast, Reduce Transparency, Reduce Motion
- [ ] Works with each accent colour (incl. Graphite) and "System" multicolour
- [ ] Chart colours match the table in §5.3; legend + labels + table view present
- [ ] Zero baseline on bars; units visible; no dual axis
- [ ] Hover tooltips and keyboard navigation work
- [ ] VoiceOver pass done; charts announce title and summary
- [ ] Strings localised; longest language and RTL checked
- [ ] Window resizes down to minimum without clipping
- [ ] Empty, loading, error and permission-missing states designed
- [ ] Passes the review test in section 1A.8 and uses none of the patterns in section 1A.3
- [ ] Mockups use real, awkward data (long names, sparse days, over-budget days)
- [ ] Today plan follows section 9.8: events never use data colours, windows are outlines, titles are shown live only, "Show as table" present
- [ ] Trial and Pro follow section 9.9: nothing in nudges, the popover or the menu bar, no urgency or countdown styling, locked controls keep their place
- [ ] Playful layer follows section 1B: confined to its three places, no sad states, no data colours as large fills, off by default for sounds and notifications

---

## 17. Deliverables for the design phase

1. Figma library built by hand on Apple's macOS 26 design resources (system components, SF Symbols, Liquid Glass materials), with Light/Dark variants. Include the budget capsule and day ribbon as documented components.
2. Colour and typography tokens exported to the asset catalog.
3. Screens: popover, nudge, reminder, dashboard (Today/Week/Month/Apps/Blocks), onboarding, settings, empty/error states.
4. Prototype of the Day/Week/Month range switch and nudge flow.
5. Accessibility annotations (reading order, labels).
6. Localisation stress test screens (German, Arabic RTL).
7. Blind review results from the process in section 1A.7.
8. Companion character sheet (five states), Journey map and the first 40 items, drawn by an illustrator, with the Journey tab and popover strip in context.
9. Plan screen with real calendar data from the team's own Macs: a crowded day, an empty day, a day with overlapping and all-day events, access off, and long titles.
10. Trial and Pro screens: sidebar footer in three states (trial running, trial ended, purchased), a locked feature row, and the Licence tab.

---

## 18. Open questions

1. Minimum macOS version: 26 only, or 14+ with glass fallback?
2. Should the in-app accent picker exist, or only follow the system accent? (System-only is more native; the picker is a nice-to-have.)
3. Which launch languages? (Pick by target market.)
4. Menu-bar default display: icon only or icon + "32m left"?
5. Should light-mode aqua be darkened (to reach 3:1) instead of relying on labels and table view? Doing so means re-validating the whole palette.
6. Should the Plan lanes show an event's calendar colour as a small dot? (Familiar, but adds colour that is not ours.)
7. Should the sidebar trial notice be hidden for users who have never started a trial, or show a small "Pro" line from day one?

---

## Sources

- [Apple HIG: Materials (Liquid Glass guidance added June 2025)](https://glama.ai/mcp/servers/@tmaasen/apple-dev-mcp/blob/b82f0efe2115dc4539c83a2374a714a84aeb350a/content/universal/materials.md)
- [Apple HIG: Charting data](https://developer.apple.com/design/human-interface-guidelines/charting-data.md)
- [Apple: Representing chart data as an audio graph](https://developer.apple.com/documentation/accessibility/representing-chart-data-as-an-audio-graph.md)
- [WWDC25 notes: Build a SwiftUI app with the new design](https://wwdcnotes.com/documentation/wwdc25-323-build-a-swiftui-app-with-the-new-design/)
- [Liquid Glass in Swift: best practices (DEV)](https://dev.to/diskcleankit/liquid-glass-in-swift-official-best-practices-for-ios-26-macos-tahoe-1coo)
- [SwiftUI Liquid Glass API summary (tessl)](https://tessl.io/registry/dpearson2699/swift-ios-skills/3.9.0/files/skills/swiftui-liquid-glass/references/liquid-glass.md)
- [Liquid Glass API reference incl. scroll edge and background extension](https://tessl.io/registry/skills/github/freekmurze/dotfiles/liquid-glass)
- [Making charts accessible with Swift Charts](https://createwithswift.com/making-charts-accessible-with-swift-charts)
- [iOS/macOS localization with String Catalogs, plurals, RTL](https://claudeskills.info/skill/ios-localization/)
- [Localization workflow with String Catalogs](https://playbooks.com/skills/johnrogers/claude-swift-engineering/localization)

Note: Apple's own HIG pages for macOS 26 should be re-checked before implementation. API names above come from developer documentation summaries and community references gathered 4 Nov 2026, and some details (exact glass variants, new toolbar APIs) may change in later SDK releases.
