# Wink

A personal macOS menu bar app: Keep Awake (also with the lid closed), a Hand
Mirror style camera mirror, display brightness, and hiding menu bar icons.
Made for one person, not for the App Store: it uses private Apple calls for
monitor brightness and the lock screen.

The project note isn't in personal-os yet. When it is, read
`~/Documents/Projects/personal-os/projects/Wink/Wink.md` before starting.

## Build and test

```bash
xcodegen generate
xcodebuild -project Wink.xcodeproj -scheme Wink -configuration Debug -derivedDataPath build build
xcodebuild -project Wink.xcodeproj -scheme Wink -derivedDataPath build test
```

- `project.yml` is the source of truth; regenerate `Wink.xcodeproj` after
  adding files.
- Swift 6 with main-actor isolation by default. Mark pure logic `nonisolated`
  so it can be tested.
- `Wink --check` prints what the Mac reports (power, displays, cameras) and
  changes nothing. Debug builds also have `--snapshots <folder>` (renders
  Settings) and `--tour <folder> <steps>` (drives the running app).
- The tests never touch real settings: they use throwaway settings files.

## Hard rules

- Wink must never leave the Mac unable to sleep. Anything that disables sleep
  (`pmset disablesleep`) goes through `LidGuard`, whose helper process switches
  it back on if Wink quits or crashes.
- The lid-closed setup only ever allows `pmset -a disablesleep 1` and `0`.
  Don't widen that sudo rule.
- The mirror shows the picture only: no buttons on it. Its options live in its
  right-click menu and in Settings.
- Prefer system controls (NSMenu, Form, NSSwitch) over custom-drawn ones.
- No Claude co-author or "Generated with" lines in commits or PRs.
