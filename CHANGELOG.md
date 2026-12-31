# Changelog

Newest first. Version numbers follow the design package.

## Unreleased: 0.11, the place is alive

### Added

- **The Crew.** Mina, Arif, Noor and Jo, or one you make yourself. The character walks onto the desktop to tell you something, waits for an answer and leaves. It can also perch, or roam while Productive Mode is off (Pro). Click, stroke, carry or shake it and it reacts.
- One queue for every reminder: at most 8 visits a day, 10 minutes apart unless it is a meeting or a used-up budget. Three ignored in a row and it stays quiet until tomorrow. Plain cards carry the same words when the character is off.
- A corner on Today that suggests a stretch, some water, a walk or the next task, and a guided break window.
- Shortcuts: Control-Option-B starts a block, Control-Option-H hides the character for an hour, Control-Option-Return presses the first button of a reminder.
- Weekly review and a "Your week is ready" notification (Pro).
- Productive Mode can turn on when work hours begin.
- A choice of live colour, and of what the scene behind the window does.
- The Journey header is a living scene: slow water, gusts with leaves, flocks, jumping fish, and rings and splashes from the cursor. Night has fireflies and a rare shooting star.
- Four lights that follow the clock. A light bought in the shop fixes the light on the Journey.
- `--scene-frames=<dir>` prints the cost of drawing the scene. `--snapshot=<dir> --only=desk` runs one errand on the desktop and prints its cost.
- `CLAUDE.md`, this changelog, and `.claude/` with a verify skill.
- `docs/UAT.md`: every feature as tests to carry out by hand.

### Changed

- New look on every screen: paper and ink, one live colour, and measuring tapes in place of bars. Categories are told apart by pattern, not by colour.
- The main window has a glass sidebar over the scene and one paper sheet. Today, Plan, Week, Month, Apps & Sites, Blocks, Journey, the menu bar window, the away question and the Pro sheet are redrawn.
- Settings has six tabs instead of ten. First run has nine pages instead of eight.
- The menu bar icon is one colour. Its shape shows what is left, used up, paused or in a block.
- New app icon.
- New installs: the halfway reminder starts off and break suggestions start on. The Gym block is 90 minutes and Break is 15.
- Detailed settings survive when a later version adds a setting.
- The character is shown as moving layers instead of being redrawn. Walking on the desktop now costs under 1% of one core after the first second, and standing about 0.5%.
- The character does not move in Low Power Mode.
- The menu bar icon is redrawn only when it changes.
- `--snapshot=<dir> --width=780` renders the main window at another width.
- `--snapshot=<dir> --only=layers` checks the moving character against the plain drawing.

### Fixed

