---
name: macos-saver-bundles
description: "Use when building or installing custom macOS screensavers."
version: 1.0.0
author: Hermes Agent
license: MIT
platforms: [macos]
metadata:
  hermes:
    tags: [macos, screensaver, saver, swift, customization]
    related_skills: [macos-diagnostics, macos-computer-use]
---

# Custom macOS Screen Saver Bundles (.saver)

Build, install and verify hand-made screen savers on macOS without third-party binaries.
Verified 2026-12-25 on macOS 26.6.2 (Tahoe), Intel x86_64, Command Line Tools only (no Xcode).

Covers: `.saver` bundles built with Swift `ScreenSaverView`, offscreen probe verification,
and the install-vs-activate boundary with the user.

Companion session detail (art parameters, full findings transcript):
`macos-diagnostics` → `references/macos-saver-bundles.md`.

---

## When to use

- "metti degli screensaver", "installa uno screensaver", themed saver requests (Natale, Matrix, ecc.)
- Installing / troubleshooting a `.saver` bundle in `~/Library/Screen Savers/`
- Any "make me a desktop visual" task where a screen saver is the right vessel

## 1. First check: does legacy `.saver` still work here?

```bash
ls /System/Library/Frameworks/ScreenSaver.framework/PlugIns/
#   legacyScreenSaver.appex  legacyScreenSaver-x86_64.appex   ← shim present = .saver still loads
ls "$HOME/Library/Screen Savers/"          # per-user install dir (create if missing)
defaults -currentHost read com.apple.screensaver   # moduleDict = what's active now
```

macOS 15/26 ships savers as appex plugins inside `ScreenSaver.framework`, but the
`legacyScreenSaver.appex` shim still loads `.saver` bundles from `~/Library/Screen Savers/`.
Don't declare it impossible before looking at that directory.

## 2. Bundle anatomy

```
Foo.saver/Contents/Info.plist    CFBundlePackageType=BNDL, NSPrincipalClass=<ObjC class name>
Foo.saver/Contents/MacOS/Foo     compiled binary
```

Build (no xcodebuild, no Xcode project — plain swiftc):

```bash
swiftc -O -emit-library -module-name Foo -target x86_64-apple-macos11.0 \
    -o "Foo.saver/Contents/MacOS/Foo" Foo.swift \
    -framework ScreenSaver -framework Cocoa -framework QuartzCore
codesign --force --sign - Foo.saver
```

`-emit-library` (MH_DYLIB) is loaded fine by `NSBundle` — no need to fight clang `-bundle`.
Info.plist minimum: `CFBundleIdentifier`, `CFBundleName`, `CFBundleExecutable`,
`CFBundlePackageType=BNDL`, `CFBundleShortVersionString`, `CFBundleVersion`,
`NSPrincipalClass`, `LSMinimumSystemVersion`.

**Pitfall — principal class:** `NSPrincipalClass` resolves through the ObjC runtime, so pin
the name on the class and reuse that exact string in the plist:

```swift
@objc(FooView)
final class FooView: ScreenSaverView { ... }      // plist: <string>FooView</string>
```

View skeleton that works:

```swift
override init?(frame: NSRect, isPreview: Bool) { super.init(frame: frame, isPreview: isPreview); setup() }
required init?(coder: NSCoder) { super.init(coder: coder); setup() }
private func setup() { animationTimeInterval = 1.0 / 30.0 }   // system drives the timer
override var isOpaque: Bool { true }
override func animateOneFrame() { /* advance state */ needsDisplay = true }
override func draw(_ dirtyRect: NSRect) { /* CG via NSGraphicsContext.current?.cgContext */ }
```

Drawing notes:
- `ScreenSaverView` is **not flipped**: y grows upward, `y = 0` is the bottom, gradient "top" is `bounds.height`.
- dt from `CACurrentMediaTime()`, clamp `dt > 0.25` (wake-from-sleep jump).
- Keep it cheap on Intel: ~150–200 particles, no `NSShadow`, direct `ctx.fillEllipse` +
  one `setFillColor` per colour, no per-frame `NSBezierPath`.
- Normalise positions to 0..1 and scale radii by `h/900` — screens differ.

## 3. Verify with an offscreen probe, never ScreenSaverEngine

Launching `/System/Library/CoreServices/ScreenSaverEngine.app` takes over the user's display.
Instead load the bundle in a probe process, run the animation, dump a PNG:

```bash
swiftc -O scripts/saver-probe.swift -o build/probe -framework ScreenSaver -framework Cocoa
./build/probe "$HOME/Library/Screen Savers/Foo.saver" "$PWD/build/Foo.png" 1.4
# PROBE: principalClass = FooView
# PROBE: wrote …/Foo.png (3840x2160)      ← 2x backing scale
sips -Z 1400 build/Foo.png --out build/Foo_small.png
```

`scripts/saver-probe.swift` (in this skill) parks a borderless window at x = -20000 so nothing
flashes on screen, calls `startAnimation()` + `RunLoop.main.run(until:)`, then
`bitmapImageRepForCachingDisplay` → `cacheDisplay` → PNG.

Probe passing = bundle loads, principal class resolves, init succeeds, pixels come out.
It does **not** prove System Settings lists the saver.

## 4. Pitfall: vision descriptions hallucinate render defects

A vision pass reported a "diagonal cut-off, dark gap in the bottom-right corner" of a render
that did not exist. Before "fixing" a reported defect, sample pixels:

```python
from PIL import Image
im = Image.open('Foo.png').convert('RGB'); w, h = im.size
im.getpixel((w-4, h-4))     # → (141,151,164) = snow/ground present, no gap
```

Real defects were found the same way: hills too dark to read (≈ (5,11,21) = black voids) and a
top-heavy composition. Fix only what the numbers confirm.

## 5. Install vs activate — the user boundary

- The deliverable is the bundle in `~/Library/Screen Savers/`; it is reversible by deleting the
  `.saver`. Say so explicitly.
- **Activation is the user's**: System Settings → Screen Saver lists legacy savers.
  Fausto cut in with "no aspetta fermo faccio io" mid-polish → stop immediately, report exactly
  what landed (installed / probe-verified / NOT activated) and leave selection + timers to him.
- Selection via `defaults -currentHost write com.apple.screensaver moduleDict -dict moduleName "Foo"
  path "$HOME/Library/Screen Savers/Foo.saver" type -int 0` matches the legacy prefs shape but is
  **UNVERIFIED on macOS 26** — prefer the Settings UI. Never touch `idleTime`, `lastDelayTime` or
  `displaysleep` unprompted.
- Keep sources + `build.sh` in a durable folder, and offer to delete them when the user is done;
  don't leave them guessing what's on disk.

## 6. Build/iterate rhythm that worked

`build.sh`: heredoc `Contents/Info.plist` → swiftc → ad-hoc codesign → `rm -rf` + `cp -R` into
`~/Library/Screen Savers/` → print `ls -la`.

Loop: build all → probe all → look at frames → patch art → rebuild. Batch independent reads and
renders instead of one call per saver.
