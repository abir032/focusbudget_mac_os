# Focus Budget: features and acceptance tests

What the app does today, as tests you can carry out by hand. Written on 2026-12-31 from the source code (last commit `fdbf201`), not from the plan. No test here has been carried out yet.

**How to use it:** follow the steps, compare with "Expected", and write Pass, Fail or Blocked in "Result", with a note. **Pro** means the feature needs the 14-day trial or a purchase.

| Tester | Date | Build | macOS | Result |
|---|---|---|---|---|
| | | | | |

## Before you start

1. Build and open the app: `scripts/build-app.sh`, then `open "build/Focus Budget.app"`.
2. Quit the app and copy `~/Library/Application Support/FocusBudget` somewhere safe. Some tests delete data.
3. Run only one copy. A second one, for example from Xcode, uses the same data.
4. For reminder tests: Productive Mode on, no block running, not in a meeting, Do Not Disturb off.
5. To see screens filled with data, use demo mode: `open -n "build/Focus Budget.app" --args --demo --open`. It has its own database and a fixed clock. It sends no drift, budget, break or task reminders, so test those in the normal app.

**Quick settings for testing:** Settings > Budget: weekday and weekend budget 5 minutes, Counts "All day". Settings > Reminders: drift after 5 seconds. Put them back afterwards.

## Smoke test (about 15 minutes)

Do these first. If one fails, stop and fix it: TR-1, TR-3, BU-1, RE-1, RE-6, BL-1, CR-1, CM-1, TO-1, PR-4.

## 1. First run

First run appears only with no earlier data. To see it again, quit the app and move the data folder away (keep your copy).

| ID | Steps | Expected | Result |
|---|---|---|---|
| FR-1 | Open the app with no data | Nine pages, with Back and Continue | |
| FR-2 | Choose what you do | The choice shows later in Settings > General > "What you do" | |
| FR-3 | Set the daily minutes and work hours | The same values show in Settings > Budget | |
| FR-4 | Change one of the ten common apps | It shows under Settings > Privacy > "Your own sorting" | |
| FR-5 | Allow notifications | macOS asks. Afterwards the window is in front again and the row says "On" | |
| FR-6 | Choose a character, or "No character" | The choice is used after Start | |
| FR-7 | Press Start | The dashboard opens. First run does not come back after a restart | |

## 2. Tracking

| ID | Steps | Expected | Result |
|---|---|---|---|
| TR-1 | Use two apps for 2 minutes each | Both show on Today with about the right time | |
| TR-2 | Don't touch the Mac for longer than "Pause when I'm idle for" (3 minutes by default) | Counting stops at your last input | |
| TR-3 | Lock the screen for a few minutes, then unlock | The locked time is not counted as app time | |
| TR-4 | Stay away longer than "Ask what I was doing after" (10 minutes by default) | The app asks what it was. An answer adds the time as that block; "Leave it blank" adds nothing | |
| TR-5 | Play a video in QuickTime without touching the Mac for 4 minutes | Time goes on counting, as QuickTime is in "Count as active while idle" | |
| TR-6 | Pause from the menu bar window | "Nothing is recorded." You can choose "Until tomorrow", "Until I resume" or Resume | |
| TR-7 | Quit and open the app again | Today's earlier time is still there | |
| TR-8 | Pro: turn on Websites and visit two sites in a supported browser | macOS asks once per browser. The sites are listed by name, never the page | |
| TR-9 | Turn on "Record only in work hours" and use the Mac outside them | Nothing is recorded | |

Supported browsers: Safari, Chrome, Brave, Edge, Arc and Vivaldi. Firefox counts as one app.

## 3. Sorting apps and sites

| ID | Steps | Expected | Result |
|---|---|---|---|
| SO-1 | Open Apps & Sites | Tabs Productive, Distracting, Neutral and To sort, each with a count | |
| SO-2 | Tick an app, move it to another category, choose "From today" | It changes tab. Earlier days stay the same | |
| SO-3 | Do it again with "Recalculate the past too" | Earlier days change as well | |
| SO-4 | Search for an app | Results come from every tab | |
| SO-5 | Pro: set a daily cap, then go over it with the app in front | A reminder says that it passed its minutes | |
| SO-6 | Right-click an app, "Exclude from tracking" | It is no longer recorded. It is listed under "Never record these" | |
| SO-7 | Change "What you do" from Developer to Student (needs Websites on) | youtube.com changes from distracting to neutral, unless you sorted it yourself | |

