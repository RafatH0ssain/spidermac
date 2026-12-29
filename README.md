<p align="center">
  <img src="assets/banner.gif" alt="spidermac, under a canopy web with three spiders on it" width="100%" />
</p>

[![tests](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml/badge.svg)](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml)

A spider that lives in the corner of your Mac's screen. It builds a web strand by strand, catches bugs, waves at your pointer, and repairs the silk if you tear it. It runs from the menu bar, doesn't need Accessibility or Screen Recording permission, and draws nothing while it's idle.

<p align="center">
  <img src="assets/demo-canopy.gif" alt="Three spiders on a canopy web along the top of the screen, hunting bugs" width="640" />
</p>

Six species with three looks each — Black Widow, Jumping Spider, Tarantula, Glow Spider, Origami Spider, and Robot Spider — many with their own movement, hunting, or cursor quirks. You can run up to three spiders per web, add a second independent web on another corner or display, choose between four silk styles (Natural, Dewdrop, Cobweb, Gossamer), and stretch webs across a corner, half or full top edge (around the notch if you have one), or all displays.

<p align="center">
  <img src="assets/demo-blocky.gif" alt="Three Robot spiders on a pixelated web: one smashing a bug to cubes, one spitting poison, one teleporting" width="640" />
</p>

Pixel Mode turns your spiders, webs, and bugs into pixel art. Each kind of bug gets caught and eaten differently — let them wander in on their own, or drop in a random or specific bug anytime. A spider dragged away from its web makes its own way home, or builds a new web where you dropped it with Stay Where Dropped enabled.

<p align="center">
  <img src="assets/demo-feeding.gif" alt="Spiders handling a moth, a bee and a ladybug in different ways" width="640" />
</p>

<p align="center">
  <img src="assets/demo-home.gif" alt="A spider dragged across the screen, then webbing and jumping its way home" width="440" />
</p>

You can also make your own in Spider Studio by picking colors, markings, and legs, or using a PNG. Custom spiders export and import as JSON.

<p align="center">
  <img src="assets/demo-interact.gif" alt="A Glow Spider glowing as the cursor nears its web" width="390" />
  <img src="assets/demo-custom.gif" alt="Custom spiders chasing the lure" width="470" />
</p>

## Controls

| | |
| :--- | :--- |
| Hide or show | `⌥⌘S`, once turned on in Settings |
| Drop in a bug | `⌥⌘B`, same |
| Lure them to the cursor | hold `⌃` |
| Move a spider or bug | `⌥`-drag (or `⌘`-drag), or slide two fingers on her |
| Resize | `⌥` (or `⌘`) and slide two fingers up or down |
| Turn her | `⌥` (or `⌘`) and slide two fingers sideways |
| Make a short video of her | Show Someone, in the controls |

They hide during fullscreen apps and screen sharing in Zoom and Teams, move less with Reduce Motion on, and can optionally launch at login.

## Install

Download the DMG from [Releases](https://github.com/RafatH0ssain/spidermac/releases). It isn't notarized, so macOS blocks the first launch until you allow it in System Settings > Privacy & Security.

Or build it from source (requires macOS 14+ and Swift 6):

```bash
git clone https://github.com/RafatH0ssain/spidermac.git
cd spidermac
./scripts/build-app.sh
open dist/SpiderMac.app
```

To package a DMG, run `./scripts/build-dmg.sh`.

## Development

Run the test suite with `swift test`. The simulation lives in `Sources/SpiderCore` and the macOS app lives in `Sources/SpiderMacApp`.

[MIT](LICENSE)
