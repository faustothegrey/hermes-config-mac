# Custom macOS screen saver bundles (.saver) — build, install, verify

Session: 2026-12-25 (macOS 26.6.2 Tahoe, Intel x86_64, CLT only — no Xcode).
Task: "metti degli screensaver natalizi" → 3 hand-built `.saver` bundles, no third-party binaries.

## 1. Is legacy `.saver` still supported?

Check before telling the user it's impossible:

```bash
ls /System/Library/Frameworks/ScreenSaver.framework/PlugIns/
# → legacyScreenSaver.appex  legacyScreenSaver-x86_64.appex   ← legacy savers still load
ls "$HOME/Library/Screen Savers/"        # per-user install dir (may not exist yet)
defaults -currentHost read com.apple.screensaver   # moduleDict = what is active now
```

macOS 15/26 screensavers are appex plugins in `ScreenSaver.framework/PlugIns/`, but the
`legacyScreenSaver.appex` shim still loads `.saver` bundles from `~/Library/Screen Savers/`.

## 2. Anatomy of a legacy saver

```
Foo.saver/
  Contents/Info.plist          CFBundlePackageType=BNDL, NSPrincipalClass=<ObjC class name>
  Contents/MacOS/Foo           compiled binary (dylib is fine)
```

Working build command (Swift, no Xcode project, no xcodebuild):

```bash
swiftc -O -emit-library -module-name Foo \
    -target x86_64-apple-macos11.0 \
    -o "Foo.saver/Contents/MacOS/Foo" Foo.swift \
    -framework ScreenSaver -framework Cocoa -framework QuartzCore
codesign --force --sign - Foo.saver        # ad-hoc; locally built binaries also get signed by the linker
```

`swiftc -emit-library` (MH_DYLIB) loads fine via `NSBundle` — no need to fight clang `-bundle`.

Info.plist minimum:

```xml
<key>CFBundleIdentifier</key><string>local.fausto.saver.foo</string>
<key>CFBundleName</key><string>Foo</string>
<key>CFBundleExecutable</key><string>Foo</string>
<key>CFBundlePackageType</key><string>BNDL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>NSPrincipalClass</key><string>FooView</string>
<key>LSMinimumSystemVersion</key><string>11.0</string>
```

### Pitfall: principal class name (Swift)

`NSPrincipalClass` is looked up through the ObjC runtime, so a plain Swift class name
won't resolve. Pin the ObjC name and use that same string in the plist:

```swift
@objc(FooView)
final class FooView: ScreenSaverView { ... }
```

### View skeleton (what actually works)

```swift
import Cocoa
import ScreenSaver
import QuartzCore

@objc(FooView)
final class FooView: ScreenSaverView {
    override init?(frame: NSRect, isPreview: Bool) { super.init(frame: frame, isPreview: isPreview); setup() }
    required init?(coder: NSCoder) { super.init(coder: coder); setup() }

    private func setup() { animationTimeInterval = 1.0 / 30.0 }   // timer driven by the system

    override var isOpaque: Bool { true }
    override func animateOneFrame() { /* advance state */ needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) { /* CG drawing via NSGraphicsContext.current?.cgContext */ }
}
```

Notes:
- `ScreenSaverView` is **not flipped** → y grows upward (y=0 is the bottom). Gradient top = `y: bounds.height`.
- System drives `animateOneFrame` on a timer → dt from `CACurrentMediaTime()`, clamp `dt > 0.25` (wake from sleep).
- Keep particle counts moderate (~150-200 flakes, no `NSShadow`, direct `ctx.fillEllipse` + one `setFillColor` per colour) — Intel Macs render this at 30fps without a GPU layer.
- `NSScreen` sizes vary: normalise particle positions to 0..1 and scale radii by `h/900`.

## 3. Verify BEFORE telling the user it works (offscreen probe)

Never launch `ScreenSaverEngine` fullscreen to test — it hijacks the display. Instead load the
bundle in a probe process, run the animation for ~1.4 s, and dump a bitmap:

```bash
swiftc -O scripts/saver-probe.swift -o build/probe -framework ScreenSaver -framework Cocoa
./build/probe "$HOME/Library/Screen Savers/Foo.saver" "$PWD/build/Foo.png" 1.4
# PROBE: principalClass = FooView
# PROBE: wrote …/Foo.png (4513824 bytes, 3840x2160)   ← 2x backing scale
```

`scripts/saver-probe.swift` in this skill is the ready-to-run harness (borderless window parked
at x = -20000 so nothing flashes on screen, `startAnimation()` + `RunLoop.main.run(until:)`,
then `bitmapImageRepForCachingDisplay` → `cacheDisplay` → PNG). Downscale with
`sips -Z 1400 in.png --out small.png` before sending anywhere.

Probe passing = bundle loads, principal class resolves, `init?(frame:isPreview:)` succeeds,
`draw` produces pixels. It does NOT prove System Settings lists the saver.

## 4. Pitfall: vision descriptions hallucinate render defects

The vision pass claimed a "diagonal cut-off, dark gap in the bottom-right corner" of the rendered
tree. Ground truth via pixel sampling:

```python
from PIL import Image
im = Image.open('ChristmasTree.png').convert('RGB'); w, h = im.size
im.getpixel((w-4, h-4))    # → (141,151,164) = snow present, no gap
```

Before "fixing" a defect a vision model reports in a render, sample the pixels. Real defects
found this way: hills too dark to read (max ~(5,11,21) → far near-black), and a top-heavy
composition. Both were real; the cut-off was not.

## 5. Installing vs activating (user boundary)

- Installing a bundle into `~/Library/Screen Savers/` is the deliverable; it is reversible by
  deleting the `.saver` — say so.
- **Activation belongs to the user**: System Settings → Screen Saver shows legacy savers.
  Fausto interrupted with "no aspetta fermo faccio io" while I was still polishing renders —
  stop immediately, report exactly what landed (installed / verified / NOT activated) and
  leave selection + timers to him.
- `defaults -currentHost write com.apple.screensaver moduleDict -dict moduleName "Foo" \
  path "$HOME/Library/Screen Savers/Foo.saver" type -int 0` is the legacy shape of the
  selection, matching the currently-stored `moduleDict` structure — **UNVERIFIED on macOS 26**
  (session was stopped before testing). Prefer the Settings UI; never also touch
  `idleTime` / `lastDelayTime` / displaysleep without asking.
- Keep sources + `build.sh` in a durable folder (e.g. `~/ChristmasSavers/`) and offer to delete
  them; don't leave the user guessing what's on disk.

## 6. Reusable build script shape

`build.sh` writes `Contents/Info.plist` from a heredoc, compiles, ad-hoc signs, `rm -rf` +
`cp -R` into `~/Library/Screen Savers/`, then prints `ls -la` of the install dir.
Two-pass rhythm that worked well: build all → probe all → look at frames → patch art → rebuild.

Art that read well in the final renders (kept for reuse):
- night sky 3-stop vertical gradient + 150 twinkling stars + moon with radial glow
- falling snow: 3 alpha layers per flake (halo 0.14 / mid 0.30 / core), depth z drives radius,
  fall speed and opacity; wind = per-flake sine + slow global gust
- snow ridge: stroke the hill polyline twice (11 px @ 0.30 + 3 px @ 0.55 light blue) for a
  moonlit cap; flat dark fills read as black voids
- string lights: 5 parabolic strands, `yBase = h*(0.985 - 0.150*i)`, `sag = h*(0.080+0.038*i)`,
  chase brightness `0.16 + 0.84*pow(0.5+0.5*sin(t*1.9 - k*0.62), 2.6)`, glow + hot core + specular