## 4. Budget and Productive Mode

| ID | Steps | Expected | Result |
|---|---|---|---|
| BU-1 | Use a distracting app for 2 minutes inside work hours | The minutes left go down by about 2 | |
| BU-2 | Set Counts to "In work hours" and use one outside them | The time is shown but does not use the budget | |
| BU-3 | Turn Productive Mode off and on with ⌃⌥F | The menu bar window shows the change. No reminders while it is off | |
| BU-4 | Use up the budget | The menu bar icon changes shape. The menu bar window shows minutes over | |
| BU-5 | Set different weekday and weekend budgets | The right one is used for the day | |

## 5. Reminders

A reminder comes in one of three ways: from the character, as a card, or as a macOS notification.

| ID | Steps | Expected | Result |
|---|---|---|---|
| RE-1 | Open a distracting app, wait for the drift delay, then take your hands off the Mac for 2 seconds | The character says how many minutes are left | |
| RE-2 | Same as RE-1, but keep typing or moving the mouse for over a minute | A notification comes instead, without sound | |
| RE-3 | Press "Back to work", then repeat RE-1 and press "This is work" | The first brings you back to work. The second counts the app as work for 60 minutes | |
| RE-4 | Switch the character off and repeat RE-1 | The same words come as a card | |
| RE-5 | Turn on the halfway reminder and use half the budget, then 80% | One reminder at each point | |
| RE-6 | Use up the budget | A message that stays until you answer it, with "Back to work" and "5 more minutes" | |
| RE-7 | Use "5 more minutes" twice in a day (the default limit) | It is not offered a third time | |
| RE-8 | Pro: level Firm, budget used up, stay in a distracting app | The card comes back every 2 minutes | |
| RE-9 | Pro: level Strict, budget used up, open a distracting app | The app is hidden | |
| RE-10 | Turn on "Suggest a break after 90 minutes" and work 90 minutes without a break | A break is suggested | |
| RE-11 | Allow Focus status, turn on Do Not Disturb, open a distracting app | No drift reminder | |
| RE-12 | Keynote or PowerPoint in front | No reminders, and the character is not on screen | |
| RE-13 | Ignore three reminders from the character that have buttons | It stays quiet until tomorrow. Cards take over | |
| RE-14 | Press ⌃⌥Return while the character shows a reminder | Its first button is pressed | |

Limits: at most 8 reminders a day from the character, 10 minutes apart. Meetings and a used-up budget may come sooner. For RE-1, RE-3, RE-5 and RE-13, wait 10 minutes between reminders. The same app also reminds you of drifting at most every 5 minutes.

## 6. Blocks

Presets: Gym 90, Walk 30, Lunch 60, Break 15, Meeting 30, Call 20, Reading 45 and Study 60 minutes.

| ID | Steps | Expected | Result |
|---|---|---|---|
| BL-1 | Start a block from Blocks, the menu bar window and ⌃⌥B | Each one starts and shows the time left | |
| BL-2 | While it runs, open a distracting app | No drift reminder | |
| BL-3 | Press "15 more minutes" | The end moves by 15 minutes | |
| BL-4 | Let a block of a few minutes end | You are told it ended and can add 15 more minutes | |
| BL-5 | Start one with "Until I stop it" | It counts up and ends only when you end it | |
| BL-6 | Make a block with your own name and category | It counts in that category | |
| BL-7 | Pro: "Add a time" for a few minutes from now | The block starts by itself | |
| BL-8 | Start Gym and use the Mac for over a minute | Today notes that the Mac was used during blocks | |

## 7. Today, Week and Month

