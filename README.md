<p align="center">
  <img src=".github/readme/icon.png" alt="Bellboy's icon" width="112">
</p>

<h1 align="center">Bellboy</h1>

<p align="center">
  <b>Five small Mac tools in one menu bar icon.</b><br>
  Keep your Mac awake, even with the lid closed. Brightness for every screen.<br>
  A mirror before a call. A tidy menu bar. Fans that do what you say.
</p>

<p align="center">
  <a href="https://github.com/germanndarian/Bellboy/releases/latest"><img src=".github/readme/button-download.png" alt="Download Bellboy for macOS" width="292"></a>
  <a href="https://dariangermann.com/bellboy/"><picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/readme/button-website-dark.png">
    <img src=".github/readme/button-website-light.png" alt="Visit Bellboy's website" width="257">
  </picture></a>
</p>

<p align="center">
  <sub>Free · macOS 26 or later · Apple silicon and Intel · <a href="#install">How to open it the first time</a></sub>
</p>

<br>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/readme/banner-dark.jpg">
    <img src=".github/readme/banner-light.jpg" alt="Bellboy, a small red bellboy, says hi and that he looks after five small jobs from one menu bar icon, next to his open panel: awake until 10:41 with every length one click away, a brightness bar for each display, Day, Evening and Night, the hidden icons, the fans, Clean Screen and Mirror, and a line that says the Mac runs on the adapter and the battery is left alone" width="900">
  </picture>
</p>

<p align="center">
  <img alt="macOS 26+" src="https://img.shields.io/badge/macOS-26%2B-black?logo=apple&logoColor=white">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white">
  <img alt="SwiftUI and AppKit" src="https://img.shields.io/badge/SwiftUI-AppKit-0A84FF?logo=swift&logoColor=white">
  <img alt="Stays on your Mac" src="https://img.shields.io/badge/data-stays%20on%20your%20Mac-34C759">
</p>

<p align="center">
  <a href="#five-parts-one-icon">Parts</a> ·
  <a href="#gallery">Gallery</a> ·
  <a href="#shortcuts-and-links">Shortcuts</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="#install">Install</a> ·
  <a href="#how-its-built">How it's built</a>
</p>

I had Amphetamine, Hand Mirror, BetterDisplay and Hidden Bar in my menu bar, and I
wanted each of them a little different. So I built my own, as one app. Bellboy is a
single icon that opens one panel, laid out like Control Center, and a Settings window
built like System Settings.

The panel is made to be read at a glance: the bellboy at the top sleeps when your Mac
may sleep and is wide awake when he keeps it up, with the time that's left beside him.
Red always means he's at work. Everything you need often is one click, never a submenu.

## Five parts, one icon

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/readme/parts-dark.jpg">
    <img src=".github/readme/parts-light.jpg" alt="The five parts: Sleepless keeps the Mac awake, Afterglow handles displays, Vanity is a camera mirror, Blink hides menu bar icons and Breeze looks after the fans" width="900">
  </picture>
</p>

Each part can be switched on or off in **Settings › General**. A part that's off stays
out of the panel and leaves your Mac alone. Breeze only shows up on a Mac with fans.

### First run

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/readme/setup-dark.png">
    <img src=".github/readme/setup-light.png" alt="Bellboy's setup: a small red bellboy welcomes you in a speech bubble, and one screen of tiles with switches asks for what the parts need" width="820">
  </picture>
</p>

The first time you open Bellboy, a little bellboy walks you through it in five short
screens: hello, pick the parts you want, switch on what they need, how Blink hides
icons, and done. What the parts need sits on one screen as tiles. Each tile is one
button, its switch flips by itself once macOS says yes, and only the next thing to do
is red. He says in plain words what each tile is for, waits while you're in System
Settings and tips his cap when something is switched on. Skipping is always possible,
and once the camera is allowed he holds up a small live mirror. **Settings › General › Set Up Bellboy Again** walks
through all of it again.

### 🌙 Sleepless · Keep Awake

- **For as long as you like:** 15 minutes to 8 hours, until a time, while an app is
  open, while Claude is working, or with no limit. Every length is one click in the
  panel, and ⋯ has the rest, like adding time.
