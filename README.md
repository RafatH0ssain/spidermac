<p align="center">
  <img src="assets/banner.png" alt="spidermac: three spiders on a canopy web, one dangling onto the title" width="100%" />
</p>

<p align="center">
  <a href="https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml"><img src="https://github.com/RafatH0ssain/spidermac/actions/workflows/tests.yml/badge.svg" alt="tests" /></a>
</p>

A spider moves into the corner of your Mac's screen and makes itself at home. It spins a web, waits, eats whatever flies into it, and patches the silk when you tear a hole in it. Every so often it wanders over to see what your cursor is up to.

It lives in the menu bar instead of the Dock, never asks for Accessibility or Screen Recording permission, and goes completely still (zero frames drawn) when nothing is happening.

<p align="center">
  <img src="assets/demo-canopy.gif" alt="Three spiders weaving a canopy along the top of the screen and hunting bugs" width="560" />
</p>

## Meet the residents

Five species, each with its own walk, its own habits and three color palettes. You can keep up to three at once in any mix. They share the bugs and mostly stay out of each other's way.

<p align="center">
  <img src="assets/field-guide.png" alt="Field guide: Orb Weaver, Jumping Spider, Ink Minimal, Radioactive Origin and Suit Spider, each on its own web" width="100%" />
</p>

## The web

No two webs are the same. You get either an orb web tucked into one corner or a canopy strung along the top of the screen, and the canopy bends around the MacBook notch. Pluck a strand and it wobbles. Tear it and the spider comes over to fix it. Silk can also tether onto the top edge of whatever window you're working in.

Ten kinds of bugs drift in, from gnats and moths to the golden beetle, which repairs torn silk. The Orb Weaver wraps spare prey and hangs it off the web for later.

<p align="center">
  <img src="assets/demo-interact.gif" alt="A spider reacting to the cursor and spitting venom" width="390" />
  <img src="assets/demo-custom.gif" alt="Custom spiders chasing the firefly lure" width="470" />
</p>

## Make your own

Spider Studio is where you design one from scratch: body, abdomen, leg, accent and eye colors, a back marking, a leg style, and which species it behaves like. Or start from one of the five and tweak it. If that isn't enough you can drop in a PNG sprite. The preview spider walks around its own little web while you work on it, and finished spiders export as JSON so you can pass them around.

## Handling

| | |
| :--- | :--- |
| Hide or show the spiders | `⌥⌘S` |
| Drop in a bug | `⌥⌘B` |
| Lure them toward the cursor | hold `⌃` |
| Pick one up, or drag a bug onto the web | `⌥`-drag, or two-finger drag |
| Resize, spin or poke one | pinch, twist, or two-finger double-tap |

If another app already owns one of those shortcuts, the menu tells you.

## Manners

The spiders hide while a fullscreen app is up or while you're sharing your screen (macOS Screen Sharing, Zoom and Teams). With Reduce Motion on they slow down, walk instead of leaping, and skip the venom.

## Moving in

```bash
git clone https://github.com/RafatH0ssain/spidermac.git && cd spidermac
./scripts/build-app.sh && open dist/SpiderMac.app
```

You need macOS 14 or newer and Swift 6. `./scripts/build-dmg.sh` makes a drag-to-Applications DMG, and `swift test` runs the tests. It's plain AppKit and CoreGraphics with no dependencies.

MIT licensed, see [LICENSE](LICENSE).