| ID | Steps | Expected | Result |
|---|---|---|---|
| TO-1 | Open Today after at least 10 minutes of productive or distracting time | A Focus Score: productive time as a share of productive plus distracting time | |
| TO-2 | Click Productive, Distracting and the other measures | The big number and the marked parts of the day strip change | |
| TO-3 | Point at the day strip | It shows what it was, from when to when and how long | |
| TO-4 | Go to earlier days with ⌘← and ⌘→ | The right day shows. You can't go past today | |
| TO-5 | Look at "Good to know" after a pause, or with new apps | It has notes with a button, such as Resume, Label it or Sort | |
| TO-6 | Start an activity in the activity corner | A guided break opens. You can pause and end it | |
| TO-7 | Press "Not today" in the activity corner | No more suggestions today | |
| TO-8 | Open Week (⌘2) | Seven days, the budget line and a comparison with the week before | |
| TO-9 | Pro: open the weekly review | A score, a comparison and, if there is one, one thing to try | |
| TO-10 | Pro: open Month (⌘3) and pick a day | A capsule for each day. "Open" goes to that day | |
| TO-11 | Make the window as small as it goes (780 points wide) | Nothing is cut off | |

## 8. Plan (Pro)

| ID | Steps | Expected | Result |
|---|---|---|---|
| PL-1 | Connect Calendar and Reminders | macOS asks. Afterwards the window is in front again and shows your day | |
| PL-2 | Say no to macOS, then open Plan | It says access is off, with Allow or Open System Settings | |
| PL-3 | Look at a day with meetings | Focus windows are suggested in the free time | |
| PL-4 | Press Protect on one, then release it with a right click | It becomes protected, then is released | |
| PL-5 | Let a protected window begin | Productive Mode turns on, if that setting is on | |
| PL-6 | Add from Reminders | At most three tasks. The first is the current one | |
| PL-7 | Allow "Let me mark a task done" and tick a task | It is done in Reminders too | |
| PL-8 | Have a meeting within 10 minutes and stay in a distracting app | A reminder with its name and time | |
| PL-9 | Add an event word, such as "gym", under "Events that start a block" | An event with that word starts the block | |

## 9. The character

| ID | Steps | Expected | Result |
|---|---|---|---|
| CR-1 | Turn on "Keep … on screen" | It stands on the desktop and stays there | |
| CR-2 | Click it, stroke it, shake it | It reacts to each | |
| CR-3 | Drag it onto a window's top edge and move the window | It sits there and goes along with the window | |
| CR-4 | Drag it to the left or right edge of the screen | It is tucked away and still takes commands | |
| CR-5 | Change its size with the slider (64 to 200) | It changes while you drag | |
| CR-6 | Right-click it | Next place, tuck away, stretch, moves around, on the desktop, size, hide for an hour | |
| CR-7 | Press ⌃⌥H, then "Bring … back" in the menu bar window | It leaves, then comes back | |
| CR-8 | Moves around "Often", hands off for up to 5 minutes | It changes place, and makes small gestures in between | |
| CR-9 | Type, scroll or drag for several minutes | It starts no gesture or move meanwhile | |
| CR-10 | Moves around "Never" | It starts no move or gesture by itself | |
| CR-11 | Turn on Low Power Mode or Reduce Motion | It stays but does not move around | |
| CR-12 | Start a Focus block by typing "focus 25" | It sits down on a window with its laptop, if one is free, and says nothing by itself | |
| CR-13 | Open a full-screen app | It leaves, unless "Over full-screen apps" is on | |
| CR-14 | Change the look | Skin, headwear and aids are free. The other options need Pro | |
| CR-15 | Restart the app | It is back where you put it last | |

## 10. Typed commands

Click the character or press ⌃⌥C. A row says what will happen before you press Return.

| ID | Type | Expected | Result |
|---|---|---|---|
| CM-1 | `gym for 2 hours` | Gym runs for 2 hours. Undo works for 6 seconds | |
| CM-2 | `focus 25`, then `stop` | A block starts, then ends | |
| CM-3 | `pause 30`, then `resume` | Tracking pauses, then runs again | |
| CM-4 | `how much is left` | The minutes left of today's budget | |
| CM-5 | `what's next` | The next event and task, or that nothing is planned | |
| CM-6 | `10 more minutes` | It asks first. The change is for today only | |
| CM-7 | `add call the bank` | Pro: on today's list, not in Reminders. Its text is not kept after a restart | |
| CM-8 | `open week` | The dashboard opens on Week | |
| CM-9 | `sit`, `work next to me`, `come here`, `go somewhere else` | It does each one | |
| CM-10 | `stay there` | "Moves around" becomes Never. Undo puts it back | |
| CM-11 | `hide` | It hides for an hour | |
| CM-12 | `qwerty 123` | Nothing is started | |

