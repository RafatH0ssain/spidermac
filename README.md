# spidermac

A lightweight, native macOS desktop spider pet built with Swift 6, AppKit, and CoreGraphics. Zero Electron, zero external dependencies, no Dock icon, and no Accessibility or Screen Recording permissions required.

<p align="center">
  <img src="assets/demo-canopy.gif" alt="Full-top canopy colony weaving and hunting bugs" width="520" />
</p>

<p align="center">
  <img src="assets/demo-interact.gif" alt="Radioactive Origin cursor reaction and venom defense" width="380" />
  <img src="assets/demo-custom.gif" alt="Custom spiders and palettes chasing the Firefly Lure" width="460" />
</p>

## Quick Start

```bash
git clone https://github.com/RafatH0ssain/spidermac.git && cd spidermac
./scripts/build-app.sh && open dist/SpiderMac.app
```

Package a drag-to-Applications DMG with `./scripts/build-dmg.sh` (`dist/SpiderMac.dmg`), or run the test suite with `swift test`.

## Highlights

- **5 Distinct Species + 3 Quick Palettes Each** — Orb Weaver, Jumping Spider, Ink Minimal, Radioactive Origin, and Suit Spider, each with its own silhouette, AI personality, idle quirks, and 3 one-click color palettes in the menu bar.
- **Spider Studio (Custom Spiders)** — Design your own spiders with custom colors, back markings, leg styles, or imported PNG sprites (with optional animated 8-leg IK), plus JSON import/export.
- **Colony Mode (1–3 Spiders)** — Spawn any mix of built-in or custom spiders (including 3× of the same species) with independent AI, bug-claiming, and collision separation.
- **Organic Web Physics** — Per-build randomized corner orb webs or continuous top-edge canopies (MacBook notch-aware, anchoring and draping cleanly around the camera housing) across Corner, Half Top, Full Top, or All Displays, with inter-arch silk bridges, damped plucking, tearing, repairs, and active window-edge silk tethers.
- **10 Desktop Bugs** — Gnats, mosquitoes, moths, fireflies, ladybugs, dragonflies, butterflies, bumblebees, Golden Beetles (auto-repair torn silk), and Glitch Bugs.
- **Minimal CPU & RAM** — Territory-sized overlay window, batched CoreGraphics paths, and automatic 0-FPS idle sleep when settled or auto-hidden during fullscreen apps and screen sharing.

## Controls & Shortcuts

| Action | Input |
| :--- | :--- |
| Hide / Show spiders | `⌥⌘S` |
| Spawn a bug | `⌥⌘B` |
| Firefly Lure (bait spiders toward cursor) | Hold `⌃` |
| Dangle & relocate spider or drag bugs onto webs | `⌥`-drag or 2-finger trackpad drag |
| Resize / Spin / Playful reaction | 2-finger pinch / twist / double-tap |

## Requirements & License

macOS 14+ · Swift 6 · MIT License ([LICENSE](LICENSE))
