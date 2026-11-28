# Slide – handoff

Start a Claude Code session in this folder and say: **"Read HANDOFF.md and continue."**

## What Slide is
A menu bar app that replaces the macOS volume and brightness pop-ups with a pill-shaped HUD. It replaces MediaMate,
which crashes at launch on macOS 27.2: it calls a private SwiftUI symbol Apple removed
(`_GraphValue.unsafeCast(to:)`), and the developer hasn't released a fix (issues #133/#137/#138/#141 on
`Wouter01/MediaMate-Releases`). Slide is written from scratch and takes nothing from MediaMate.

## Status (2026-11-28)
- Done:
  - Builds under Swift 6 strict concurrency.
  - 12 unit tests pass.
  - `--snapshot` renders the pill states.
  - Installed once on the old Mac, signed with Developer ID.
- **Never tested with real keys.** The old Mac's screen is broken, so Accessibility was never granted. The event tap,
  the CoreAudio listeners and DisplayServices brightness have never run for real. That is the next step.
- Plan: `tasks/PLAN.md` (components and verification) and `tasks/todo.md` (checklist).

## The target design
Match the reference screenshots 1:1. They're third-party images, so they stay out of git; send them to Claude again
in the new session.
- A rounded pill (continuous corners, radius about 0.3 × height), centred at the bottom of the screen just above the
  Dock. Default size 200×39 pt, with a Size setting.
- Left side: the level fill, a warm off-white (#ECEAE7). The icon sits at its left edge: speaker with waves, slashed
  speaker when muted, headphones, or sun. The icon is partly cut out of the fill, so it takes on a lighter version of
  the wallpaper colour.
- Right side: the empty track, which is the blurred wallpaper darkened by Contrast (1–5).
- Optional number ("43") right-aligned in the track, rounded semibold, white at about 55% opacity.
- Thin white outline at 35% opacity (Bordered).
- Extras: Minimize after N changes (shrinks to an 8 pt slim bar) and Click & drag on the pill.

## Setting up the new Mac
1. `brew install xcodegen`, and use Xcode 26 or newer. The project targets macOS 26.
2. **Signing.** Every target is signed with team `PH3V9JYRDW` (IC Servis):
   - Debug uses "Apple Development".
   - Release uses "Developer ID Application" plus `--timestamp`. `Scripts/install.sh` builds Release, so it needs
     that certificate.
   - Get the certificate onto the new Mac in one of two ways: sign in to the IC Servis team in Xcode → Settings →
     Accounts → Manage Certificates, or export the "Developer ID Application: IC Servis, s.r.o." identity as a .p12
     from the old Mac's Keychain.
   - `Scripts/release.sh` also needs the notarytool profile `notary`:
     `xcrun notarytool store-credentials notary --apple-id <id> --team-id PH3V9JYRDW`.
3. Run `./Scripts/install.sh`. It builds HEAD into `/Applications/Slide.app` and launches it.
4. Grant Accessibility in System Settings → Privacy & Security → Accessibility → Slide. Within about 2 s, Slide
   creates the event tap.

## Test checklist on the new Mac
- [ ] Volume up/down/mute: the pill shows, the macOS pop-up does **not** appear, and
      `osascript -e 'output volume of (get volume settings)'` follows the pill.
- [ ] Option+Shift+volume moves in quarter steps. Option alone passes through and opens Sound settings, as in macOS.
- [ ] Volume up while muted unmutes. Presses past 0 or 100 rubber-band.
- [ ] AirPods or headphones show the headphones icon.
- [ ] Brightness keys change the built-in screen and show the sun pill.
- [ ] The Control Center volume slider also shows the pill.
- [ ] Settings: show value, bordered, contrast, size, minimize after N, click & drag, launch at login, Pause.
- [ ] The look on screen matches the reference. Compare with `Slide --snapshot out.png` too.
- [ ] Idle cost after 5 min hidden: `top -pid $(pgrep -x Slide)` shows 0% CPU and memory stays flat. The hosting view
      is removed while the pill is hidden; see `tasks/lessons.md`.

## Known open points
- The minimize threshold slims the pill on change N+1. Change `Level.swift` to `>=` if it should happen on change N.
- No app icon yet.
- The pill only shows for brightness changes made with the keys, not for auto-brightness.
- The brightness keys always control the built-in display. An external monitor stays with BetterDisplay.
- Release: once tested, run `Scripts/release.sh` (notarized zip + DMG), then create a GitHub release.

## Map of the code
| File | Role |
|---|---|
| `Slide/App/SlideApp.swift` | `@main`, `--snapshot`, MenuBarExtra, Settings scene |
| `Slide/App/SlideController.swift` | Keys → controllers → HUD, plus the pass-through rules |
| `Slide/Keys/MediaKeyTap.swift` | CGEventTap on NSSystemDefined, Accessibility monitor |
| `Slide/Audio/VolumeController.swift` | CoreAudio volume, mute, headphones, change listeners |
| `Slide/Display/BrightnessController.swift` | DisplayServices via dlopen, built-in display only |
| `Slide/HUD/HUDController.swift` | Non-activating panel; the hosting view exists only while the pill shows |
| `Slide/HUD/PillView.swift` | The pill design and its animations |
| `Slide/Model/Level.swift` | Pure logic (steps, clamping, rubber band, minimize, key decoding) |
| `Slide/Settings/SettingsView.swift` | Settings form |
| `SlideTests/LevelTests.swift` | Swift Testing suite |
