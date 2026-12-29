# Bellboy

A macOS menu bar app made of five parts: Sleepless (Keep Awake, also with the lid
closed), Afterglow (displays), Vanity (a Hand Mirror style camera mirror), Blink
(hiding menu bar icons) and Breeze (fans, only on Macs that have some). A free download on GitHub, never in the App Store: it uses
private Apple calls for monitor brightness, the lock screen, Blink and the invisible
screen.

## Layout

- `App/` is the host: the icon, the panel, Settings, links and shortcuts. It
  knows the parts only through the `BellboyModule` protocol (plus a few public
  calls on Sleepless and Vanity for links and the icon).
- `Packages/BellboyKit` has one module per part (`Sleepless`, `Afterglow`, `Vanity`, `Blink`,
  `Breeze`) and `BellboyCore`, which they share. A part depends only on BellboyCore, never on
  another part. Keep it that way. What one part notices and another may care about goes
  through `Surroundings` in BellboyCore (Afterglow's Night, for Breeze's quiet fans).
- `FanControl` holds the fans, sensors and safety rules that Breeze and its helper share.
  `Helper/` is that helper (`BellboyFans`), the only code that runs as root. Both depend on
  nothing else. Raise `FanWords.version` when the helper's behaviour changes, so Bellboy
  asks people to update the installed copy.
- The panel (`App/BellboyPanel.swift`) is what every click on the icon opens: a card
  per part (`panelCard()`), then one-press jobs as tiles (`panelTiles()`), then
  Settings and Quit. Parts build their cards from `BellboyCore/Panel.swift`, so it
  reads as one thing. Its look: neutral cards on the system's glass, and the
  bellboy's red only where he is keeping the Mac awake. Often-used things are one
  click, never in a submenu; a menu is only for the long tail (⋯, Resolution).
- Each part owns its settings class. The saved keys predate the split, so
  never rename them.
- The first-run setup (`App/Setup*.swift`) is five short screens on a fixed
  stage: hello, pick the parts, tiles for what they need, steps that only
  explain, done. A part says what it needs through `setupSteps()`: a step with
  a button becomes a tile whose switch flips by itself once it is allowed, a
  step without one gets its own screen. Keep it simple: one obvious next
  action (the only red thing), skipping always possible, plain words, and
  only what is still open is asked for.
- The setup's look: one colour (the bellboy's red) on calm neutral grounds,
  with its own controls in `App/SetupComponents.swift`, adapted from Tabbit's
  welcome tour (MIT, see `ACKNOWLEDGEMENTS.md`). The bellboy
  (`App/Bellhop.swift`) is a flat mark, not an illustration: he stays on every
  screen, walks between spots and says the words, so write them in his voice:
  "I", short and friendly, three lines of his bubble at most. No confetti,
  gradients in several colours, or cute clip-art: the user called those
  corny and "AI slop". Every animation must stay still with Reduce Motion on
  and must never block a button.

## Build and test

```bash
xcodegen generate
xcodebuild -project Bellboy.xcodeproj -scheme Bellboy -configuration Debug -derivedDataPath build build
swift test --package-path Packages/BellboyKit
```

- `Tools/release.sh` makes a download: a universal app in a disk image, signed with
  the same local identity, in `dist/`. Finder lays out the image's window (it asks
  once to be controlled): the background from `Tools/DiskImageArt.swift` in
  `Tools/DiskImage/`, the icons at the spots in its `DiskImageLayout`. Redraw the
  background when the bellboy or the setup's look changes. `--publish` tags `v<MARKETING_VERSION>` and
  publishes a GitHub release; raise `MARKETING_VERSION` and
  `CURRENT_PROJECT_VERSION` in `project.yml` and rewrite `Tools/whats-new.md` first. Releases aren't notarized (no
  paid Apple account), so they must always be signed with the same identity, or
  users lose their permissions on update. Publishing needs the user's go-ahead.
- Updates (`App/Updates.swift`) use Sparkle, pinned to one version, with the panel and
  Settings in place of its windows. Installed Bellboys ask for `appcast.xml` next to the
  newest GitHub release, so every release needs one: `Tools/release.sh` makes and signs it
  with the key "Bellboy updates" in the login keychain. Lose that key or the signing
  identity and nobody's Bellboy can update any more. `CURRENT_PROJECT_VERSION` is what
  decides what is newer: raise it every time. `Tools/sign.sh` signs the app and Sparkle's pieces from the inside out.
- To try an update: a debug build started with `BELLBOY_UPDATES=1`, its Info.plist changed
  to an older version, an `SUFeedURL` on localhost and `NSAllowsLocalNetworking`, signed
  again with `Tools/sign.sh`.
- Private Apple calls are looked up at runtime (`dlopen`, `dlsym`,
  `NSClassFromString`) and checked before use, so a missing one turns its feature
  off instead of crashing. Keep it that way for new ones: never link a private
  framework.