## 11. Journey (Pro)

Coins come only from real work and healthy habits. Some of these take days, so check them in demo mode or over a week.

| ID | Steps | Expected | Result |
|---|---|---|---|
| JO-1 | Turn on the Journey | A scene, today's three quests, badges and the shop | |
| JO-2 | Do 10 productive minutes | 1 coin (at most 48 a day this way) | |
| JO-3 | Do 45 productive minutes in a row | 5 coins (at most three times a day) | |
| JO-4 | Open "Where they came from" | Every coin has a reason. A day never gives more than 100 | |
| JO-5 | Buy something and use it | Coins go down and the look changes | |
| JO-6 | Try to buy something you can't afford | You can't | |
| JO-7 | Reach 10 focus hours and open the chest | The odds show before you open it | |
| JO-8 | Settings > Crew > Reset | The Journey starts over. Your history stays | |

## 12. Settings

| ID | Steps | Expected | Result |
|---|---|---|---|
| SE-1 | Open at login, then log out and in | The app opens by itself | |
| SE-2 | Show in: menu bar, Dock, both | The icons follow | |
| SE-3 | Show minutes left in the menu bar | The minutes stand beside the icon | |
| SE-4 | Look, scene and live colour | Each changes at once. Text is readable in light and dark | |
| SE-5 | Save a wallpaper | A picture is saved. The desktop itself does not change | |
| SE-6 | Change the letters of the two shortcuts | The new ones work and the old ones don't | |
| SE-7 | Change "Starts again at" | The day begins at that hour | |

## 13. Privacy and data

| ID | Steps | Expected | Result |
|---|---|---|---|
| PR-1 | Turn off Calendar for the app in System Settings, then come back | Settings shows it as off | |
| PR-2 | Turn on "Keep only categories" and use an app | The app's name is not kept for new time | |
| PR-3 | Watch the app in Activity Monitor > Network | It sends nothing about you. The App Store may be contacted for purchases | |
| PR-4 | Export everything | CSV and JSON files in the folder you chose, with no window, event or reminder titles | |
| PR-5 | Export chosen days without activities | Only those days, and daily totals only | |
| PR-6 | **Deletes data.** Delete chosen days | Only those days are gone | |
| PR-7 | **Deletes data.** Delete everything | The history is gone. Coins and things stay | |

## 14. Pro and trial

| ID | Steps | Expected | Result |
|---|---|---|---|
| LI-1 | Open Month in the free app | It says what Month does and offers the trial | |
| LI-2 | Start the trial | Pro opens at once. The days left are shown | |
| LI-3 | Let the trial end | Pro switches off. History, rules and settings stay | |
| LI-4 | Buy and restore | **Blocked** in this build: an ad-hoc signed app has no App Store products | |

## Known behaviour: don't report these as new bugs

| What | Status |
|---|---|
| Notifications have no sound, even with sound on in System Settings | To decide |
| A meeting reminder comes only while a distracting app is in front | To decide |
| First run says "Xcode, Terminal and GitHub count as work" for Developer, but they do for every choice | Text to fix |
| The bin does not count as a place to drop the character | Known, needs a permission the app does not ask for |
| The desktop character can't be reached with the keyboard, only through VoiceOver | Known |
| After a new build, macOS may ask for permissions again | Expected with ad-hoc signing |

## Not built yet: don't test

Widgets, Shortcuts app actions, Focus Filter, sub-budgets, budget carry-over, best-hours heatmap, custom date ranges in the charts, encrypted backup, weekly quests, seasonal items, reward sounds and an end-of-day summary.

## Found problems

| # | Test | What happened | How bad (high, medium, low) | Status |
|---|---|---|---|---|
| | | | | |
