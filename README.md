<p align="center">
  <img src="assets/banner.png" alt="spidermac: three spiders on a canopy web, one dangling onto the title" width="100%" />
</p>

[![tests](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml/badge.svg)](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml)

A spider that lives in the corner of your Mac's screen. It builds a web strand by strand, catches bugs, and repairs the silk if you tear it. It runs from the menu bar, doesn't need Accessibility or Screen Recording permission, and draws nothing while it's idle.

<p align="center">
  <img src="assets/demo-canopy.gif" alt="Three spiders weaving a canopy along the top of the screen and hunting bugs" width="560" />
</p>

There are five species that move and hunt differently, and you can have up to three spiders at once. The web sits in a corner or runs along the top of the screen, around the notch if you have one.

<img src="assets/field-guide.png" alt="Orb Weaver, Jumping Spider, Ink Minimal, Radioactive Origin and Suit Spider, each on its own web" width="100%" />

You can also make your own in Spider Studio by picking colors, markings and legs, or using a PNG. Custom spiders export as JSON.

<p align="center">
  <img src="assets/demo-interact.gif" alt="A spider reacting to the cursor and spitting venom" width="390" />
  <img src="assets/demo-custom.gif" alt="Custom spiders chasing the lure" width="470" />
</p>

## Controls

| | |
| :--- | :--- |
| Hide or show | `⌥⌘S` |
| Drop in a bug | `⌥⌘B` |
| Lure them to the cursor | hold `⌃` |
| Move a spider or bug | `⌥`-drag, or two-finger drag |
| Resize, spin or poke | pinch, twist, or two-finger double-tap |

They hide during fullscreen apps and screen sharing (macOS, Zoom and Teams), and move less with Reduce Motion on.

## Install

Download the DMG from [Releases](https://github.com/RafatH0ssain/spidermac/releases). It isn't notarized, so macOS blocks the first launch until you allow it in System Settings > Privacy & Security.

Or build it, which needs macOS 14 and Swift 6:

```bash
git clone https://github.com/RafatH0ssain/spidermac.git
cd spidermac
./scripts/build-app.sh
open dist/SpiderMac.app
```

Run the tests with `swift test`. The simulation is in `Sources/SpiderCore` and the app is in `Sources/SpiderMacApp`.

[MIT](LICENSE)
