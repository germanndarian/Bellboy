<p align="center">
  <img src=".github/readme/icon.png" width="128" alt="Bellboy app icon">
</p>

<h1 align="center">Bellboy</h1>

<p align="center">
  Four small Mac tools in one menu bar icon: Sleepless, Afterglow, Vanity and Blink.
</p>

<p align="center">
  <img alt="macOS 26+" src="https://img.shields.io/badge/macOS-26%2B-black?logo=apple&logoColor=white">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white">
  <img alt="AppKit and SwiftUI" src="https://img.shields.io/badge/AppKit-SwiftUI-0A84FF?logo=swift&logoColor=white">
  <img alt="Personal use" src="https://img.shields.io/badge/for-personal%20use-8E8E93">
</p>

A menu bar app I made for myself, to replace Amphetamine, Hand Mirror and the
parts of BetterDisplay and Hidden Bar I actually use, and to make each of them
the way I want it. One click on the icon opens a real macOS menu, the same kind
as Wi-Fi and Bluetooth. Everything else is in a Settings window built like
System Settings.

| Part | Does | Instead of |
| --- | --- | --- |
| 🌙 **Sleepless** | Keep Awake, also with the lid closed | Amphetamine |
| 🌅 **Afterglow** | Brightness and more for every screen | BetterDisplay, MonitorControl |
| 🪞 **Vanity** | A quick camera mirror under the menu bar | Hand Mirror |
| 👁 **Blink** | Hides the menu bar icons you rarely need | Hidden Bar, Bartender |

Each part can be switched on or off in Settings › General. A part that is off
stays out of the menu and leaves your Mac alone.

<img src=".github/readme/settings-general.png" alt="Bellboy's Settings: General, with a switch for each part" width="640">

## Sleepless · Keep Awake

<img src=".github/readme/settings-sleepless.png" alt="Sleepless's page in Bellboy's Settings" width="640">

- **For a while:** 15 minutes to 8 hours, no limit, until a time, while an app
  is open, or while Claude is working. Add time to a running session from the
  menu.
- **With the lid closed:** plugged in it just works. On battery it needs a
  one-time setup with your password, which lets Bellboy run exactly
  `pmset -a disablesleep 1` and `0` and nothing else. If Bellboy quits or
  crashes, a small helper switches sleep back on and a closed Mac goes to
  sleep.
- **Stay unlocked with the lid closed:** macOS normally locks when the lid
  closes, because the only screen goes dark. Switch this on with Touch ID and
  Bellboy adds an invisible screen that mirrors the MacBook's at the same size
  while the lid is covered, so closing the lid works like closing a MacBook
  that's connected to a monitor: it keeps running and doesn't lock. Settings ›
  Sleepless shows what happened the last time the lid closed.
- **Turns on by itself:** while Claude works, while Xcode builds, while a
  browser downloads, while chosen apps are open, while an external display is
  connected, while plugged in, or on a schedule.
- **Stops by itself:** at a battery level you pick, in Low Power Mode, when a
  closed Mac gets too hot, and (if you like) while the screen is locked.
- **When time runs out:** do nothing, turn the screens off, lock the screen or
  put the Mac to sleep, with an optional notification.
- The icon shows the state: an outline when off, a filled laptop when awake,
  a laptop with its lid nearly shut when closing the lid is covered too, and
  the time left next to it.

## Afterglow · Displays

<img src=".github/readme/settings-afterglow.png" alt="Afterglow's page in Bellboy's Settings" width="640">

- A brightness slider for every screen: the MacBook and Apple displays like the
  keyboard keys, other monitors over the cable (DDC/CI), and a darker picture
  for monitors that don't answer.
- Day, Evening and Night scenes you set yourself, with sunrise and sunset
  switching worked out from your time zone (no location access).
- Follow the MacBook's brightness, move all sliders together, contrast and
  volume sliders, and the brightness keys for external monitors.
- Resolution and refresh rate, with the same choices System Settings shows.
- Turn all screens off with <kbd>⌃</kbd><kbd>⌥</kbd><kbd>S</kbd> while the Mac
  keeps running.

