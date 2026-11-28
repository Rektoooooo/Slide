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
