# Lessons

Patterns to avoid repeating, added after corrections and failures.

## Tear views down while hidden (from Airflow, 2026-11-27)
A hidden window's SwiftUI/SceneKit content keeps rendering. Airflow reached 4.9 GB and 25 % CPU that way.
**Rule:** the HUD's hosting view exists only while the pill is on screen.

## Liquid Glass in a panel (2026-11-28)
- **Contrast.** Plain `Glass.regular` washes out over light wallpapers. `.tint(.black)` makes the glass *lighter*.
  **Rule:** darken with a black layer drawn above the glass, inside its clip.
- **Overlays.** Inside a `GlassEffectContainer`, overlays placed outside the `.glassEffect` view are hidden.
  **Rule:** anything that must show (the border) goes into the glass's own content.
- **Flattening.** No `.blur`, `.compositingGroup` or `.drawingGroup` on an ancestor of the glass. A compositing group
  on a child (the fill's cut-out) is fine.
- **Verification.** `--snapshot` / `ImageRenderer` can't render glass. **Rule:** check the look with `screencapture` of
  the live pill, triggered with `osascript -e 'set volume output volume N'`.

## Backgrounds as overlays (2026-11-28)
An `.aspectRatio(contentMode: .fill)` image inside a grid cell widens the cell past its column. The preset cards
overlapped and spilled outside their section that way.
**Rule:** give the cell its size with `Color.clear.frame(...)`, add the image with `.overlay`, then clip.

## Menu bar items on macOS 27 (2026-11-28)
- **Hiding.** `MenuBarExtra(isInserted:)` didn't hide the item, either when changed or at launch. It did write
  `NSStatusItem VisibleCC Item-0 = 0`, and later items named Item-0 then stayed hidden.
  **Rule:** use an AppKit `NSStatusItem`, and hide it by removing it with `removeStatusItem`. If a test left a
  `VisibleCC` key behind, delete it.
- **Position.** The system remembers an item's position by its autosave name. A new name starts at the far left,
  and on a full menu bar that's under the notch, where it's invisible.
  **Rule:** keep the default name, `Item-0`.
- **Checking.** Items aren't windows here (`MenuBarAgent` draws the bar). **Rule:** check them with
  `screencapture -R` of the menu bar strip.

## Preview positioning (2026-11-28)
A preview that centres the pill misplaces the wallpaper around it. Scaling the whole strip down for the cards pulled
a band that sits 115 pt up the screen right next to the mini pill.
**Rule:** draw previews as scaled copies of the real geometry: wallpaper anchored to the bottom, and the pill at
`ScreenGeometry.pillBottom × scale`. Before calling a preview wrong, compare it with a capture of the real desktop
(`screencapture -l <Wallpaper window>`).

## AirPods battery without a permission prompt (2026-11-28)
`system_profiler SPBluetoothDataType -json -detailLevel basic` lists `device_batteryLevelLeft`, `Right` and
`Case` per `device_address`, in about 0.05 s, with no Bluetooth permission prompt. IOBluetooth's private battery
properties would need one.
- **Formatting:** values are localized ("100 %" with a non-breaking space), so parse only the digits.
- **Fixtures:** keep them synthetic. Real device names and addresses don't belong in the repo.

## Settings tabs must fit small screens (2026-11-28)
Tabs use their natural height with scrolling off. A 941 pt tab only just fit a 14" MacBook, and a 13" Air would cut
off its bottom.
**Rule:** keep each tab under about 850 pt, and give a growing feature its own tab rather than stacking sections.

## Killing an app launched with arguments (2026-11-28)
`pkill -f "^…/Slide$"` doesn't match a copy started with `--demo-banner …`. The old copy kept running, and the next
`open` only re-opened it (showing Settings), so the demo never ran.
**Rule:** match without the `$` anchor, and wait for `pgrep` to come back empty before relaunching.

## Island over the menu bar (2026-11-28)
- **Cutout:** macOS reports only its left and right edges (`auxiliaryTopLeftArea` / `auxiliaryTopRightArea`), not
  its height.
- **Level:** the menu bar is drawn at level 26, so the island's panel needs level 27 (main menu + 3).
- **Mouse:** the panel must ignore the mouse, or the menu bar under it stops taking clicks.

## Scroll over the menu bar icon (2026-11-28)
- **Delivery:** on macOS 27 the item is drawn by `MenuBarAgent`, so its scroll events reach Slide only through a
  global monitor (Accessibility), matched against the item's frame. The direct path never fired.
- **Ask how the user swipes before tuning.** I tuned up/down scrolling for three rounds while the user was swiping
  sideways along the pill. The "wobble" was up/down drift of those sideways swipes, and my "measured direction" was
  that same drift.
  **Rule:** log both axes, lock each gesture to the axis it starts on, and confirm which gesture the user means.
- **Direction:** deltas follow macOS's convention for the user's setting, global monitor included. Use the event's
  flag or `com.apple.swipescrolldirection`, not a guess.
- **Smoothness:** map trackpad travel to the volume continuously, not in 1/16 steps. Animate continuous input with
  a snappy curve, not the 0.28 s key-press glide.
- **Haptics:** one bump per gesture at an end, not one per event.

## Reading a Mac app's log from zsh (2026-11-28)
`log` is a zsh builtin. **Rule:** call `/usr/bin/log stream --level debug` explicitly. Debug messages aren't kept,
so `log show` can't read them back: stream while the user tests.

## Install only a build that succeeded (2026-11-28)
One Release build failed transiently right after a test run that shared the same build folder. My install step
copied the broken app anyway, and Slide failed to launch.
**Rule:** install only when the output says `BUILD SUCCEEDED` and `codesign --verify` passes.

## Colour on Liquid Glass (2026-11-28)
Content inside a `.glassEffect` gets the glass's vibrancy, which washed the system red out to pale pink on the
white-filled pill.
**Rule:** for a colour that must stay true, use a fixed `Color(red:green:blue:)` and `.compositingGroup()` the view.

## Check which screen is active before testing the island (2026-11-28)
The HUD goes to the screen with the pointer. With the lid closed, only external displays without a cutout were
connected, so the island correctly fell back to the bottom pill, which at first looked like a bug.
**Rule:** check `NSScreen.screens` (my `screengeo` tool) before calling the island broken. Read the panel's frame
from the window list to see where the HUD actually went.

## Restoring settings after a scripted test (2026-11-28)
`defaults import` merges keys; it does not replace the domain. Keys written during the test survive it.
**Rule:** `defaults export` first. Afterwards, `defaults delete` every key the test wrote that the backup doesn't
have, then check with `defaults read`.

## Measure memory under rapid changes, not just idle (2026-11-28)
`.contentTransition(.numericText)` on the pill's number leaked about 1.3 MB per change, and the memory stayed
after the hosting view was torn down. A single show-and-hide looked fine; holding a key would not have.
**Rule:** after any change to the pill's views, fire 30 quick `osascript` volume changes and check that
`footprint -p` stays flat. Compare against a `git archive main` build. To find the culprit, bisect with copies of
the tree.

## A force-push doesn't take commits off GitHub (2026-11-28)
After rewriting the history and force-pushing, `gh api repos/<repo>/commits/<old sha>` still returned the old
commits, and the repo's activity feed lists those SHAs. Making that repo public would have published them.
**Rule:** before publishing a rewritten private repo, query an old SHA. If it's served, rename the old repo (kept
private) and push the rewritten history to a fresh repo, then check again.