## Vanity · Mirror

<img src=".github/readme/settings-vanity.png" alt="Vanity's page in Bellboy's Settings" width="640">

Right-click the icon, or press <kbd>⌃</kbd><kbd>⌥</kbd><kbd>M</kbd>: a small
camera picture drops down under the menu bar, like Hand Mirror. Nothing on it,
nothing recorded.

- Drag its edges or pinch to resize. Rounded or circle, three sizes, zoom up to
  2×, flip on or off.
- A light ring that brightens your face in a dark room.
- Closes when you click elsewhere, after a few seconds, or stays open as a
  window you can move anywhere.
- <kbd>Space</kbd> takes a photo of exactly what the mirror shows: to the
  clipboard, and to Pictures › Bellboy if you like.
- Right-click the mirror for all of this and for Apple's Video Effects
  (Portrait, Studio Light, Center Stage).

## Blink · Menu Bar

Hides the menu bar icons you don't need all the time. Switch it on in
Settings › General.

- **On macOS 27** it uses the system's own way of hiding menu bar icons, the
  one exam apps use. You pick the apps whose icons to hide from a list. It works
  app by app, and Apple's own icons (clock, battery, Wi-Fi, Control Center)
  always stay. While icons are hidden, macOS also tucks away Focus, Now Playing
  and other live items. The first click on the clock or battery shows
  everything first, because macOS ignores clicks on its own icons until then.
- **On older macOS** it adds a divider │ instead: hold <kbd>⌘</kbd> and drag
  icons to the left of it. An optional dashed divider makes an always hidden
  section.
- Click ‹, press <kbd>⌃</kbd><kbd>⌥</kbd><kbd>B</kbd>, or rest the pointer on
  the menu bar to show them. They hide again after a few seconds, but never
  while the pointer is still up there.
- If Bellboy quits or crashes, every icon comes back by itself. Blink only works
  with Bellboy in the Applications folder.

## Links for Shortcuts

| Link | Does |
| --- | --- |
| `bellboy://keep-awake/on`, `/off`, `/toggle` | Keep Awake on, off or the other way round |
| `bellboy://keep-awake?minutes=90` | Keep Awake for 90 minutes |
| `bellboy://keep-awake?until=18:30` | Keep Awake until 18:30 |
| `bellboy://mirror` | Open or close the mirror |
| `bellboy://screens-off` | Turn the screens off |

## How it's built

One repo, one app, and one Swift package with a module per part:

```text
App/                    the Bellboy app: icon, menu, Settings, links, shortcuts
Packages/BellboyKit/
  Sources/BellboyCore/     what the parts share: the BellboyModule contract, shortcuts, menu rows
  Sources/Sleepless/    Keep Awake
  Sources/Afterglow/    Displays
  Sources/Vanity/       Mirror
  Sources/Blink/        Menu Bar
  Tests/                one test target per module
```

Each part depends only on BellboyCore, never on another part. It brings its own
settings, menu section, Settings page, shortcuts and tests, and the app bundles
whichever ones are switched on. A new part is a new module that conforms to
`BellboyModule`, plus one line in `AppDelegate`.

## Build

Needs Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
xcodebuild -project Bellboy.xcodeproj -scheme Bellboy -configuration Release -derivedDataPath build build
open build/Build/Products/Release/Bellboy.app
```

Tests run on the package:

```bash
swift test --package-path Packages/BellboyKit
```

Install to Applications before trying Blink: macOS 27 hides the icons of apps
run from a build folder, Bellboy's own included.

`Bellboy --check` prints what each part can see on this Mac (power, lid, displays,
resolutions, cameras, how Blink hides) and changes nothing.

## Good to know

- Bellboy is ad-hoc signed, so macOS asks again for camera and Accessibility
  access after each rebuild.
- Monitor brightness, the lock screen, Blink's hiding on macOS 27 and some
  display details use private Apple frameworks, so Bellboy is not sandboxed and
  not for the App Store.
- Monitors on an M1's built-in HDMI port, and behind some hubs, don't answer
  over the cable. Bellboy then darkens the picture instead.