- **With the lid closed:** plugged in it just works. On battery, a one-time setup
  lets Bellboy run exactly `pmset -a disablesleep 1` and `0`, nothing else.
- **And unlocked, if you want:** switch it on with Touch ID and closing the lid
  works like closing a MacBook that's plugged into a monitor. Settings shows what
  happened the last time you closed it.
- **What the battery is doing:** one line in the panel says whether your Mac runs on
  the adapter and leaves the battery alone, charges it, or still draws from it while
  plugged in, as a small adapter can make it.
- **On by itself:** while Xcode builds, a browser downloads, chosen apps are open, a
  display is connected, you're plugged in, or on a schedule.
- **Off by itself:** at a battery level you pick, in Low Power Mode, when a closed
  Mac gets too hot, or while the screen is locked.
- **Clean Screen:** dark glass covers the screens and the keyboard and trackpad lock, so you
  can wipe them. One button in the middle ends it, and it ends by itself after five
  minutes. It needs Accessibility.
- **Safe:** if Bellboy quits or crashes, a small helper switches sleep back on and a
  closed Mac goes to sleep.

<details>
<summary>Sleepless in Settings</summary>
<p align="center"><img src=".github/readme/settings-sleepless.png" alt="Sleepless's page in Bellboy's Settings" width="720"></p>
</details>

### 🌅 Afterglow · Displays

- **A bar for every screen:** the MacBook and Apple displays like the keyboard
  keys, other monitors over the cable (DDC/CI), and a darker picture for monitors
  that don't answer.
- **Day, Evening and Night:** scenes you set yourself, switched at sunrise and
  sunset worked out from your time zone, with no location access.
- **More:** follow the MacBook's brightness, contrast and volume sliders, the
  brightness keys for external monitors, and resolution and refresh rate.

<details>
<summary>Afterglow in Settings</summary>
<p align="center"><img src=".github/readme/settings-afterglow.png" alt="Afterglow's page in Bellboy's Settings" width="720"></p>
</details>

### 🪞 Vanity · Mirror

Press <kbd>⌃</kbd><kbd>⌥</kbd><kbd>M</kbd> or click Mirror in the panel, and a small camera
picture drops down under the menu bar, like Hand Mirror. No buttons on it, nothing
recorded.

- Drag its edges or pinch to resize. Rounded or round, zoom up to 2×, flip on or off.
- A light ring that brightens your face in a dark room.
- <kbd>Space</kbd> takes a photo of exactly what you see.
- Right-click the mirror for everything, including Apple's Video Effects.

<details>
<summary>Vanity in Settings</summary>
<p align="center"><img src=".github/readme/settings-vanity.png" alt="Vanity's page in Bellboy's Settings" width="720"></p>
</details>

### 👁 Blink · Menu Bar

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/readme/blink-dark.jpg">
    <img src=".github/readme/blink-light.jpg" alt="Step 1: hold Command and drag icons to the left of the arrow. Step 2: click the arrow and they're tucked away; click it again to bring them back" width="900">
  </picture>
</p>

- **Drag to hide:** hold <kbd>⌘</kbd>, drag the icons you rarely need left of ‹ and
  click it. Click › to bring them back.
- **In the panel:** your hidden icons stand in a row. Click one to open it.
- **The Blink bar:** <kbd>⌃</kbd><kbd>⌥</kbd><kbd>B</kbd> drops down your hidden apps.
  Type a few letters and press Return to open that app's icon.
- **Out of the way:** resting the pointer on the menu bar shows everything for a
  moment. If Bellboy quits, every icon comes back.
- **On macOS 27** it uses the system's own way of hiding menu bar icons, so it works
  app by app and Apple's own icons always stay. It needs Accessibility, to see where
  your icons are.

### 🍃 Breeze · Fans

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/readme/breeze-dark.jpg">
    <img src=".github/readme/breeze-light.jpg" alt="A fan curve with four dots to drag, from 25% at 60 degrees to full speed at 92, under the presets Auto, Quiet, Balanced, Cool and Full Speed. The bellboy says: pull a dot and the fans follow, if I ever leave, macOS takes them back" width="900">
  </picture>
