---
name: remote-desktop-vnc-access
description: Use when debugging VNC/remote desktop over SSH tunnels.
---

# Remote desktop (VNC/RFB) access & diagnosis

Class of task: "I'm trying to reach the desktop of machine X through an SSH tunnel / VNC and it doesn't work", or "port 590x — is it open?".

Core principle: **the tunnel is almost never the problem.** Prove the transport, then prove the RFB handshake, then match the client to the server's advertised security types. Never guess — the server *tells you* its security type list in the first 20 bytes.

## 1. Transport check (cheap, do it first)

```bash
lsof -nP -i :5901                      # who LISTENs vs who CONNECTs
netstat -an -p tcp | grep '\.5901'
nc -z -v -w 3 127.0.0.1 5901           # local reachability
nc -z -v -w 3 <mac-lan-ip> 5901        # is it exposed on LAN? (usually refused = good)
```

- A `ssh -L 5901:127.0.0.1:5900 user@host` tunnel shows up as a `LISTEN` line owned by an `ssh` PID on `127.0.0.1`/`::1` only. Loopback-only + LAN refused = tunnel correct, not exposed.
- `ps -o pid,etime,command -p <pid>` names the real target (`-L 5901:127.0.0.1:5900 user@192.168.x.y`).
- `Screen`/VNC client entries in `CLOSE_WAIT` / `FIN_WAIT_2` = a failed attempt that already gave up.

## 2. RFB handshake probe (decides everything)

Run `scripts/rfb_probe.py <host> <port>`: it reads the banner, sends `RFB 003.008`, and prints the server's security-type list.

| Type | Meaning | Apple Screen Sharing.app | TigerVNC |
|------|---------|--------------------------|----------|
| 1 | None (no auth) | **rejected** | accepts (`-SecurityTypes None`) |
| 2 | VNC auth (password/des) | accepts | accepts |
| 16 | Tight / 18 VeNCrypt | not supported | VeNCrypt yes |

## 3. Match client to server

- **macOS Screen Sharing.app needs an authenticated type.** Against `[1]` only it dies with a generic error; signature in local logs:
  `log show --last 10m --style compact --predicate 'process == "Screen Sharing" AND (eventMessage CONTAINS[c] "vnc" OR eventMessage CONTAINS[c] "error")'`
  → `(ScreenSharing) readsocket error -1`, `Communications error`, `connection failure 2`. That means "no-auth server, Apple client refusing", not "network broken".
- **wayvnc** (`~/.config/wayvnc/config` on the remote):
  - `enable_auth=false` → advertises only `[1]` (None). Fine **only** over an SSH tunnel, because SSH already encrypts.
  - `enable_auth=true` → since 0.9 it becomes VeNCrypt/TLS + PAM, which Screen Sharing.app still cannot speak.
  - So on wayvnc there is **no setting** that makes Screen Sharing.app work; switch client instead.
- **Fix that works** (client-side, zero server change):
  ```bash
  /Applications/TigerVNC.app/Contents/MacOS/vncviewer 127.0.0.1:5901 -SecurityTypes None
  ```
  Verify afterwards: `netstat -an -p tcp | grep '\.5901'` must show an `ESTABLISHED` pair. Launch it with `terminal(background=true)` — a `nohup … &` command line is refused by the foreground shell guard.

## 4. Sway / Wayland side (the remote desktop itself)

- Default Debian sway config (`/etc/sway/config`): `$mod Mod4`, `$term foot`, `$menu wmenu-run`.
  - **Super + Return** → terminal (foot); **Super + d** → launcher; Super+Shift+c reload, Super+Shift+e exit menu.
- Launch without a keyboard (from SSH, e.g. if Mod4 is not forwarded through VNC):
  ```bash
  ssh user@host 'SWAYSOCK=/run/user/1000/sway-ipc.1000.<pid>.sock swaymsg exec foot'
  ```
  Find the socket with `ls /run/user/1000/sway-ipc.*`; verify with `swaymsg -t get_tree | grep -E '"app_id"|"name"'`.

## Pitfalls

- Don't conclude "port closed" from a client error message — probe with `nc` + the RFB script first.
- A VNC server bound to `127.0.0.1` on the remote is deliberate: keep the SSH tunnel, don't open 5900 to the LAN.
- Screen Sharing.app through a tunnel is fine in itself; the protocol/security mismatch is what breaks. Don't chase tunnel debugging after the handshake probe returns `[1]`.
- `-help` is not a TigerVNC option: use `--help`; the real binary is `<App>.app/Contents/MacOS/vncviewer`.

See `references/wayvnc-macos-screen-sharing.md` for the annotated transcript of the case that produced this skill.
