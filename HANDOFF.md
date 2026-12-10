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
  - On the new Mac (macOS 27.2.1, Xcode 27.2), every key works (confirmed by the user).
- The new Mac has no Developer ID certificate yet. Until it does, `Scripts/install.sh` fails. Build Release with
  `CODE_SIGN_IDENTITY="Apple Development"` and copy the app to /Applications by hand.
- **Liquid Glass redesign** on branch `design/liquid-glass`. The user still has to check that it feels smooth.
- Plan: `tasks/PLAN.md` (components and verification) and `tasks/todo.md` (checklist).

## The target design (Liquid Glass, replaces the 1:1 reference match)
- **Shape and position.** A capsule centred at the bottom of the screen, just above the Dock. Default size
  200×39 pt, with a Size setting.
- **Track.** Live Liquid Glass (`Glass.regular`) with a black layer above it set by Contrast (1–5, opacity 0.15–0.55).
  Plain glass washes out over light wallpapers.
- **Fill.** White at 95%. The icon sits at its left edge: speaker with waves, slashed speaker when muted, headphones,
  or sun. The icon is partly cut out of the fill, so the glass tints it.
- **Number.** Optional ("43"), right-aligned, rounded semibold, white at 80%.
- **Bordered.** A white edge at 30%, 1 pt, drawn *inside* the glass content.
- **Interactive glass** while Click & drag is on.
- **Motion.**
  - The level glides (`.smooth`).
  - Icon changes use the symbol replace effect.
  - The pill materializes in with a spring and glides out.
  - Pressing past an end gives a liquid squash.
  - Minimize springs the pill down to an 8 pt slim bar.
- **Gotchas.** See `tasks/lessons.md`:
  - glass in a container hides outside overlays;
  - `.numericText` leaks;
  - `--snapshot` can't render glass.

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
- [x] AirPods show their own glyph (AirPods Pro 3 checked live: model UID `2027 4c`, `airpods.pro.gen3`).
- [x] AirPods listening mode through `'lstm'`: Noise Cancellation and back, confirmed by ear, held while playing
      (probe tool, 2026-12-10).
- [ ] The Sound panel's Listening Mode row on real AirPods: each mode, Adaptive's value, and a change made on the
      AirPods showing in the open panel (checked on the M1 only with `--demo-airpods`).
- [ ] Other headphones show the headphones icon; switching back to the speakers shows speaker waves.
- [x] Device banner on output switches: Rings and Compact, battery from `system_profiler` (AirPods Pro 3 checked
      live, buds and case), morph into the pill on a key press, nothing while paused, speakers optional.
- [x] Island mode on the MacBook Pro's floating camera cutout (59 pt, centred at x = 756): level wings and banner,
      captured live; lines up with the real cutout (confirmed by the user, 2026-11-28).
- [x] Low battery alert (rings and compact, bottom and island) via `--demo-banner low-battery`; thresholds unit-tested.
- [ ] Low battery alert on a real pair draining past 20 %.
- [x] Charging banner: plug-in ("Charging · 1 h 25 min until full", or "Plugged In · Charging on hold" at the charge
      limit) and unplug ("On Battery · 3 h 10 min left", or "About … left" from the live current draw), bottom and
      island, Rings and Compact, via `--demo-power plugged|unplugged`. Real plug cycles reach Slide (IOKit).
- [x] The charging banner on a real plug-in and unplug, seen by the user at the bottom (2026-11-30).
- [x] Times on real plug-ins and unplugs: learned currents right after a change, macOS's or the live figure after (confirmed 2026-12-01).
- [x] Microphone: ⌃⌥M mutes/unmutes with the pill (tested by the user), external mutes show it too, crossed-out
      mic in the menu bar while muted. Caps Lock pill on/off. Both at the bottom; island captured earlier on the
      built-in screen only (it falls back to the bottom pill on screens without a cutout).
