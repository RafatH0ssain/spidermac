# spidermac

[![tests](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml/badge.svg)](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml)

A native macOS menu bar app that renders interactive spiders and physics-driven webs on your desktop. Uses no Accessibility or Screen Recording permissions and stops rendering completely when idle.

![Jumping spider waving from a corner web](assets/wave.gif)

Includes six species with three color variants each (Black Widow, Jumping Spider, Tarantula, Glow, Origami, and Robot), each with distinct movement and hunting behavior. Supports up to three spiders per web, a second independent web on another corner or monitor, four silk styles, and a notch-aware top-edge canopy.

| | |
| :---: | :---: |
| ![Black Widow wrapping a moth](assets/catch.gif) | ![Dragging a tarantula](assets/carry.gif) |
| **Bug simulation** — moths, fireflies, ladybugs, and more spawn automatically or on demand | **Direct manipulation** — drag spiders or bugs across displays; optionally rebuild webs where dropped |

![Pixel Mode](assets/pixel.gif)

Includes **Pixel Mode** for retro rendering, **Spider Studio** for custom color/PNG spiders with JSON import/export, and **Show Someone** for exporting 8-second MP4 clips. Automatically hides during fullscreen apps and Zoom/Teams screen sharing, and honors macOS Reduce Motion.

## Controls

| | |
| :--- | :--- |
| Hide / show | `⌥⌘S` *(opt-in in Settings)* |
| Drop a bug | `⌥⌘B` *(opt-in in Settings)* |
| Lure to cursor | hold `⌃` |
| Move a spider or bug | `⌥`-drag (or `⌘`-drag), or slide two fingers |
| Resize / rotate | `⌥` + two-finger slide vertically or horizontally |

## Install

Download the DMG from [Releases](https://github.com/RafatH0ssain/spidermac/releases) (unsigned — allow once in System Settings → Privacy & Security), or build from source on macOS 14+ with Swift 6:

```bash
git clone https://github.com/RafatH0ssain/spidermac.git && cd spidermac
./scripts/build-app.sh && open dist/SpiderMac.app
```

`./scripts/build-dmg.sh` packages a DMG. `swift test` runs the test suite. [MIT](LICENSE)
