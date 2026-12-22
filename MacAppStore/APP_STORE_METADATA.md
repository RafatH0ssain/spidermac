# SpiderMac — App Store Connect Copy-Paste Metadata

All character limits are verified against Apple's Mac App Store specifications.

---

## App Information
- **App Name** *(30 chars max)*: `SpiderMac` *(fallback if taken, or if review objects to "Mac" in the name under 5.2.5: `Corner Spider — Desktop Pet` — 27 chars)*
- **Subtitle** *(30 chars max)*: `Desktop Spiders & Living Webs` *(29 chars)*
- **Bundle ID**: `com.spidermac.app`
- **SKU**: `spidermac-macos-001`
- **Primary Category**: `Entertainment`
- **Secondary Category**: `Utilities`
- **Age Rating**: `4+` (All content descriptors: None)
- **Price**: `Free` (\$0.00)
- **App Privacy**: **No, we do not collect data from this app** *(matches `PrivacyInfo.xcprivacy`)*

---

## URLs (Enable GitHub Pages on `main` → `/docs`)
- **Marketing URL**: `https://rafath0ssain.github.io/spidermac/`
- **Support URL**: `https://rafath0ssain.github.io/spidermac/support.html`
- **Privacy Policy URL**: `https://rafath0ssain.github.io/spidermac/privacy.html`

*(Note: If you make the GitHub repo private on a free GitHub plan, GitHub Pages won't serve from a private repo — in that case, deploy the `docs/` folder to Cloudflare Pages or Netlify for free in 30 seconds!)*

---

## Promotional Text *(170 chars max — editable anytime without an app update)*
> Physics-driven spiders that weave webs in the corners of your Mac, hunt live bugs across your desktop, and flip into 16-bit Pixel Mode. Free to try, zero data collected.
*(169 chars)*

---

## Keywords *(100 chars max, comma-separated, no spaces after commas)*
```
spider,desktop pet,menu bar,screen pet,cobweb,pixel art,cozy,mac toy,wallpaper,widget,jumping spider
```
*(100 chars)*

---

## Description
```
Meet SpiderMac — a lightweight, native macOS desktop pet where realistic 8-leg spiders weave physics-driven silk webs in the corners of your screen, patrol your window titlebars, and hunt live bugs across your desktop.

BUILT FOR MACOS
• Corner & Edge Webs: Anchor organic webs in any corner of your screen, stretch them along the top edge (automatically cradling the MacBook notch if you have one), or span multiple displays.
• Real Verlet Silk Physics: Brush your cursor through the web to pluck vibrations, swipe fast to tear strands, and watch spiders sprint out to repair their silk.
• Window-Edge Patrol: Spiders occasionally rappel down from their web to walk along the top titlebar of your active app window, then climb right back up.
• 16-Bit Low-Res Pixel Mode: Flip a single switch to transform every spider, web, bug, and effect into crisp retro pixel art.
• Interactive & Tactile: Hold Option or Command to drag and dangle spiders or bugs, use trackpad gestures & haptics, and turn on optional ⌥⌘S / ⌥⌘B shortcuts to hide spiders or drop in a bug.
• Small & Private: Written in pure Swift & CoreGraphics. Automatically hides during fullscreen apps and while sharing your screen in Zoom, Microsoft Teams or Apple Screen Sharing. Zero analytics, zero tracking, zero network calls.

FREE FOREVER — NO ADS, NO SUBSCRIPTION
• Black Widow & Jumping Spider (all 6 color variants)
• Normal Realistic Mode & 16-Bit Low-Res Pixel Mode
• Corner & Half-Screen webs + Natural silk
• Random bug spawner & custom ambient bug timer
• Window-Edge Patrol, Drag Dangle, Trackpad Gestures & Haptics
• Auto-Hide Fullscreen, Auto-Hide Screen Share (Zoom, Teams, Apple Screen Sharing), Subtle Sound & Launch at Login
• Full Spider Studio editor & live preview

SPIDERMAC PRO ($2.99 ONE-TIME UNLOCK — FAMILY SHARING INCLUDED)
• 12 Pro Spiders & Unique Powers: Ink Spider (ink ripples), Bioluminescent (abyssal lure & shimmer), Origami Spider (folded crane glide & stealth), and Robot Spider (Venom injector & Phantom Warp teleportation)
• Dual Colonies: Run two independent colonies across corners or displays
• Full-Top (Notch) & All-Displays spanning webs
• Premium Silk Styles: Dewdrop, Cobweb & Gossamer
• Deploy custom Spider Studio creations onto your desktop
• Specific Bug Spawner (all 10 species: Moth, Firefly, Dragonfly, Ladybug, Bumblebee, Golden Beetle, Glitch Bug & more)
• Curiosity Control slider & Stay Where Dropped
```

---

## What's New in Version 1.3.0
```
Initial Mac App Store release:
• 6 spider species (18 curated variants & unique powers)
• Corner & edge Verlet-physics webs (with automatic MacBook notch support) & Window-Edge Patrol
• 16-Bit Low-Res Pixel Mode for every spider, web, and bug
• Dual Colonies, Spider Studio customizer, and 10 interactive bug species
• Optional $2.99 one-time Pro unlock with Family Sharing
```

---

## In-App Purchase Metadata (`com.spidermac.app.pro`)
- **Type**: Non-Consumable
- **Reference Name**: `SpiderMac Pro`
- **Product ID**: `com.spidermac.app.pro`
- **Price**: `\$2.99` (USD)
- **Family Sharing**: Enabled
- **Display Name**: `SpiderMac Pro`
- **Description** *(45 chars max)*: `All spiders, webs, silks & a second colony`
- **Review Screenshot**: Upload `MacAppStore/Screenshots/iap_pro_review.jpg` (`1280×800`, opaque JPEG)

---

## App Review Information → Notes
```
SpiderMac is a menu-bar (LSUIElement = true) desktop pet application. After launching, click the spider icon in the top-right macOS menu bar to open the control popover (right-click the menu bar icon to Quit). The popover also opens by itself on first launch, and again whenever the app is reopened from Finder or Launchpad.

• Window-Edge Patrol & Auto-Hide: Uses CGWindowListCopyWindowInfo strictly on-device to read window bounding rectangles (for spiders walking along the active window's top edge and auto-hiding during fullscreen apps or Zoom, Teams and Apple Screen Sharing sessions). No window contents, titles, or screenshots are ever captured or transmitted.
• In-App Purchase: Click the menu bar icon -> "Pro" at the bottom of the popover (or click any locked Pro spider/feature) to test the com.spidermac.app.pro Non-Consumable purchase and the "Restore Purchases" button.
```