## macOS `grep -Z` is not `--null` (2026-11-28)
BSD grep's `-Z` means decompress, so a `grep -rlZ | xargs -0` filter fails. Use `--null`, or a
`while IFS= read -r f` loop.

## Test the undo before flipping a hidden system setting (2026-11-30)
I told the user `DisableCenterHUD` could be undone with one `defaults delete`, then found that MenuBarAgent copies
it once into a protected group container that no defaults write reaches. The user chose to keep it, but the
"easy undo" promise was wrong.
**Rule:** before writing an undocumented system default, read the owning binary's strings and logs for where it's
stored (look for "migrat", "protected", group containers), and say up front if the undo is unproven.

## macOS 27's notch HUDs live in MenuBarAgent (2026-11-30)
The AirPods volume capsule (CenterHUD) and Control Center's charging and AirPods banners draw inside MenuBarAgent,
in windows `CGWindowListCopyWindowInfo` doesn't list. So a window watcher sees nothing; find the owner by strings
(`CenterHUD`, "system banner") and logs. Control Center's banners draw above window level 2500, so an app's window
can't cover them. Details in HANDOFF.md.

## Probe private routes in a real signed app, and read the framework's own debug log (2026-12-10)
A command-line `swift -` probe got empty results that a signed app with a run loop also got, and IOBluetooth reported
false errors. The real reasons were only in debug logs: missing entitlements, and a shim that deallocated its own
channel. Stream them while the probe runs: `/usr/bin/log stream --level debug --predicate 'process == "<Probe>"'`,
plus bluetoothd's log.
**Rules:**
- Delete the probe binary before each build, so a failed build can't run the previous probe (it did once, re-running
  an audio-routing test).
