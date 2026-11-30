<p align="center">
  <img src="docs/icon.png" width="128" alt="Slide's app icon: a glass volume pill">
</p>

<h1 align="center">Slide</h1>

<p align="center">
  The volume and brightness pop-ups, redone in Liquid Glass.<br>
  A small menu bar app for macOS 26 and later.
</p>

<p align="center">
  <a href="https://github.com/Rektoooooo/Slide/releases/latest"><b>Download the latest release</b></a>
</p>

<p align="center">
  <img src="docs/welcome.png" width="652" alt="Slide's welcome window, with the glass pill over an indigo background">
</p>

## What it does

- **A glass pill instead of the system pop-up.** The volume and brightness keys show a Liquid Glass pill just above
  the Dock. It glides with every press, and you can drag along it to set the level.
- **It knows what's playing the sound.** AirPods, headphones and speakers each get their own icon. When AirPods or
  Bluetooth headphones connect, a banner shows their battery, buds and case, and warns you at 20 % and 10 %.
- **Island mode.** On a MacBook Pro with a camera notch, the HUD can grow out of the notch instead.
- **Microphone mute from anywhere.** ⌃⌥M mutes and unmutes the mic in any app, with a crossed-out mic in the menu bar
  while you're muted. There's a Caps Lock pill too.
- **A charging banner.** Plugging in shows the battery and the time until full; unplugging shows how long the
  battery will last.
- **A live menu bar icon** that follows the volume. Scroll on it to change the volume.
- **Make it yours.** Five styles (Frosted, Smoked, Midnight, Clear, Minimal), or your own glass, contrast, size and
  border, previewed live in Settings.

<p align="center">
  <img src="docs/settings.png" width="546" alt="The Appearance settings: a live preview of the pill and the five style presets">
</p>

## Install

1. Download the DMG from the [latest release](https://github.com/Rektoooooo/Slide/releases/latest).
2. Open it and drag Slide to Applications.
3. Open Slide. The welcome window walks you through the rest, including the one permission it needs.

Slide needs **macOS 26 or later on a Mac with Apple silicon**. It's signed with a Developer ID and notarized by Apple.

## Why it asks for Accessibility access

Slide needs it to catch the volume and brightness keys before macOS shows its own pop-up. It uses it only for its
own keys, the Caps Lock pill and scrolling on its menu bar icon.

Slide makes no network connections and collects nothing. Everything stays on your Mac.

## Using it

| | |
|---|---|
| Volume and brightness keys | Show the pill. Hold Option+Shift for quarter steps. |
| Drag along the pill | Sets the level. |
| Scroll on the menu bar icon | Changes the volume. |
| ⌃⌥M | Mutes or unmutes the microphone. ⌃⌥⌘M and ⌥⇧M are available in Settings. |
| Open Slide again | Opens Settings, which helps when the menu bar icon is hidden. |

Settings has four tabs:
- **Appearance:** position, style and the pill's look.
- **Devices:** the connect banner and the low battery alert.
- **Indicators:** the microphone and Caps Lock pills.
- **General:** launch at login, the menu bar icon, haptics and pausing Slide.

## Build from source

You need Xcode 26 or newer and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/Rektoooooo/Slide.git
cd Slide
xcodegen generate
```

The project is signed with the author's team. To build without it, sign ad hoc:

```bash
xcodebuild -project Slide.xcodeproj -scheme Slide -configuration Release -derivedDataPath build \
  CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= OTHER_CODE_SIGN_FLAGS= build
open build/Build/Products/Release/Slide.app
```

Run the tests with:

```bash
xcodebuild test -project Slide.xcodeproj -scheme Slide -destination 'platform=macOS'
```

An ad hoc build gets its own Accessibility entry: grant it again after each rebuild.

Slide is written in Swift 6 with strict concurrency. It uses SwiftUI for the views and AppKit for the panel and the
menu bar. The volume and the microphone go through CoreAudio, and the keys through a `CGEventTap`.

## License

[MIT](LICENSE) © 2026 Sebastián Kučera. Slide isn't affiliated with Apple.
