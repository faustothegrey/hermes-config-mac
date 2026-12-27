# VNC connects but mouse is unusable / desktop is clipped

Annotated case (macOS 1440x900 logical client, Debian 13 + sway 1.10.1 + wayvnc 0.9.1 server,
tunnel `ssh -L 5901:127.0.0.1:5900 user@host`).

## Symptom as reported by the user

- "TigerVNC does connect but it doesn't capture the mouse."
- "desktop dimensions are not perfectly fit."

Both are one bug: **TigerVNC does not scale.** Remote output was 1920x1080 (16:9), Mac
logical desktop 1440x900. Viewer log (printed on stdout, visible in the background-process
transcript, or with `-Log=*:stderr:info`):

```
CConnection: Choosing security type None(1)
DesktopWindow: Reducing window size to fit on current monitor
```

The viewer shrinks the window to fit the monitor; the framebuffer stays 1920x1080, so the
image is clipped and pointer coordinates land on the wrong spot — which reads as "mouse not
captured". There is no `-Scale`/scaling switch in TigerVNC 1.16.2, so the fix is on the
resolution side.

## Rule out server-side input first (cheap, 1 command)

```bash
ssh user@host 'SWAYSOCK=/run/user/1000/sway-ipc.1000.<pid>.sock swaymsg -t get_seats -r | tr "," "\n" | grep -E "identifier|type"'
```

If `0:0:wlr_virtual_pointer_v1` (type pointer) and `wlr_virtual_keyboard_v1` are in the seat,
wayvnc's virtual input is registered and the problem is client-side (resolution / pointer
mapping) — stop looking at wayvnc.

## Get the client's LOGICAL resolution (not Retina pixels)

```bash
system_profiler SPDisplaysDataType | grep -iE "Resolution|UI Looks"   # 2560 x 1600 Retina
osascript -e 'tell application "Finder" to get bounds of window of desktop'  # 0, 0, 1440, 900  <- use this
```

## Fix: set the remote output to a same-aspect mode that fits

sway 1.10 custom mode (transient, reverts on reboot):

```bash
swaymsg "output LVDS-1 mode --custom 1440x810@60Hz"
```

- Pass it as **one quoted argument**. `swaymsg output LVDS-1 mode --custom 1440x810@60Hz`
  unquoted fails with `swaymsg: unrecognized option '--custom'` because swaymsg parses its own argv.
- 16:9 letterboxed into a 16:10 client: 1440x810 fits a 1440x900 desktop with room for the title bar.
  1280x720 is the fallback; 1440x900 also works but changes aspect.
- The output's `modes` array only lists the native mode (1920x1080) — the custom mode works anyway.
- Restore: `swaymsg "output LVDS-1 mode 1920x1080"`.
- **Ask the user before changing the remote display mode**: LVDS-1 is a physical laptop panel,
  so whoever sits at that machine sees the change. Offer 2-3 sizes, apply the chosen one.

## Relaunch the viewer

```bash
/Applications/TigerVNC.app/Contents/MacOS/vncviewer 127.0.0.1:5901 \
  -SecurityTypes None -RemoteResize=0 -Shared=1
```

- `-RemoteResize=0`: sway/wayvnc do not implement SetDesktopSize, and leaving it on invites a
  revisit of the mismatch. (`-RemoteResize` defaults to on.)
- `-Shared=1`: don't kick other viewers off.
- Confirm: `netstat -an -p tcp | grep '\.5901' | grep ESTABLISHED` and
  `pgrep -fl vncviewer` should show exactly ONE viewer.

## Pitfalls hit while doing this

- `process(action='kill')` on the viewer reported `killed` while the PID was still alive
  (`pgrep` still showed it, and its old TCP pair was still ESTABLISHED) → verify with
  `pgrep -fl vncviewer` and if needed `kill <pid>`; two viewers = two windows and confusion.
- `screencapture -x /tmp/x.png` from the agent fails with `could not create image from display`
  (no Screen Recording permission) → don't try to self-verify visually, ask the user to eyeball.
- The remote host may have no `python3`: parse swaymsg JSON with `tr "," "\n" | grep -E ...`
  instead of piping to python.
- `swaymsg -t get_outputs -r` is one line of JSON; the first `width`/`height` pair is `rect`
  (the live size) — useful for confirming the mode change took effect.
