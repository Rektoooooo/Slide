# Slide – plan

Full plan: tasks/PLAN.md. Handoff for a new session: HANDOFF.md.

- [x] Scaffold: project.yml, app + test targets, Scripts/install.sh, Scripts/release.sh, README
- [x] Level logic (step grid, clamp, rubber band, minimize counter, key decoding) + tests
- [x] MediaKeyTap (consume handled keys, pass the rest through, re-enable on timeout)
- [x] VolumeController (CoreAudio volume/mute, device + change listeners, headphones detection)
- [x] BrightnessController (DisplayServices, built-in display only)
- [x] HUDPanel (non-activating, above Dock, content torn down when hidden)
- [~] PillView design (snapshot matches; on-screen check pending) matched to tasks/reference/*.png via --snapshot
- [x] Minimize after N, click & drag, settings window, launch at login, Accessibility flow
- [ ] Verify: tests, snapshots, real keys (no system pop-up), idle 0 % CPU, user sign-off

## Review

- 2026-11-28: built and unit-tested (12 tests); snapshot tuned to the references; installed once on the old Mac.
  Code written but never run against real keys (old Mac's screen is broken; Accessibility never granted).
  Continue on the new Mac with HANDOFF.md.
