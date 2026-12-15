<p align="center">
  <img src=".github/readme/icon.png" width="128" alt="Wink app icon">
</p>

<h1 align="center">Wink</h1>

<p align="center">
  Keep Awake, a mirror, your displays and a tidy menu bar, in one menu bar icon.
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

## Menu Bar

Hides the menu bar icons you don't need all the time, like Hidden Bar and Ice.
Turn it on in Settings › Menu Bar: Wink adds a thin divider │ and a ‹ button.
Hold <kbd>⌘</kbd> and drag the icons you rarely use to the left of the divider.

- Click ‹, press <kbd>⌃</kbd><kbd>⌥</kbd><kbd>B</kbd>, or rest the pointer
  on the menu bar to show them. They hide again after a few seconds, but never
  while the pointer is still up there.
- An optional always hidden section, behind a dashed divider, that only
  Option-click or right-click on ‹ shows.
- On a MacBook with a notch this also makes room, because macOS hides icons
  that don't fit behind the notch.

## Keep Awake

<img src=".github/readme/settings-awake.png" alt="The Keep Awake page in Wink's Settings" width="640">

- **For a while:** 15 minutes to 8 hours, no limit, until a time, while an app
  is open, or while Claude is working. Add time to a running session from the
  menu.
- **With the lid closed:** plugged in it just works. On battery it needs a
  one-time setup with your password, which lets Wink run exactly
  `pmset -a disablesleep 1` and `0` and nothing else. If Wink quits or
  crashes, a small helper switches sleep back on and a closed Mac goes to
  sleep.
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

## Mirror

<img src=".github/readme/settings-mirror.png" alt="The Mirror page in Wink's Settings" width="640">

Right-click the icon, or press <kbd>⌃</kbd><kbd>⌥</kbd><kbd>M</kbd>: a small
camera picture drops down under the menu bar, like Hand Mirror. Nothing on it,
nothing recorded.

- Drag its edges or pinch to resize. Rounded or circle, three sizes, zoom up to
  2×, flip on or off.
- A light ring that brightens your face in a dark room.
- Closes when you click elsewhere, after a few seconds, or stays open as a
  window you can move anywhere.
- <kbd>Space</kbd> takes a photo of exactly what the mirror shows: to the
  clipboard, and to Pictures › Wink if you like.
- Right-click the mirror for all of this and for Apple's Video Effects
  (Portrait, Studio Light, Center Stage).

## Displays

<img src=".github/readme/settings-displays.png" alt="The Displays page in Wink's Settings" width="640">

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

## Links for Shortcuts

| Link | Does |
| --- | --- |
| `wink://keep-awake/on`, `/off`, `/toggle` | Keep Awake on, off or the other way round |
| `wink://keep-awake?minutes=90` | Keep Awake for 90 minutes |
| `wink://keep-awake?until=18:30` | Keep Awake until 18:30 |
| `wink://mirror` | Open or close the mirror |
| `wink://screens-off` | Turn the screens off |

## Build

Needs Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
xcodebuild -project Wink.xcodeproj -scheme Wink -configuration Release -derivedDataPath build build
open build/Build/Products/Release/Wink.app
```

`Wink --check` prints what Wink can see on this Mac (power, lid, displays,
resolutions, cameras) and changes nothing.

## Good to know

- Wink is ad-hoc signed, so macOS asks again for camera and Accessibility
  access after each rebuild.
- Monitor brightness, the lock screen and some display details use private
  Apple frameworks, so Wink is not sandboxed and not for the App Store.
- Monitors on an M1's built-in HDMI port, and behind some hubs, don't answer
  over the cable. Wink then darkens the picture instead.