</p>

- **See them:** every fan's speed and the temperature of the CPU, GPU and battery, in
  the panel, in Settings and, if you like, next to Bellboy's icon, also as a small fan
  that spins along.
- **Set them:** Auto, Quiet, Balanced, Cool or Full Speed with one click, a slider for a
  fixed speed, or a curve of your own with dots you drag.
- **By itself, if you want:** cool while Xcode builds or while a closed Mac stays awake,
  quiet while Afterglow is on Night.
- **Safe:** the fans go back to macOS when Bellboy quits, crashes or hangs, and when the
  chip reaches 95° on anything less than full speed. No speed is ever below a fan's own minimum.
- **Seeing needs no password, setting does, once.** macOS only lets an admin set fans,
  so a tiny helper does that one thing and nothing else. Settings removes it again.

<details>
<summary>Breeze in Settings</summary>
<p align="center"><img src=".github/readme/settings-breeze.png" alt="Breeze's page in Bellboy's Settings, with both fans, the temperatures and the fan curve" width="720"></p>
</details>

## Gallery

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/readme/gallery-dark.jpg">
    <img src=".github/readme/gallery-light.jpg" alt="Four views of Bellboy: its Settings, built like System Settings; the download window with a red carpet from Bellboy to Applications; the card that waits with you in System Settings; and the menu bar icon when nothing, Keep Awake or the closed lid keeps the Mac awake" width="900">
  </picture>
</p>

## Shortcuts and links

| Shortcut | Does |
| --- | --- |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>A</kbd> | Keep Awake on or off |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>S</kbd> | Clean Screen: covered screens, keyboard and trackpad locked |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>M</kbd> | Open or close the mirror |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>B</kbd> | Open the Blink bar |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>F</kbd> | Fans at full speed, and back |

Every shortcut can be changed in Settings. For Shortcuts, Raycast or a script:

| Link | Does |
| --- | --- |
| `bellboy://keep-awake/on`, `/off`, `/toggle` | Keep Awake on, off or the other way round |
| `bellboy://keep-awake?minutes=90` | Keep Awake for 90 minutes |
| `bellboy://keep-awake?until=18:30` | Keep Awake until 18:30 |
| `bellboy://mirror` | Open or close the mirror |
| `bellboy://clean-screen` | Lock the keyboard and trackpad to wipe the screen |
| `bellboy://fans/auto`, `/max` | Give the fans to macOS, or run them at full speed |
| `bellboy://fans/preset?name=quiet` | Pick `quiet`, `balanced`, `cool` or `my-curve` |

## Privacy

Everything Bellboy looks at stays on your Mac. It goes online for one thing only: once a
day it asks GitHub whether there's a new version. GitHub sees what any request shows, your
IP address and Bellboy's version, and nothing else. Switch that off in **Settings ›
General** and it makes no network requests at all.

- **Camera:** only while the mirror is open. Photos are taken only when you press
  Space, and go to the clipboard and, if you like, to Pictures.
- **Claude and downloads:** it only notices when files change (Claude's session logs,
  unfinished browser downloads), never what's in them.
- **Sunrise and sunset:** worked out from your time zone, not your location.

## Install

