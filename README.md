# spidermac

A lightweight, native macOS desktop spider pet. Lives in a corner of your screen, spins a
Verlet-physics web thread by thread, reacts when your cursor plucks or tears strands, and hunts
occasional desktop bugs. Five species/styles: Orb Weaver, Jumping Spider, Ink Minimal,
Radioactive Origin, and Suit.

```bash
git clone https://github.com/RafatH0ssain/spidermac.git && cd spidermac
./scripts/build-app.sh && open dist/SpiderMac.app
```

macOS 14+, Swift 6, zero external dependencies, no Dock icon, no Accessibility or Screen
Recording permissions required. `swift test` runs the physics and AI test suite.
