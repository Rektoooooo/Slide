# Slide

Native macOS 26+ menu bar app (Apple silicon, `LSUIElement`) that replaces the system volume and brightness pop-ups with a Liquid Glass pill HUD. It also shows device, charging and low-battery banners, mic mute and a Caps Lock pill. Bundle id `dev.sebkucera.Slide`.

## Build / run / test
- `xcodegen generate` creates `Slide.xcodeproj` (git-ignored) from `project.yml`: run it after a clone and after editing `project.yml`.
- `xcodebuild test -project Slide.xcodeproj -scheme Slide -destination 'platform=macOS'`: unit tests (`SlideTests`, Swift Testing). The gate for any logic change.
- Build without the owner's signing: `xcodebuild -project Slide.xcodeproj -scheme Slide -configuration Release -derivedDataPath build CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= OTHER_CODE_SIGN_FLAGS= build` (app in `build/Build/Products/Release/Slide.app`).
- `Scripts/install.sh` builds the last commit (not the working tree) and installs it to `/Applications/Slide.app`; it needs the Developer ID certificate.
- Debug flags: `--snapshot <path>`, `--demo-banner low-battery|connected`, `--demo-power plugged|unplugged`, `--onboarding <step>` (welcome, access, look, extras, done), and for the Sound panel `--open-panel [light|dark]`, `--keep-panel-open`, `--cycle-panel N` (for `footprint`), `--demo-airpods` (a pretend pair's listening mode; writes nothing). All of these show UI: M1 only. Read `Slide/App/SlideApp.swift` before launching with any other flag.
- Anything visual: check the real running app with `screencapture`. `--snapshot` cannot render glass.
- **HARD rule: UI and e2e checks run on the M1 build server, never on the owner's Mac.** That covers captures,
  clicks, posted events, and opening or closing the panel or Settings (`ssh m1`; see `~/.claude/m1-server.md`). Here,
  only builds, unit tests and read-only probes. A check that needs this Mac's hardware (its AirPods, its notch) needs
  the owner's OK first, as one short step.

## Stack and skills
Swift 6 with `SWIFT_STRICT_CONCURRENCY: complete`, macOS 26.0, Xcode 26+. Plain AppKit entry point, SwiftUI views, `NSPanel` HUD, `NSStatusItem`. CoreAudio for volume and mic, `CGEventTap` for media keys, a Carbon hotkey, IOKit for power. Brightness uses the private DisplayServices framework via `dlopen`, which is why the app is unsandboxed. No Sparkle, no network access.
Skills: `swiftui-specialist`, `macos-menubar-apps`, `swift-concurrency`, `visual-verify`; `mac-release` for releases, `xctrace` for performance.

## Release
Bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml` and commit. `Scripts/release.sh` builds the last commit, signs with Developer ID, notarizes and staples, and writes `build/dist/Slide-<version>.zip` and `.dmg` (`SKIP_NOTARIZE=1` checks the build and DMG look only). It needs the `notary` notarytool profile (or `NOTARY_PROFILE`). The GitHub release is created by hand. Ask the owner before running the release script, creating the release, or touching signing.

## Gotchas
- Keep views out of memory while hidden: the HUD's hosting view exists only while the pill shows, Settings content only while its window is open. A hidden SwiftUI view keeps rendering.
- Liquid Glass: darken with a black layer above the glass (`.tint(.black)` lightens it), put the border inside the glass content, and never put `.blur`, `.compositingGroup` or `.drawingGroup` on a parent of the glass.
- No `.contentTransition(.numericText)` on the pill number: it leaked about 1.3 MB per change. After changing the pill's views, fire 30 quick `osascript -e 'set volume output volume N'` changes and check that `footprint -p` stays flat.
- Menu bar item: an `NSStatusItem` with the default autosave name `Item-0`; hide it with `removeStatusItem`, not `MenuBarExtra(isInserted:)`. A new name starts under the notch.
- Island panel: window level 27 (the menu bar is 26), and it must ignore the mouse. macOS reports only the cutout's left and right edges, not its height.
- Battery: `system_profiler SPBluetoothDataType -json -detailLevel basic` needs no permission prompt (IOBluetooth does), and its values are localized, so parse only the digits. IOKit's time to full stays -1 under a charge limit.
- Install or release only a build that printed `BUILD SUCCEEDED` and passes `codesign --verify`. A changed signature leaves stale Accessibility entries: `tccutil reset Accessibility dev.sebkucera.Slide`, with the owner's OK. Use `/usr/bin/log`, not zsh's `log` builtin.
- The repo is public, `tasks/` included: no real device names or addresses, no secrets, synthetic test fixtures only. `HANDOFF.md` is a dated status file, not rules.
