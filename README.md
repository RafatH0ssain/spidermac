<p align="center">
  <img src="assets/banner.png" alt="spidermac, under a canopy web with three spiders on it" width="100%" />
</p>

[![tests](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml/badge.svg)](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml)

A spider that lives in the corner of your Mac's screen. It builds a web strand by strand, catches bugs, and repairs the silk if you tear it. It runs from the menu bar, doesn't need Accessibility or Screen Recording permission, and draws nothing while it's idle.

<p align="center">
  <img src="assets/demo-canopy.gif" alt="Three spiders on a canopy web along the top of the screen, hunting bugs" width="640" />
</p>

There are five species that move and hunt differently, and you can have up to three spiders at once. The web sits in a corner or runs along the top of the screen, around the notch if you have one.

<img src="assets/field-guide.png" alt="Orb Weaver, Jumping Spider, Ink Minimal, Radioactive Origin and Suit Spider, each on its own web" width="100%" />

## What they do

There are ten kinds of bug. Each flies and struggles its own way, and the spiders don't eat them all the same way.

<p align="center">
  <img src="assets/demo-feeding.gif" alt="A moth bitten before it is wrapped, a bee wrapped from a distance, and a ladybug tapped first" width="720" />
</p>

| Bug | What happens |
| :--- | :--- |
| Gnat, mosquito | Grabbed and chewed on the spot, no silk |
| Moth, butterfly | Bitten first, then wrapped. Their loose scales sometimes let them slip free |
| Dragonfly | Held in a long bite and eaten where it was caught |
| Bumblebee | Approached slowly and wrapped from a distance |
| Ladybug, golden beetle | Tapped first. The ladybug bleeds, the beetle sprays, and the spider flinches |
| Firefly | Wrapped lightly, so it glows through the silk. Jumping spiders spit it out |
| Glitch bug | Blinks out of the silk once |

Most catches get carried home to eat, and a dried husk drops when the meal is over. Jumping spiders don't use silk on prey, they bite and hold on. An Orb Weaver with more bugs waiting leaves the wrapped one hanging and goes after the next.

If you drag a spider far from its web and let go, it pulls itself along threads and jumps until it's home. Turn on Stay Where Dropped and it builds a new web there instead.

<p align="center">
  <img src="assets/demo-home.gif" alt="A spider dragged across the screen, then webbing and jumping its way home" width="512" />
</p>

Swipe the cursor across a Radioactive Origin's web and it spits venom. Hold `⌃` and they all chase the cursor.

You can also make your own in Spider Studio by picking colors, markings and legs, or using a PNG. Custom spiders export as JSON.

<p align="center">
  <img src="assets/demo-interact.gif" alt="A Radioactive Origin spitting venom when the cursor swipes its web" width="390" />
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