- Decode CoreAudio errors as four-char codes: `'!siz'` meant a wrong size, not "unreadable".
- Don't run audio-routing tests in two sessions at once.

## Gate a commit on the remote test's real exit status (2026-12-10)
A `rsync … && ssh m1 "…xcodebuild test… | grep …; rm …" && git commit` chain committed a build that didn't compile:
the ssh command's status was the last command's (`rm`), not xcodebuild's.
**Rule:** inside the ssh command, save xcodebuild's status (`xcodebuild … > log 2>&1; R=$?; grep … log; exit $R`), and
commit only after it reports success.

## A new privacy-gated API needs its hardened-runtime entitlement (2026-12-10)
Instant mic called `AVCaptureDevice.requestAccess(for: .audio)`. Slide runs with the hardened runtime and had no
entitlements, so macOS refused at once without showing the prompt, and the switch silently flipped back. Unit tests
and an ad-hoc build couldn't catch it; only the signed build on real hardware did.
**Rules:**
- When code first uses the microphone, camera, location, contacts and so on, add the matching hardened-runtime
  entitlement (`com.apple.security.device.audio-input`, `…device.camera`, …) and the usage string in the same change.
  Check it with `codesign -d --entitlements - <app>`.
- A permission request that comes back refused must say so, or open the right Privacy & Security page. Never fail
  silently.

## Check a system estimate against the user's real state before relying on it (2026-12-01)
The charging banner trusted IOKit's time to full, which stays -1 while a charge limit is set. So the user always saw
"Calculating". My test Mac state happened to be "held at 80 %", and I never read the value while it was charging.
**Rule:** for anything time- or state-based, read the live values in each real state the feature covers (charging,
held, on battery), and keep a fallback when the system figure is missing.

## A new signature leaves stale Accessibility entries (2026-11-28)
Moving from Apple Development to Developer ID signing left eight old Slide entries in Privacy & Security; the
switch looked on, but the new build wasn't trusted. `tccutil reset Accessibility dev.sebkucera.Slide` (with the
user's OK) clears them, and the next grant sticks. Builds with the same Developer ID keep it.

## Don't drive the UI on the owner's working Mac: UI tests run on the M1 (2026-12-10, HARD rule)
Testing the Sound panel, a session posted synthetic clicks in loops from a second, debug copy of Slide: well over 100
open/close cycles for `footprint`, plus menu and Esc checks. Every opening makes the panel key, so the owner couldn't
use the Mac while it ran. One Esc reached the frontmost app because the panel it was meant for wasn't open.
**Rules:**
- **Where tests run:**
  - On the M1 (`ssh m1`, `~/.claude/m1-server.md`), never on the owner's working Mac: e2e tests and anything that moves
    the cursor or shows UI (synthetic events, `--open-panel`, `--cycle-panel`, captures of a test build). That includes
    `xcodebuild test`, because the tests launch Slide itself as their host app.
  - On the owner's Mac: only builds and code review.
  - A check that needs this Mac's hardware (its AirPods, its notch) needs the owner's OK first, as one short step.
- Send a key only after checking that its target window is open.
- Don't switch audio outputs while another session may be using the same device.
- Stop any second copy of the app when done.