- [x] Scroll on the menu bar icon (sideways or up/down, continuous, one trackpad bump at each end); direction and
      sensitivity tuned with the user on the trackpad, natural scrolling off. Untested: natural scrolling on, a mouse wheel.
- [ ] Device banner with non-Apple Bluetooth headphones (single battery key not seen on real hardware yet).
- [x] Menu bar icon follows the volume and mute; Show in menu bar hides it. Hidden, Slide keeps working and
      relaunching opens Settings.
- [ ] Brightness keys change the built-in screen and show the sun pill.
- [ ] The Control Center volume slider also shows the pill.
- [ ] Settings: show value, bordered, contrast, size, minimize after N, click & drag, launch at login, Pause.
- [x] Settings window: launching Slide again opens it. Both tabs size to their content, presets and the preview
      follow setting changes, and a Custom card appears for other combinations (checked with captures).
- [ ] Settings by hand: clicking presets, dragging the preview pill, Show on Screen, the Glass picker, switching
      tabs, and memory dropping back after the window closes.
- [x] The live glass pill reads well over white, colourful and dark backgrounds (`screencapture` of the live pill;
      `--snapshot` is only an approximation).
- [ ] The motion feels smooth: appear, level glide, hide, rubber band, and minimize.
- [ ] Idle cost after 5 min hidden: `top -pid $(pgrep -x Slide)` shows 0% CPU and memory stays flat. The hosting view
      is removed while the pill is hidden; see `tasks/lessons.md`.
- [x] Memory stays flat after 30 quick volume changes (`footprint -p`). It was 23 MB on 2026-11-28.

## macOS 27's own island (MenuBarAgent)
- macOS 27 draws its notch HUDs inside **MenuBarAgent** (the process that draws the menu bar), not OSDUIHelper:
  - **CenterHUD:** the AirPods volume capsule, plus its Live Activities.
  - **Control Center "system banners":** the charging banner, the low battery banner, and the AirPods-connected
    and AirPods low-battery indicators.
  - Neither appears as a window in `CGWindowListCopyWindowInfo`.
- **Keys:** Slide hides macOS's HUD for the keyboard keys by consuming them in its event tap. Volume changes from the
  AirPods, and plugging in, go straight to macOS.
- **`DisableCenterHUD`, a hidden MenuBarAgent setting, turns the CenterHUD off.** On this Mac it hid the AirPods
  volume capsule; it doesn't hide Control Center's banners. The user chose to keep it on.
  - Set with `defaults write com.apple.MenuBarAgent DisableCenterHUD -bool true`, then `killall MenuBarAgent`.
  - On its next launch MenuBarAgent logs "Migrating preference DisableCenterHUD … to protected container" and
    copies it, **once**, into `~/Library/Group Containers/com.apple.MenuBar`, which only Apple processes can write.
    Writing `false` afterwards and restarting did not migrate, and the capsule stayed off.
  - **Undo, untested:** delete the key (`defaults delete com.apple.MenuBarAgent DisableCenterHUD`) and the
    protected copy in that group container (macOS asks the user's permission to touch it), then `killall MenuBarAgent`.
  - Not mentioned in the README, because of that one-way step.
- **Control Center's charging banner can't be covered:** test windows at levels 101, 1000, 1500, 2000 and 2500
  over it were all hidden while it showed (2026-11-30). So in Island position macOS's banner can show next to
  Slide's, and in Bottom position it shows at the notch.
- **…nor switched off, as far as found:** internally it's the *low battery* banner (`LowBatterySystemBannerContent`,
  logged as "show low battery banner … level: 0.8" on plug-in).
  - Control Center's internal `CenterSystemBanners` (`com.apple.controlcenter`, ordinary preferences, no
    protected-store move) had no effect on it. It was reverted with `defaults delete` plus `killall ControlCenter`,
    and the undo was checked.
  - `ShowLowBatteryNotification` is the classic notification, not this banner.
  - `BatteryWarningsDisabled` would silence the Mac's real low-battery warnings, so it wasn't tried.

