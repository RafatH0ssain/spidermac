# spidermac

[![tests](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml/badge.svg)](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml)

A native macOS menu bar app that renders interactive spiders and physics-driven webs on your desktop. Uses no Accessibility or Screen Recording permissions and stops rendering completely when idle.

![Black Widow on a corner web](assets/hero.gif)

Includes six species with three color variants each (Black Widow, Jumping Spider, Tarantula, Glow, Origami, and Robot), each with distinct movement and hunting behavior. Supports up to three spiders per web, a second independent web on another corner or monitor, five silk styles, and a notch-aware top-edge canopy.

| | |
| :---: | :---: |
| ![Glow Spider wrapping a moth](assets/catch.gif) | ![Dragging a tarantula](assets/carry.gif) |
| **Bug simulation** — moths, fireflies, ladybugs, and more spawn automatically or on demand | **Direct manipulation** — drag spiders or bugs across displays; optionally rebuild webs where dropped |

## Colonies

Each web runs up to three independent spiders with collision avoidance, path yielding, and species-specific hunting behaviors, plus an optional second web on another corner or monitor.

| | |
| :---: | :---: |
| ![Three spiders sharing a canopy web](assets/colony.gif) | ![Three spiders with Warp teleporting across a canopy web](assets/colony-warp.gif) |
| **Multi-species canopy** — Pink Toe, Lantern, and Copper patrolling and hunting across the top edge | **Special behaviors** — Lagoon, Toxic, and Warp (teleporting) on a dewdrop canopy web |

![Pixel Mode](assets/pixel.gif)

Includes **Pixel Mode** for retro rendering and **Show Someone** for exporting 8-second MP4 clips. Automatically hides during fullscreen apps and Zoom/Teams screen sharing, and honors macOS Reduce Motion.

## Spider Studio

Create custom spiders with configurable behavior, body/abdomen/leg/accent/eye colors, markings, and leg silhouettes — or drop in a custom PNG sprite. Saved presets can be imported and exported as JSON.

![Spider Studio](assets/studio.gif)

## Controls

| | |
| :--- | :--- |
| Hide / show | `⌥⌘S` *(opt-in in Settings)* |
| Drop a bug | `⌥⌘B` *(opt-in in Settings)* |
| Lure to cursor | hold `⌃` |
| Move a spider or bug | `⌥`-drag (or `⌘`-drag), or slide two fingers |
| Resize / rotate | `⌥` + two-finger slide vertically or horizontally |

## Install

Download the DMG from [Releases](https://github.com/RafatH0ssain/spidermac/releases) (Apple silicon or Intel, macOS 14+). It is not notarized, so macOS blocks the first launch: open System Settings → Privacy & Security and choose **Open Anyway**. Or build from source with Swift 6:

```bash
git clone https://github.com/RafatH0ssain/spidermac.git && cd spidermac
./scripts/build-app.sh && open dist/SpiderMac.app
```

`./scripts/build-dmg.sh` packages a DMG. `swift test` runs the test suite. [MIT](LICENSE)
