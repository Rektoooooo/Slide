# Slide – plan

Full plan: tasks/PLAN.md. Handoff for a new session: HANDOFF.md.

- [x] Scaffold: project.yml, app + test targets, Scripts/install.sh, Scripts/release.sh, README
- [x] Level logic (step grid, clamp, rubber band, minimize counter, key decoding) + tests
- [x] MediaKeyTap (consume handled keys, pass the rest through, re-enable on timeout)
- [x] VolumeController (CoreAudio volume/mute, device + change listeners, headphones detection)
- [x] BrightnessController (DisplayServices, built-in display only)
- [x] HUDPanel (non-activating, above Dock, content torn down when hidden)
- [x] PillView design v1 matched to tasks/reference/*.png via --snapshot (superseded by Liquid Glass below)
- [x] Minimize after N, click & drag, settings window, launch at login, Accessibility flow
- [x] Verify: tests, snapshots, real keys (no system pop-up), idle 0 % CPU (user confirmed all keys work, 2026-11-28)

## Liquid Glass redesign (branch design/liquid-glass)

- [x] Capsule shape, `Glass.regular` track with the Contrast overlay above it, white fill, labels white 80 %
- [x] Bordered as a white 30 % / 1 pt edge inside the glass content
- [x] Interactive glass while Click & drag is on
- [x] Motion: smooth level glide, symbol replace on icon changes, materialize + spring appear, smooth hide,
      liquid squash rubber band, spring slim-down; fadeDuration 300 ms
- [x] Live captures over white / colourful / dark, Size 0.8 and 1.6, muted, minimized, bordered on/off
- [x] Memory: flat under rapid changes (number roll removed, it leaked); 0 % CPU idle
- [ ] User: smoothness of appear / level / hide / rubber band, brightness keys, headphones, click & drag

## Settings redesign (branch design/liquid-glass)

- [x] Glass setting (Regular / Clear); Clear captured over white / colourful / dark at contrast 1–3
- [x] Presets (Frosted, Smoked, Midnight, Clear, Minimal) with matching and apply; 5 tests on a throwaway suite
- [x] AppKit settings window with toolbar tabs; relaunching Slide opens it; remembers the tab
- [x] Appearance: live glass preview over the wallpaper crop / light / dark; preview kind; drag; Show on Screen
- [x] Preset cards with a Custom card; Customize section; General tab with explanations and Accessibility status
- [x] Captured both tabs and preset switching; memory flat under rapid changes with the window open (52 MB)
- [x] Light / Dark preview backgrounds captured, and the choice is remembered (`previewBackdrop`). The cards differ
      most on Light, and only subtly on a dark wallpaper.
- [x] Close and reopen: a prototype of the same window pattern, closed with `performClose` 4 times, deinits the
      tabs and the view state, cancels tasks, and rebuilds without crashing
- [ ] User: click presets, drag preview, Show on Screen, Glass picker, tab switching, memory after closing

## Preview fix, menu bar icon, device icons (branch design/liquid-glass)

- [x] Preview pill at its real height; cards are 0.55× copies anchored to the bottom; sharper wallpaper crop
- [x] AudioOutput: speakers / headphones / AirPods model from transport, data source, terminal type, model UID,
      name. 10 tests; AirPods Pro 3 checked live
- [x] Live menu bar icon (speaker + bar), AppKit NSStatusItem; Show in menu bar; Quit in General
- [x] Pause no longer shows the pill for external changes; the menu bar icon still follows
- [x] Checked: menu bar at 20/75/muted, hide/relaunch/show, Pause, memory flat (56 MB with Settings open)
- [ ] User: headphones other than AirPods, switching back to speakers, the menu's Pause checkmark

## Device banner (branch design/liquid-glass)

- [x] Battery via `system_profiler SPBluetoothDataType -json -detailLevel basic` (0.05 s, no prompt), matched by
      Bluetooth address from the CoreAudio device UID; one retry after 1.5 s
- [x] Banner on output switch: Rings / Compact, icon bounce, rings fill, morph into the pill on a key press
- [x] Devices tab: on/off, style, also on speakers, Show Banner; General back to 725 pt
- [x] Devices tab previews the banner like the pill's styles: live stage over the wallpaper and Rings / Compact
      cards (shared `StyleCard` with the presets); real AirPods and battery when connected, else a sample
- [x] 35 tests; live captures with AirPods Pro 3; memory 24 → 28 MB, then flat over 20 switches; 0 % idle CPU
- [ ] User: non-Apple Bluetooth headphones (single battery level), the Show Banner button

## Review

- 2026-11-28: built and unit-tested (12 tests); snapshot tuned to the references; installed once on the old Mac.
  Code written but never run against real keys (old Mac's screen is broken; Accessibility never granted).
  Continue on the new Mac with HANDOFF.md.
- 2026-11-28 (new Mac): 12 tests pass on macOS 27.2.1 / Xcode 27.2. No Developer ID certificate on this Mac yet, so
  Release is built with `CODE_SIGN_IDENTITY="Apple Development"` and copied to /Applications by hand. User
  confirmed every key works.
- 2026-11-28: Liquid Glass redesign. Glass renders live in the borderless panel (checked with `screencapture`;
  `--snapshot` can't render glass and stays an approximation). Two traps fixed on the way:
  - Inside a `GlassEffectContainer`, an overlay outside the glass is hidden, so the border moved into the glass
    content.
  - `.contentTransition(.numericText)` leaked about 1.3 MB per change: 22 → 82 MB after 30 quick changes. The leak
    was isolated with four bisect builds; `main` stays flat. It was removed.
  - Idle memory is now 23 MB, rising to 28 MB once the icon transitions have run once (a one-time cost). It was
    22 MB on `main`.
- 2026-11-28: Settings redesign. A prototype first confirmed three things:
  - `open` reaches `applicationShouldHandleReopen` in a menu-bar-only app;
  - `NSTabViewController` sizes each tab to its content;
  - glass renders over an image in a normal window.

  17 tests pass. Captures show both tabs, and presets following setting changes made from outside the window.
  Fixes made after the first capture:
  - preset cards overflowing (an aspect-fill image widened the grid cells; it is now an overlay);
  - the window title read "Untitled".

## App icon (branch design/liquid-glass)

- [x] Concept A refined: 4:1 glass pill with a straight-edged fill (not a toggle), hand-drawn speaker and waves
      (no SF Symbols in app icons), colour glows behind the glass; Icon Composer `.icon`, compiled by actool
- [x] Checked as macOS renders it (NSWorkspace) at 512/128/64/32 pt, light and dark; shown in the General footer

## Low battery alert, island mode, real speaker in the icon (branch design/liquid-glass)

- [x] Icon speaker: an original compact drawing (version A2, chosen by the user), so the icon is safe to publish
- [x] LowBatteryTracker (20 % / 10 %, re-arm above 25 %, seeded on connect) + 5-minute monitor while a Bluetooth output
      is connected; no tight loop when a device reports no battery; Devices tab switch and Connected / Low battery preview
- [x] Island mode: IslandGeometry from auxiliaryTopLeft/RightArea (59 x 34 pt on this Mac), black shape that opens
      out of the cutout at window level 27; level wings, banner, low battery; Position setting in Appearance
- [x] Island previews in Appearance and Devices (top-of-screen wallpaper crop); Appearance 848 pt bottom / 441 island
- [x] 43 tests; live captures; memory 52 MB flat with Settings open, 0 % idle CPU
- [x] User: island lines up with the real cutout (confirmed 2026-11-28)
- [ ] User: a real low battery alert

## Small touches (branch design/liquid-glass)

- [x] Icon bounce on key presses (throttled to 0.25 s), pill and island; not on scroll or drag
- [x] Trackpad haptic at 0 % / 100 % (scroll, drag), once per gesture; Haptic feedback switch in General
- [x] Scroll on the menu bar icon: reaches Slide only through the global monitor on macOS 27; swipe right/up = louder,
      continuous (0.0025 per point, tuned with the user), axis locked per gesture, snappy level; switch in General
- [x] 52 tests; memory flat (25 MB), 0 % idle CPU
- [ ] Untested: natural scrolling on, a mouse wheel

## Microphone and Caps Lock pills (branch design/liquid-glass)

- [x] StatusState (labels, symbols, warning), MicMuteStrategy (mute / input volume / unsupported), MicShortcut presets
- [x] MicrophoneController (default input, listeners), Carbon HotKey (⌃⌥M default), CapsLockMonitor (flagsChanged)
- [x] Status pill at the bottom (fill sweeps on/off, fixed red mic) and in the island (icon left, state right)
- [x] Menu bar: crossed-out mic while muted; Indicators settings tab with preview
- [x] 58 tests; mic and Caps Lock by script, shortcut by the user; memory flat (51 MB), 0 % idle CPU
- [ ] Island version of the status pills on the built-in screen (only bottom checked this time: lid closed)

## 1.0 release: onboarding, DMG, README, public repo (branch design/liquid-glass)

- [x] Welcome window (5 steps: welcome, access, look, extras, try it) with animated heroes over the wallpaper, or an
      indigo mesh when the wallpaper sits in a guarded folder (Downloads here); 540 x 508 pt with an opening intro (backdrop bloom, icon pop, pill slides open, text rises)
- [x] First launch: no system Accessibility prompt before the welcome asks; closing it early prompts once
- [x] Launch at login only from /Applications; Show Welcome in General; `--onboarding <step>` testing aid
- [x] 64 tests; captures of every step (bottom position; external display, so no island this time)
- [ ] User: the real flow, granting Accessibility to the Developer ID build
- [x] DMG drag-to-Applications window (indigo art, glass arrow, labels 4.6:1 in light and dark, disk icon)
- [x] README with screenshots, LICENSE (MIT), version 1.0.0
- [x] History rewritten (address, device name, email -> noreply); GitHub kept serving the old SHAs after the
      force-push, so the old repo is now private `Slide-archive` and `Slide` is a fresh repo; local backup
      ~/Developer/Slide-history-backup.bundle
- [x] Notarized and stapled DMG (Gatekeeper accepts a quarantined copy); repo public; release v1.0.0 at fad9ca3
- [x] User: downloaded the DMG in a browser; it opens cleanly (confirmed 2026-11-28)
- [x] 1.0.1: the AirPods banner on the Extras step is no longer cropped (intro mask now only during the intro); notarized, released at 44af829
- [ ] README screenshots at 2x and the island, on the built-in screen

## Charging banner (main)

- [x] PowerState (phases, text, estimate; 8 tests), PowerMonitor (IOKit power sources + AppleSmartBattery), shared
      BannerLayout for the device and power banners, HUD power case, Indicators "Charging banner" switch and preview
- [x] 72 tests; captures of power and device banners in bottom and island, Rings and Compact (no regressions)
- [x] macOS 27 island: AirPods capsule off via DisableCenterHUD (kept on, user's choice); Control Center's charging
      banner draws above level 2500, so it can't be covered
- [x] User: Slide's banner showed at the bottom on real plug-ins and unplugs (confirmed 2026-11-30)
- [x] Charging times: charge limit read from powerd, "Charging" from macOS's rule, learned currents for the first
      minute after a change; 79 tests; times confirmed right by the user on real plug-ins (2026-12-01)
- [x] 1.1.0 released (charging banner): notarized DMG at b8df8c5, Gatekeeper OK on a quarantined copy (2026-12-01)