## AirPods controls and High Stereo (probes 2026-12-10, macOS 27.2, AirPods Pro 3)
- **The `AVOutputDevice` route is closed.** It has getters and setters for listening mode, head-tracked spatial audio and
  conversation detection, but `AVOutputContext.sharedSystemAudioContext` is nil, and a discovery session finds 0 devices,
  even in a Developer ID-signed app with a run loop. Treat it as entitlement-gated.
- **The `AADeviceManager` route is closed** (AudioAccessoryServices, what Control Center uses). `activateWithCompletion:`
  fails: `BTErrorDomain -71168 kMissingEntitlementErr (Missing entitlement 'com.apple.AudioAccessoryServices')`. Its
  `AADeviceConfig` has `listeningMode`, `spatialAudioMode` and `conversationDetectConfig`, but only for entitled processes.
- **The IOBluetooth route is dead.** `IOBluetoothDevice.listeningMode` / `setListeningMode:` respond, but the getter
  always returns 0, and setting 2 (Noise Cancellation) reports success without the AirPods changing (confirmed by the
  user's ears). It's the old NoiseBuddy route.
- **The CoreBluetooth route is closed.** `CBController` / `CBDiscovery` `activateWithCompletion:` fails with
  `CBErrorDomain -71168` (missing entitlement).
- **The raw AirPods protocol (AAP over L2CAP PSM 0x1001) is a dead end too** (2026-12-10).
  - **IOBluetooth:** `openL2CAPChannelSync/Async` reaches the AirPods (bluetoothd logs "Classic Channel connected …
    result: 0x0"). But IOBluetooth's shim deallocates its own `IOBluetoothL2CAPChannel` right after the request, so
    CoreBluetooth closes the fresh channel 1 ms later (reason 1818). The sync call also returns a false 0xe00002bc.
  - **CoreBluetooth directly:** the channel stays open through `IOBluetoothDevice.classicPeer` (a `CBClassicPeer`),
    `connectL2CAPCallback`, `openL2CAPChannel:` with PSM 0x1001, and the public `CBL2CAPChannel` streams.
    - It sent LibrePods' handshake, features (`… 4D 00 FF …`), notification request (`… 0F 00 FF FF FE FF`) and
      listening-mode commands (`04 00 04 00 09 00 0D 02|03 00 00 00`).
    - **No byte came back in 12 s, and the AirPods ignored the mode commands**, tested twice and confirmed by ear.
    - bluetoothd runs the protocol in-stack ("Stack.AAP … still have connection … cid=…") and holds the only session
      the AirPods serve.
- **Conclusion for those routes:** none of them reads or sets Listening Mode, Spatial Audio or Conversation Awareness
  from a Developer ID app on macOS 27. **Listening Mode works through the Bluetooth audio driver instead (next bullet).**
- **Listening Mode: BTAudioHALPlugin's property `'lstm'` works** (found and tested 2026-12-10, AirPods Pro 3).
  - The AirPods output device declares about 90 custom properties (selector `'cust'`, a list of
    `{selector, data type, qualifier type}`); `'btfo'` is one of them. `'lstm'` is a `UInt32`, global scope, settable:
    1 Off, 2 Noise Cancellation, 3 Transparency, 4 Adaptive (the AirPods protocol's values). 3 and 2 are confirmed
    against macOS's AirPods menu and by ear; 1 and 4 come from the protocol.
  - Writing 2 switched the AirPods to Noise Cancellation (confirmed by the user's ears). It read back within 0.3 s and
    held for 30 s **while audio played**, unlike `'btfo'`. The property listener fired at once, both ways. High-quality
    mic mode and Instant mic were on at the time. Writing 3 put Transparency back.
  - The driver passes it on to bluetoothd (`kBTAudioMsgPropertyListenMode`), which holds the entitlements Slide
    lacks. It's the same path as `'btfo'`.
  - `'lsms'` (`UInt32`, read-only) reads 7 while macOS's menu offers Transparency, Adaptive and Noise Cancellation.
    Slide reads it as one bit per mode from Noise Cancellation up (`ListeningMode.offered`); other models are unchecked.
  - Not tried yet: whether other custom properties on that list cover Conversation Awareness or Spatial Audio.
- **Side effect while probing:** the default output flipped between the AirPods and the speakers six times
  (coreaudiod "Default output Route changed") while a probe opened and closed AAP channels and another session
  switched outputs. Don't run audio-routing tests in parallel.
- **High Stereo HFP:** BTAudioHALPlugin's property `'btfo'` (global scope) on both AirPods audio devices, input and output.
  - It's readable and settable, and its value is a CFDictionary `{kBluetoothAudioDevicePropertyFormat = 1}`. Read it as
    an `Unmanaged<CFTypeRef>` (8 bytes); a 4-byte read fails with `'!siz'`.
  - The third-party app Airband holds it at 1 while it runs (and sets 0 when it quits), so Slide and Airband must not
    both drive it.
  - **Write it on the output device only.** `{kBluetoothAudioDevicePropertyFormat = 1}` works there; the input device
    rejects the write but follows.
  - **Measured with a silent IOProc holding the AirPods mic** (Airband's "instant mic" trick; it needs Microphone
    permission):
    - High Stereo on: the output stays at 48 kHz, 2 channels, and the mic runs at 48 kHz.
    - High Stereo off: the output drops to 24 kHz while the mic is open, and comes back to 48 kHz after.
  - **It only takes while the output is idle.** Set to 1 while audio plays, it reads 1 at first, then the driver drops
    it back to 0 within seconds. So engage when `DeviceIsRunningSomewhere` on the output is 0, or pause playback first.
  - **Treat nominal rates as stale** for a moment after a change; re-read them after the next property notification.
- **Slide's engine, tested on real AirPods Pro 3 (2026-12-10, build 5545863):**
  - Turning on High-quality mic mode while idle: mode 1, output 48 kHz stereo, AirPods mic 48 kHz (24 kHz before).
  - With Instant mic on and music playing, the mic is open and the output stays 48 kHz stereo.
  - Quitting Slide (a real quit, not `pkill`) puts the mode back to 0 and the mic to 24 kHz. Launching Slide again
    switches it back on.
  - The macOS mic indicator (in the notch island on macOS 27) shows all the time while Instant mic is on. That's
    the system's privacy indicator; no app can hide it.
  - Instant mic needs the `com.apple.security.device.audio-input` entitlement (hardened runtime). Without it, macOS
    refused without asking and the switch flipped back.
  - Slide switches off only a mode it owns: one it switched on, or one it finds on while the setting is on (left by a
    copy that crashed or was killed; `QualityPolicy.adoptsExistingMode`). By the code, before that rule a reinstall
    through the old `pkill` left the mode on, and the panel's switch then wrote nothing when turned off (not seen on
    hardware). A mode found on while the setting is off is still left alone.

## Battery time estimates
- **IOKit's power-source API:** while a charge limit is set, its `Time to Full Charge` stays `-1`, and `pmset` says
  "(no estimate)" at first.
- **The battery's own figures:** AppleSmartBattery's `AvgTimeToFull` / `AvgTimeToEmpty` usually have a value
  (65535 while unknown), but the time to full counts to 100 %.
- **The charge limit:** powerd keeps it in `/Library/Preferences/com.apple.powerd.charging.plist` (readable by every
  user), as a keyed archive of `ChargeCtrlPolicy` objects. An active one has `soclimit` (80 here) and
  `terminated == false`. `ChargeLimit.read()` parses it; no public API exposes it.
- **What the banner shows:**
  - under a limit: "About 20 min until 80 %", from the charging current;
  - otherwise: macOS's time to full, else the battery's;
  - on battery: macOS's time left, else the battery's, else Slide's own estimate from the current draw.
  - It reads the battery each second while it shows, because the current settles after plugging in without
    IOKit posting a change.
- **The first seconds after plugging in or out:**
  - The charging current takes 10 s or more to ramp up.
  - Right after unplugging, the gauge still shows the charger's current and a stale average time to empty.
  - Times worked out then are badly wrong; seen live: "16 h 35 min until 80 %", "15 h 49 min left".
  - So within 60 s of a change, the banner uses **learned** currents instead. `PowerRates` keeps a running
    average of settled readings, saved as `learnedChargingCurrent` / `learnedDischargingCurrent` in Slide's
    defaults. macOS's own estimates are still used whenever it gives one (it withholds them until they're sound).

## Known open points
- The minimize threshold slims the pill on change N+1. Change `Level.swift` to `>=` if it should happen on change N.
- The pill only shows for brightness changes made with the keys, not for auto-brightness.
- The brightness keys always control the built-in display. An external monitor stays with BetterDisplay.
- Release: once tested, run `Scripts/release.sh` (notarized zip + DMG), then create a GitHub release.
- **Sound panel: no AirPlay targets yet** (checked 2026-12-10 on the M1, which sees an AirPlay TV). Apple's Sound
  menu and System Settings list AirPlay speakers and TVs, but CoreAudio has no device for one until it's selected, so
  the panel's list (built from CoreAudio) leaves them out. Research (2026-12-10): no public API both lists targets by
  name and makes one the system output. `AVRouteDetector` only says whether routes exist. Bonjour (`_airplay._tcp`)
  could list names but not select them, and costs a Local Network prompt. `AVRoutePickerView` with `player = nil` is
  the only public picker. Whether it switches system audio is untested; one forum report (FB13521393) says it doesn't.
  A probe app for it is built on the M1 (`~/remote-work/airplay-probe`) but not run: it needs the owner to click the
  TV over Screen Sharing.
- **The panel's checks run on the M1** (see CLAUDE.md). It runs with its lid closed, but Screen Sharing gives it a
  display that reports as the active built-in one, so the brightness slider shows there; a closed-lid Mac with an
  external monitor doesn't get it.

## Map of the code
| File | Role |
|---|---|
| `Slide/App/SlideApp.swift` | `@main` (plain AppKit), `--snapshot`; relaunching opens Settings |
| `Slide/App/SlideController.swift` | Keys → controllers → HUD, plus the pass-through rules; `VolumeStatus` for the menu bar |
| `Slide/App/MenuBarController.swift` | `NSStatusItem` with the live icon and the menu; added or removed by Show in menu bar |
| `Slide/App/MenuBarIcon.swift` | The speaker-and-bar template icon, drawn per volume step |
| `Slide/Keys/MediaKeyTap.swift` | CGEventTap on NSSystemDefined, Accessibility monitor |
| `Slide/Audio/VolumeController.swift` | CoreAudio volume, mute, device identity, change listeners |
| `Slide/Model/AudioOutput.swift` | Speakers / headphones / which AirPods (tested); `DeviceInfo`, `BannerRule` |
| `Slide/Audio/DeviceBattery.swift` | Battery of Bluetooth audio from `system_profiler -json` (no permission prompt) |
| `Slide/HUD/DeviceBannerView.swift` | The device banner: Rings or Compact, same glass as the pill |
| `Slide/AppIcon.icon` | App icon (Icon Composer): glass pill with Slide's own speaker drawing (safe to publish) over indigo glows |
| `Slide/Model/LowBatteryTracker.swift` | When the low battery alert fires (20 %, 10 %, re-arm above 25 %), tested |
| `Slide/Model/IslandGeometry.swift` | The camera cutout from the menu bar areas macOS reports, tested |
| `Slide/HUD/IslandView.swift` | Island mode: a black shape that opens out of the cutout (level wings or banner) |
| `Slide/Model/ScrollMapper.swift` | Scroll on the menu bar icon: direction, axis lock, sensitivity (tested) |
| `Slide/Audio/MicrophoneController.swift` | Mutes the default input (device mute, else input volume), watches it |
| `Slide/Keys/HotKey.swift`, `Slide/Keys/CapsLockMonitor.swift` | Global mute shortcut (Carbon); Caps Lock changes |
| `Slide/Model/StatusState.swift` | Status pill states, mute strategy, shortcut presets (tested) |
| `Slide/HUD/StatusPillView.swift` | The Caps Lock / microphone pill at the bottom (the island has its own) |
| `Slide/Model/PowerState.swift` | Charging / on battery: phases, titles, time text, Slide's time-left estimate (tested) |
| `Slide/Power/PowerMonitor.swift` | IOKit power sources (plug, unplug, live updates) and AppleSmartBattery's current draw |
| `Slide/HUD/DeviceBannerView.swift` | `BannerLayout` shared by the device banner and the power banner (`PowerBannerView`) |
| `Slide/Settings/IndicatorsSettings.swift` | Indicators tab: mute shortcut, menu bar mark, Caps Lock pill, preview |
| `Slide/Settings/DevicesSettings.swift` | Devices tab: live banner preview (your AirPods' real battery, or a sample), Rings / Compact cards |
| `Slide/Display/BrightnessController.swift` | DisplayServices via dlopen, built-in display only |
| `Slide/HUD/HUDController.swift` | Non-activating panel; the hosting view exists only while the pill shows |
| `Slide/HUD/PillView.swift` | The pill design and its animations |
| `Slide/Model/Level.swift` | Pure logic (steps, clamping, rubber band, minimize, key decoding) |
| `Slide/Model/PillPreset.swift` | Style presets (Frosted, Smoked, Midnight, Clear, Minimal) and matching |
| `Slide/Model/Preferences.swift` | Setting keys and defaults, including Glass (Regular / Clear) |
| `Slide/Settings/SettingsWindowController.swift` | AppKit window with toolbar tabs; its content exists only while open |
| `Slide/Settings/AppearanceSettings.swift` | Live preview, preset cards, Customize |
| `Slide/Settings/PreviewStage.swift` | Preview backgrounds; reads the bottom-centre crop of the wallpaper |
| `Slide/Settings/GeneralSettings.swift` | Startup, keys, pill behaviour, Accessibility |
| `Slide/Panel/PanelController.swift` | The Sound panel: glass `NSPanel` under the status item; its views exist only while open |
| `Slide/Panel/SoundPanelView.swift`, `PanelDesign.swift` | Panel sections (Sound, Output, AirPods, Microphone, quick actions, footer) and their components; `PanelLinks` (System Settings pages) |
| `Slide/Panel/SoundPanelModel.swift`, `PanelPrefs.swift` | What the panel shows and does; an observable mirror of the settings it toggles |
| `Slide/Audio/AudioDevices.swift`, `Slide/Model/OutputDevice.swift`, `InputDevice.swift` | Output and input lists from CoreAudio, default device switching (tested) |
| `Slide/Audio/HighStereo.swift`, `Slide/Model/QualityPolicy.swift` | AirPods High Stereo through `'btfo'`: when to engage and release (policy tested) |
| `Slide/Audio/ListeningModeControl.swift`, `Slide/Model/ListeningMode.swift` | AirPods listening mode through `'lstm'`: read, set and follow it; which modes to offer (tested). `--demo-airpods` shows a pretend pair |
| `Slide/Audio/InstantMic.swift`, `Slide/Audio/InputMeter.swift`, `Slide/Model/LevelMeter.swift` | The silent AirPods mic stream; the panel's level meter (IOProc) and its maths (tested) |
| `Slide/Model/AudioQuality.swift` | Quality badges, status captions, idle options (tested) |
| `Slide/Settings/AirPodsSettings.swift` | AirPods tab: High-quality mic mode, Instant mic, when they switch off |
| `Slide/Model/PanelChangeGuard.swift` | Keeps Slide's own pill and banner quiet for changes made in the panel (tested) |
| `SlideTests/LevelTests.swift`, `PresetTests.swift`, `AudioOutputTests.swift` | Swift Testing suites |
