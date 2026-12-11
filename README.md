# spidermac

[![tests](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml/badge.svg)](https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml)

A spider that lives in the corner of your Mac's screen. It spins a web, hunts the bugs that fly into it, repairs the silk when you tear it, and wanders over to look at your cursor. It's a native AppKit app with no dependencies, it stays out of the Dock, and it doesn't ask for Accessibility or Screen Recording permission.

<p align="center">
  <img src="assets/demo-canopy.gif" alt="Three spiders weaving a canopy along the top of the screen and hunting bugs" width="520" />
</p>

```bash
git clone https://github.com/RafatH0ssain/spidermac.git && cd spidermac
./scripts/build-app.sh && open dist/SpiderMac.app
```

You need macOS 14 or newer and Swift 6. `./scripts/build-dmg.sh` makes a drag-to-Applications DMG, and `swift test` runs the tests.

## What's in it

There are five species (Orb Weaver, Jumping Spider, Ink Minimal, Radioactive Origin and Suit Spider). Each one moves and behaves differently and has three color palettes in the menu bar. You can run up to three spiders at once, in any mix, and they share the bugs and keep out of each other's way.

The web is built fresh each time: either an orb web in one corner or a canopy along the top edge, which bends around the MacBook notch. You can pluck it, tear it and watch it get repaired, and the silk can tether onto the top edge of the window you're working in. Ten kinds of bugs fly in, from gnats and moths to golden beetles, which fix torn silk.

<p align="center">
  <img src="assets/demo-interact.gif" alt="A spider reacting to the cursor and spitting venom" width="380" />
  <img src="assets/demo-custom.gif" alt="Custom spiders chasing the firefly lure" width="460" />
</p>

Spider Studio lets you make your own spider: pick colors, back markings and leg style, or drop in a PNG sprite. You can share a spider as JSON.

It stops drawing entirely when nothing is moving, and it hides itself while a fullscreen app or a screen share is running. Screen share detection covers macOS Screen Sharing, Zoom and Teams.

## Controls

| Action | Input |
| :--- | :--- |
| Hide or show the spiders | `⌥⌘S` |
| Spawn a bug | `⌥⌘B` |
| Lure spiders toward the cursor | hold `⌃` |
| Pick up a spider, or drag a bug onto the web | `⌥`-drag, or two-finger drag on the trackpad |
| Resize, spin, or poke a spider | pinch, twist, or two-finger double-tap |

MIT licensed, see [LICENSE](LICENSE).
