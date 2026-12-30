---
name: verify
description: Build and check Focus Budget before calling a change done. Use after changing Swift code, resources or the build script.
---

1. Unit tests: `swift build --build-tests && swift test --skip-build --parallel`
2. App bundle: `scripts/build-app.sh`
3. Model checks: `"build/Focus Budget.app/Contents/MacOS/FocusBudget" --selftest`. Compare failures with "Known issues" in `CLAUDE.md`.
4. Screens: run the same binary with `--demo --snapshot=<temp dir> --only=<screen>` and look at the PNG files. Glass shows plain in snapshots. Demos have their own folder, so several `--only` groups can run at once: `dashboard`, `settings`, `onboarding`, `popover,start-block,break,away,reminders`, `gestures,feelings`. `desk` puts the character on the real desktop for about 15 seconds and prints its cost. After a layout change, also run `--only=dashboard` with `--width=780` and `--width=900`; nothing may be cut off. `play` clicks, carries, shakes and drops the character and photographs each step. `cost` measures the popover and the guided break; it needs the display on. `real` opens the app's own dashboard and Settings windows instead of stand-ins; use it for anything about title bars. Keep the menu bar window closed during that run. `layers` compares the moving character with the plain drawing; more than about 1% difference means a part is wrong.
5. Scene changes only: run it with `--scene-frames=<temp dir>`, look at the PNG files, and compare the printed cost with `docs/plans/0.11-living-place.md`.
6. Add a line to `CHANGELOG.md`.

Steps 3 to 5 need step 2 first and can then run at the same time. Report any step that was skipped.

`--demo --snapshot=<dir> --only=rests` checks that a movement in the activity corner plays twice, rests and plays again (about 30 seconds). `--only=shop,sheet` renders the shop's day strips and icons and the export and idle app sheets.

`--demo --snapshot=<dir> --only=commands` types to the character on the real desktop, takes commands back and tucks it away (about 30 seconds). It takes the keyboard for a moment, so run it alone: beside other demos "takes the keyboard" can be false.

`--demo --snapshot=<dir> --only=moves` lets the character walk, jump, sit and type on the real desktop (about 70 seconds). Every step must end on "a window" or "the bottom", never on "NOTHING". Leave the windows alone meanwhile.

`--demo --snapshot=<dir> --only=permission` checks that the window comes back after a permission dialog (about 6 seconds). Run it alone: it puts the app behind it in front for a moment, which needs an open window. It asks for no real permission.