- The main window fits its width: three layouts for 1100 points and up, 900 to 1099, and down to 780, the new smallest width. Before, a smaller window cut off both sides.
- Choose which apps go on counting while you are idle, in Settings, Budget, or from an app's menu in Apps & Sites.
- An export can cover chosen days, and can leave out the single activities.
- The movement in the activity corner plays twice when the window comes to the front, then the character rests. Point at it to see it again.
- The character wears headphones during a meeting, or during a Meeting or Call block.
- The character comes by when an accepted focus window ends. It only says that it ended.
- Two new kinds of things in the shop: textures for the day strip and other app icons. An icon shows in the Dock while the app is open.
- You can click, stroke and carry the character while it brings a reminder, also on its way in. The reminder still arrives, in the same words.
- Fixed: a blue focus box around the character when the menu bar window opened. It shows only when you use the keyboard.
- Settings, Crew: "Keep Mina on screen". The character is then always there: with Productive Mode off, while paused, in a meeting and while a block runs. It speaks from where it stands. On a low battery it stays but does not move. It leaves for presentations, and for full-screen apps unless you allow those.
- Click the character or press ⌃⌥C and type what you want: "gym for 2 hours", "focus 25", "pause", "how much is left", "what's next", "add call the bank", "hide" or "open week". Each row says what will happen before you press Return. Your own block names work too. What you type is never stored.
- Changes made this way can be undone for six seconds. "10 more minutes" asks first and counts for today only.
- While a block or meeting runs, the time left stands beside the character.
- Drag the character to the left or right edge of the screen to tuck it away. It still takes commands.
- The menu bar window can bring a hidden character back before the hour is over.
- Fixed: a character that was called while it was fading away could disappear again.
- Fixed: Calendar and Reminders looked switched on in Settings when macOS no longer allowed them. Plan now has an Allow button when macOS can still ask.
- Settings, General: save one of four matching wallpapers. The app never changes the wallpaper itself.
- Settings, Crew: a slider sets the character's size, from 64 to 200 points. It changes on the desktop while you drag. Small, Medium and Large stay in its right-click menu.
- Fixed: after you answered a macOS permission dialog, the window went behind other apps and looked as if it had crashed. It now comes back to the front.
- Fixed: Connect did nothing for Calendar or Reminders once macOS had been told no. It now opens the right page in System Settings, and so does Focus status. Changes made there show as soon as you return.
- Journey is always in the sidebar. While it is off, the page says what it is and turns it on. Before, the only way in was a switch in Settings, Crew.
- The character moves around by itself while it is kept on screen. It walks, crouches and jumps between the bottom of the screen and the tops of windows, sits on their edges, takes out its laptop, thinks, drinks tea, stretches, and now and then says a short line. Settings, Crew, "Moves around": Never, Sometimes or Often. It is free, and replaces the Stroll of Pro.
- It keeps still while you type, scroll or drag, in meetings and calls, in Do Not Disturb, in Low Power Mode, on a low battery and with Reduce Motion. In a Focus, Reading or Study block it sits down with its laptop once and says nothing.
- New things to type to it: "sit", "work next to me", "come here", "go somewhere else" and "stay there".
- On the laptop it types in bursts instead of sitting frozen. After hours it sleeps only when nobody has used the Mac for five minutes.
- Fixed: a character stopped in the middle of a walk on a window could jump back to where the walk began.
- You can play with the character inside the app too: click it, stroke its hair, pick it up, shake it and drop it. Beside the pier it falls into the water and climbs out again.
- Carried, it swings from its hand. Let go, it flies on a little, falls with its arms up and bends its knees once.
- On the desktop it sits on window edges, remembers the last spot you gave it, and hops off the app's own charts.
- A click on the desktop character offers Start block, Pause and Open. A right click adds the next place, where it can go and its size.
- Return and the arrow keys work on the character inside the app when full keyboard access is on.
- An export that takes longer than 0.8 seconds shows on the character: working, waiting, done or failed.
- The desktop character leaves while one inside the app is in front, and its hat is no longer cut off.
- The water in the scene is moved by Core Animation instead of being drawn again for every frame.
- The character leans in a gust of wind and looks at a fish that jumps. Fish also jump where you choose a character, and the popover has wind, birds and fish while paused or in a block.
- The character and the scene in the guided break move while another app is in front.
- Nothing animates on battery below 20%.
- Delete all also removes the counts of reminders.
- Settings opened from the menu bar had a system title bar over its tabs.
- Menus in Settings and Apps & Sites are ink, not the live colour, and the chosen part of a switch such as Size shows in dark mode.
- The close, minimise and zoom buttons sit inside the sidebar panel, and inside the tab bar of the Settings window.
- Choosing a character no longer leaves a second, still copy behind it.
- Month showed no capsules for the first seven days.
- `--demo` could open the real database when the demo one was busy. It now stops instead, and each demo has its own folder.
- Two global shortcuts at once: each now answers only its own keys.

### Removed

- The three animal companions. Anyone who had one gets a crew character.
- Colour-coded charts, the accent colour setting and the Journey map with three regions.

## 0.5, first build

- The macOS app built from design package 0.5 (commit 9592a65). See `README.md` for what it includes.