**[Download Bellboy](https://github.com/germanndarian/Bellboy/releases/latest)** for
macOS 26 or later, on Apple silicon and Intel.

1. Open the disk image and drag Bellboy onto Applications.
2. Open Bellboy from Applications. macOS says it can't check it for malicious
   software: click **Done**.
3. Open **System Settings › Privacy & Security**, scroll down and click
   **Open Anyway** next to Bellboy, then confirm.

You only do step 3 once. Bellboy isn't notarized by Apple yet, because that needs a
paid developer account. Every release is signed with the same certificate, so macOS
keeps Bellboy's permissions when you update.

### Updates

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/readme/update-dark.jpg">
    <img src=".github/readme/update-light.jpg" alt="The card at the top of the panel when there is a new version: Bellboy 2.2 is here, a link to what's new, one Update button, and a switch to update by itself from now on" width="900">
  </picture>
</p>

From 2.0 on, Bellboy updates itself. When there's a new version, it's at the top of the
panel: click **Update**, and a moment later Bellboy is back, with Keep Awake carrying on
where it was. Or let it do that by itself, while you're away from your Mac.

Bellboy only installs what is signed with its own update key, and checks that before it
opens the download. Never with the lid closed, so a Mac that's busy stays awake.

Coming from 1.6 or older? Download 2.0 and drag it over the old one, one last time.

### Build it yourself

Build it with Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
git clone https://github.com/germanndarian/Bellboy.git && cd Bellboy
Tools/signing-identity.sh   # once, optional
Tools/install.sh
```

`install.sh` builds Bellboy, puts it in Applications and starts it. Run it again
after pulling changes.

`signing-identity.sh` is worth the one run: it makes a self-signed certificate in
its own small keychain, used only to sign Bellboy on your Mac. Without it macOS sees
every new build as a different app and drops its Accessibility and camera
permissions each time. The script's header says exactly what it creates and how to
remove it.

`Bellboy --check` prints what each part can see on your Mac and changes nothing.

## How it's built

```mermaid
flowchart LR
    App["Bellboy app<br/>icon · panel · Settings · shortcuts"]
    App --> Sleepless["🌙 Sleepless"]
    App --> Afterglow["🌅 Afterglow"]
    App --> Vanity["🪞 Vanity"]
    App --> Blink["👁 Blink"]
    App --> Breeze["🍃 Breeze"]
    Sleepless --> Core["BellboyCore"]
    Afterglow --> Core
    Vanity --> Core
    Blink --> Core
    Breeze --> Core
    Breeze --> Fans["FanControl"]
    Helper["Fan helper<br/>runs as root"] --> Fans
    Breeze -. "asks it to set the fans" .-> Helper
```

One app and one Swift package, `Packages/BellboyKit`, with a module per part. Each
part brings its own settings, card in the panel, Settings page, shortcuts and tests, and
depends only on `BellboyCore`, never on another part. A new part is a new module that
conforms to `BellboyModule`, plus one line in the app.

The fan helper (`Helper/`) is the only code that ever runs as root. It understands two
lines, `hold <speeds>` and `auto`, keeps every speed inside the fan's own range, and
gives the fans back when the line to Bellboy closes or goes quiet.

```bash
swift test --package-path Packages/BellboyKit
```

## Good to know

- Monitor brightness, the lock screen, Blink's hiding and the invisible screen use
  private Apple frameworks, so Bellboy isn't sandboxed and isn't for the App Store.
  Each one is looked up while Bellboy runs: if a macOS update removes one, Bellboy
  turns that feature off instead of crashing.
- Breeze reads and sets the fans through the Mac's SMC, which Apple doesn't document. It
  was made on an M5 Pro; other Macs may name things differently. If a fan can't be set or
  no temperature can be read, Breeze says so and leaves the fans to macOS.
- Bellboy isn't notarized yet, so the first launch takes the extra step above. A
  release is made with `Tools/release.sh`.
- Monitors on an M1's built-in HDMI port, and behind some hubs, don't answer over the
  cable. Afterglow darkens the picture instead.

## Thanks

Bellboy borrows ideas from apps I love:
[Amphetamine](https://apps.apple.com/app/amphetamine/id937984704),
[Hand Mirror](https://handmirror.app),
[Hidden Bar](https://github.com/dwarvesf/hidden),
[Ice](https://github.com/jordanbaird/Ice),
[MonitorControl](https://github.com/MonitorControl/MonitorControl),
[BetterDisplay](https://github.com/waydabber/BetterDisplay),
[Lunar](https://lunar.fyi) and [Stats](https://github.com/exelban/stats). If you want one of these things done properly, use them.

The setup's look and several of its controls (buttons, tiles with live switches, the speech
bubble, the step dots) follow the welcome tour of [Tabbit](https://github.com/platret/tabbit)
by Alex Platret, which is MIT licensed. The notice is in [ACKNOWLEDGEMENTS.md](ACKNOWLEDGEMENTS.md).
