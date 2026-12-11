# spidermac

A lightweight, native macOS desktop spider pet. Spins randomized organic webs across a corner,
the top of your screen, or all displays; reacts to cursor plucks, swipes, and firefly lures;
anchors silk tethers to active window edges; and hunts desktop bugs. Five species: Orb Weaver,
Jumping Spider, Ink Minimal, Radioactive Origin, and Suit Spider.

```bash
git clone https://github.com/RafatH0ssain/spidermac.git && cd spidermac
./scripts/build-app.sh && open dist/SpiderMac.app
```

Shortcuts: `⌥⌘S` hide/show, `⌥⌘B` spawn bug, hold `⌃` for firefly lure, `⌥`-drag to dangle or
relocate.

macOS 14+, Swift 6, zero external dependencies, no Dock icon, no Accessibility or Screen
Recording permissions required. `swift test` runs the physics and AI suite;
`./scripts/build-dmg.sh` packages `dist/SpiderMac.dmg`.
