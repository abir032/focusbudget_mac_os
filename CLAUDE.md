# Focus Budget

A macOS 26 menu-bar app (Swift package, SwiftUI and AppKit, no third-party code). It measures where Mac time goes and keeps everything on the Mac.

## Layout

- `Sources/FBCore`: pure logic. No UI and no I/O. Put rules here so they can be tested.
- `Sources/FBStore`: SQLite.
- `Sources/FocusBudget`: the app. `Design/` has tokens, chart marks, controls, the living scene and the character drawing, `Views/` the screens, `Model/` the `AppModel`, `Services/` the system adapters.
- `docs/Focus-Budget-Package`: the current spec, UI guidelines, canvas and character sources, version 0.12. Not in git. `docs/design-package` is the old version 0.5. `docs/plans`: plans for later versions.

## Commands

- Build the app: `scripts/build-app.sh`
- Unit tests: `swift build --build-tests && swift test --skip-build --parallel`
- Everything to run before calling work done: the `verify` skill in `.claude/skills/verify`

## Rules

- Window titles, calendar titles and reminder titles are never stored. The app makes no network calls of its own.
- Rewards come only from real work and healthy habits, and buy only cosmetics.
- The living scene never takes statistics as input. It is not a reward and not a sign of how the day went. Its motion rules are in `SceneMotion` and its timings in `SceneTiming`.
- Categories are told apart by fill (`fillCategory` in `Marks.swift`), never by hue. The live colour marks one live or chosen thing per view and never means good or bad.
- The character reacts to how it is treated and to what the app does, never to how much was worked. Its words are fixed in `CrewLines` and `CrewVoice`.
- Being on screen (`PresencePolicy`) and speaking (`CrewDirector`) are two decisions. Limits on reminders never hide the character.
- Moving around by itself (`RoamEngine`): keeps still while someone types, in meetings and when saving power, and says nothing in a focus session. Lines nobody asked for are about itself or the place. It is free.
- Typed commands: text becomes a `Command` in `CommandParser`, and only `AppModel.carryOut` runs it and returns the undo. The typed text is never stored or logged; tasks typed this way live in memory (`ownTasks`).
- Every reminder goes through `AppModel.send` and `CrewDirector`, so it arrives exactly once: in person, as a card or as a notification.
- Only counts of messages are stored, for 14 days. Window frames are read to find a place to stand, never window titles.
- `--demo` must never open the real database.

## Keep up to date

- Every change a user or developer would notice gets a line in `CHANGELOG.md` under "Unreleased", in the same change.
- When a plan step is finished, update its state in `docs/plans`.
- When a command, folder or rule here changes, update this file.

## Known issues

- The bin does not count as a place to drop the character: finding it needs the Accessibility permission, which the app does not ask for.
- The desktop character cannot be reached with the keyboard, only through VoiceOver. A key window there would take over what the user is typing.
