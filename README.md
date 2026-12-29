# spidermac

[![tests](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml/badge.svg)](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml)

A spider that lives in the corner of your Mac's screen. She spins a web strand by strand, catches bugs, waves when your pointer rests near her, and repairs the silk if you tear it. Runs from the menu bar, needs no Accessibility or Screen Recording permissions, and draws nothing while idle.

<p align="center">
  <img src="assets/wave.gif" alt="Copper the jumping spider waving at a pointer from her corner web" width="520" />
</p>

## Eighteen spiders

Six species with three looks each — Black Widow, Jumping Spider, Tarantula, Glow Spider, Origami Spider, and Robot Spider. Jumping spiders wave, tarantulas kick up a cloud of hairs when startled, glow spiders light up and rappel, origami spiders cloak, and robot spiders cloak, spit, and teleport.

<p align="center">
  <img src="assets/lineup.jpg" alt="All eighteen spiders across six species: Black Widow, Jumping Spider, Tarantula, Glow Spider, Origami Spider, and Robot Spider" width="100%" />
</p>

Run up to three spiders per web, add a second independent web on another corner or display, choose from four silk styles (Natural, Dewdrop, Cobweb, Gossamer), and stretch webs across a corner, half or full top edge (cradling around the MacBook notch), or all displays.

## In action

<p align="center">
  <img src="assets/catch.gif" alt="A Black Widow wrapping a moth caught in her web" width="49%" />
  <img src="assets/carry.gif" alt="Picking up a Tarantula and carrying her across the web" width="49%" />
</p>

Moths, fireflies, ladybugs, and more wander in on their own — or drop a random or specific bug anytime. Hold `⌥` (or `⌘`) and drag any spider or bug across your screen; let go and she finds her own way home, or builds a new web where you dropped her with **Stay Where Dropped** enabled.

<p align="center">
  <img src="assets/pixel.gif" alt="Pixel Mode turning the web, spiders, and moth into pixel art" width="600" />
</p>

**Pixel Mode** turns spiders, webs, and bugs into pixel art. You can also design your own spiders in **Spider Studio** (colors, markings, legs, or a custom PNG; export/import as JSON) and record an 8-second clip of your spider with **Show Someone**.

## Controls

| Action | Shortcut / Gesture |
| :--- | :--- |
| Hide or show | `⌥⌘S` (opt-in in Settings) |
| Drop a bug | `⌥⌘B` (opt-in in Settings) |
| Lure spiders to cursor | Hold `⌃` |
| Pick up a spider or bug | `⌥`-drag (or `⌘`-drag), or slide two fingers on her |
| Resize | `⌥` (or `⌘`) + slide two fingers up or down |
| Turn her | `⌥` (or `⌘`) + slide two fingers sideways |
| Record a short video | **Show Someone** in the controls |

Automatically hides during fullscreen apps and screen sharing in Zoom and Microsoft Teams, respects Reduce Motion, and can optionally launch at login.

## Install

Download the DMG from [Releases](https://github.com/RafatH0ssain/spidermac/releases). It isn't notarized, so macOS will ask you to allow it in **System Settings → Privacy & Security** on first launch.

Or build from source (macOS 14+ and Swift 6):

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
