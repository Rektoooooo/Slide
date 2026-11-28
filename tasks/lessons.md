# Lessons

Patterns to avoid repeating, added after corrections and failures.

## Tear views down while hidden (from Airflow, 2026-11-27)
A hidden window's SwiftUI/SceneKit content keeps rendering. Airflow reached 4.9 GB and 25 % CPU that way.
**Rule:** the HUD's hosting view exists only while the pill is on screen.