- `Tools/install.sh` builds, installs to `/Applications`, signs and starts
  Bellboy. Use it instead of copying the app by hand: it signs with the local
  identity from `Tools/signing-identity.sh`, which is what lets macOS keep the
  Accessibility and camera permissions between builds. It refuses to restart
  Bellboy while the lid is closed.
- The signing keychain lives in `~/Library/Keychains`, outside the repo. Never
  put a key, certificate or keychain in the repo: it's public.
- `project.yml` is the source of truth; regenerate `Bellboy.xcodeproj` after
  adding files to `App/`.
- Swift 6 with main-actor isolation by default. Mark pure logic `nonisolated`
  so it can be tested.
- `Bellboy --check` prints what the Mac reports (power, displays, cameras) and
  changes nothing. Debug builds also have `--snapshots <folder>` (renders
  Settings and every setup screen) and `--tour <folder> <steps>` (drives the
  running app). Add `--sandbox` to a tour of the setup: throwaway settings,
  every part off, and buttons that ask nothing of macOS. A sandboxed run
  never starts a part or registers a shortcut, so it can run next to the
  installed Bellboy. `--preview` is the setup alone, to click through by hand:
  sandboxed, the parts a new user starts with, buttons that pretend to
  succeed, and Bellboy ends when the window closes. `--panel` is the panel alone,
  the same way: every part on, made-up displays and apps, nothing reaches the Mac
  (`ModuleContext.pretends`), Esc ends it. With `--tour` it takes real pictures,
  glass included (`look dark`, `awake 72`, `click 196 123`, `real <name>`, and
  `battery charging` for the battery line: `resting`, `full`, `charging`, `helping` or `battery`).
- The tests never touch real settings: they use throwaway settings files.
- README artwork comes from `Tools/ReadmeArt.swift` (see its header). It draws
  in the setup's look with the app's own bellboy and setup controls, so it is
  built together with `App/Bellhop.swift`, `App/SetupComponents.swift` and
  `App/StatusIcon.swift`. Redraw it after changing the panel, a part's name,
  Settings or the setup, and keep it free of personal data: no real app
  lists, cameras, names, or anything worked out from where the Mac is (the
  snapshots pass made-up sunrise and sunset times).
- Fans: the tests use a made-up SMC and never touch a real fan. Only the installed helper
  can write, and installing it takes the Mac's password, so the user does that. Real fans are loud: never
  run them without asking first, and keep it to seconds. To look at
  Breeze without it: `--sandbox --sample` (made-up fans, ready to set).
- `sudo -n -l <command>` says yes to everything an admin could do as soon as any NOPASSWD
  rule exists. Check that the rule's file is there too.
- Try Blink only from `/Applications`: macOS 27 hides the icons of apps run
  from a build folder, Bellboy's own included.

## Hard rules

- Blink must never leave icons hidden after Bellboy ends: its hiding is an
  assertion macOS drops when the process dies. Don't replace it with anything
  that persists.
- Bellboy must never leave the Mac unable to sleep. Anything that disables sleep
  (`pmset disablesleep`) goes through `LidGuard`, whose helper process switches
  it back on if Bellboy quits or crashes.
- An update never restarts Bellboy while the lid is closed (the Mac would fall asleep), a
  running Keep Awake session carries on afterwards, and nothing is installed that isn't
  signed with the update key. Bellboy goes online for updates and nothing else.
- The fans always go back to macOS when Bellboy quits, crashes, hangs or sleeps, and when
  the chip gets too hot for anything below full speed. That judgement lives in `FanKeeper`,
  inside the helper, so it holds even when Bellboy is wrong. Never hold only some of the
  fans, and never go below a fan's own minimum.
- The fan helper's sudo rule allows one root-owned file with no arguments. Never point it
  at anything in the app bundle, which the user's own programs can change, and never teach
  the helper anything but `hold <speeds>` and `auto`.
- The lid-closed setup only ever allows `pmset -a disablesleep 1` and `0`.
  Don't widen that sudo rule.
- Clean Screen must never leave the keyboard or trackpad locked: its lock is an
  event tap macOS drops when the process dies, and it ends by itself after five
  minutes and when the screen locks, sleeps or changes. Keep all of that.
- "Stay unlocked with the lid closed" only switches on after Touch ID (or the
  Mac's password where Touch ID isn't set up). Its invisible screen is
  attached only while the lid is closed, so an open Mac never shows a second screen. While
  Sleepless covers an open lid it is made ready but not attached, because macOS can lock a
  fraction of a second after the lid closes. It goes away when Bellboy ends.
- The mirror shows the picture only: no buttons on it. Its options live in its
  right-click menu and in Settings.
- Prefer system controls (NSMenu, Form, NSSwitch) over custom-drawn ones. The
  setup window and the panel are the exceptions: the user asked for both.
- The panel's window is always exactly as big as its content says. Let the hosting
  view pick a size and clicks land beside the buttons.
- No Claude co-author or "Generated with" lines in commits or PRs.
