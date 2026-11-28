# Slide – plan

Full plan: ~/.claude/plans/concurrent-plotting-allen.md

- [ ] Scaffold: project.yml, app + test targets, Scripts/install.sh, Scripts/release.sh, README
- [ ] Level logic (step grid, clamp, rubber band, minimize counter, key decoding) + tests
- [ ] MediaKeyTap (consume handled keys, pass the rest through, re-enable on timeout)
- [ ] VolumeController (CoreAudio volume/mute, device + change listeners, headphones detection)
- [ ] BrightnessController (DisplayServices, built-in display only)
- [ ] HUDPanel (non-activating, above Dock, content torn down when hidden)
- [ ] PillView design matched to tasks/reference/*.png via --snapshot
- [ ] Minimize after N, click & drag, settings window, launch at login, Accessibility flow
- [ ] Verify: tests, snapshots, real keys (no system pop-up), idle 0 % CPU, user sign-off

## Review
