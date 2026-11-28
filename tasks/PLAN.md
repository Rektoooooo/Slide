# Slide: a volume & brightness HUD replacement

> 2026-11-28: the look described below (blur + 0.3 radius, matched to the references) has been replaced by Liquid
> Glass. The current spec is in HANDOFF.md under "The target design".

## Context
MediaMate (which replaced the macOS volume/brightness pop-ups) crashes at launch on macOS 27.2 (missing private SwiftUI symbol, open upstream issues #133/#137/#138/#141, no fix). We build our own menu bar app, **Slide**, from scratch: it intercepts the volume/brightness/mute keys, changes the level itself, suppresses the system pop-up, and shows its own pill HUD matching the user's reference screenshots (iOS-style pill) 1:1. Own code only, SF Symbols for icons, nothing taken from MediaMate's binary.

Reference look (images 3–5 in chat):
- Pill near the bottom centre of the screen, just above the Dock.
- Left part = level fill, warm off-white (~#ECEAE7), icon on its left (speaker / headphones / sun) in a wallpaper-tinted colour (the backdrop shows through the icon).
- Right part = the empty track: blurred wallpaper, darkened ("Contrast").
- Optional value number ("43") right-aligned in the track, rounded semibold, translucent white.
- Thin light outline ("Bordered"). Corner radius ~30% of height (continuous).
- Screenshots came from Twitter, so the scale is unknown: default **200×38 pt** (matches the settings preview at 2x) plus a Size setting; tuned side by side with snapshots.

## Project
New repo `~/Developer/Slide`, same setup as Airflow (`~/Developer/Airflow/project.yml`, `Scripts/install.sh`, `Scripts/release.sh`, `tasks/`): XcodeGen, Swift 6 strict concurrency, macOS 26, `LSUIElement`, bundle `dev.sebkucera.Slide`, team PH3V9JYRDW (Apple Development for Debug, Developer ID + `--timestamp` for Release). `tasks/todo.md` + `tasks/lessons.md` from the start.

## Components
- `Slide/App/SlideApp.swift` – `@main`; `MenuBarExtra` (menu style: Settings…, Pause Slide, Quit) + `Settings` scene. Starts the controllers; asks for Accessibility (AXIsProcessTrustedWithOptions) and starts the tap once trusted (polls until then).
- `Slide/Keys/MediaKeyTap.swift` – `CGEvent.tapCreate` (session, head insert) on `NSSystemDefined` (type 14, subtype 8). Decodes `data1` (key = bits 16–31, down = 0xA, repeat bit). Handles sound up/down (0/1), mute (7), brightness up/down (2/3). Consumes the event (returns nil) when we handled it, so macOS neither changes the level nor shows its pop-up; passes it through when we can't handle it (output device without volume control, no built-in display, Option-only = open Sound/Display settings like macOS). Re-enables itself on `tapDisabledByTimeout/UserInput`.
- `Slide/Audio/VolumeController.swift` – CoreAudio: default output device, `VirtualMainVolume` get/set, mute; listeners for default-device and volume/mute changes (so changes from Control Center or other apps also show the pill). Steps of 1/16, Option+Shift = 1/64 (macOS behaviour). Headphones icon when the built-in data source is headphones or the transport is Bluetooth/USB.
- `Slide/Display/BrightnessController.swift` – `dlopen` DisplayServices (`DisplayServicesGetBrightness/SetBrightness/CanChangeBrightness`, verified present on this Mac) for the built-in display only (`CGDisplayIsBuiltin`); external monitors pass through (BetterDisplay keeps handling them).
- `Slide/HUD/HUDPanel.swift` – borderless non-activating `NSPanel`, `.statusBar` level, all Spaces + full-screen auxiliary, on the screen with the mouse, centred above the Dock (`visibleFrame.minY` + margin). Ignores the mouse unless Click & drag is on. **Content is removed when hidden** (Airflow lesson: hidden views keep rendering) – the hosting view only exists while the pill shows.
- `Slide/HUD/PillView.swift` – the design: backdrop (`NSVisualEffectView` blur) + black overlay by Contrast (1–5); fill rect drawn on top with the icon cut out (`destinationOut`) so the icon takes the wallpaper tint; number masked so the part over the fill is tinted, the part over the track is translucent white; optional 1 px white outline. Animations: appear spring (fade + scale 0.94→1), level spring, slight rubber-band stretch when pressing past 0/100, fade out after 1.5 s idle (longer while dragging).
- Minimize after N changes – after N presses in one showing (default 4) the pill springs to a slim bar (no icon/number) and stays slim until it hides. Exact slim look tuned with the user.
- Click & drag – while visible, drag along the pill sets the level; keeps it on screen while dragging.
- `Slide/Settings/SettingsView.swift` – Launch at login (`SMAppService.mainApp`), Show value, Click & drag, Minimize + after N, Contrast 1–5, Bordered, Size, Brightness on/off, Accessibility status + "Open Settings" button.
- `Slide/Model/Level.swift` – pure logic (step math snapped to the 1/16 grid, clamping, rubber-band, minimize counter, key decoding) → unit-tested.
- Debug flag `--snapshot <out.png>` renders the pill over a sample wallpaper (blurred image instead of the live material) at the reference values (43 % with number, headphones, brightness) for side-by-side comparison with the screenshots.

## Execution
Delegate scaffolding + controllers to a `worker` with this plan; I review, then do the PillView design tuning myself against the screenshots.

## Verification
1. `xcodebuild test` – key decoding, step/clamp math, minimize counter.
2. Snapshots vs images 3/4/5 side by side; iterate until proportions, colours, radius, number and icon placement match.
3. Install (`Scripts/install.sh`), grant Accessibility, then press keys: system pop-up never appears; `osascript -e 'output volume of (get volume settings)'` follows the pill; mute/unmute; AirPods → headphones icon; brightness changes on the MacBook screen and passes through on the external monitor; Control Center slider also shows the pill.
4. Idle cost: `top`/`footprint` after 5 min hidden → 0 % CPU, stable memory.
5. User checks the look on screen and signs off.
