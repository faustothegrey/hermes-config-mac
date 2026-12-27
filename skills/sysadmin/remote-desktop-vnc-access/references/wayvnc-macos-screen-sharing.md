# Annotated case: macOS Screen Sharing.app vs wayvnc (security type None)

Environment: macOS client, remote = Debian 13 (trixie), sway 1.10.1, wayvnc 0.9.1 (neatvnc 0.9.1),
`~/.config/wayvnc/config`:

```
address=127.0.0.1
port=5900
enable_auth=false
```

wayvnc runs as a systemd --user unit (`systemctl --user cat wayvnc.service`); its log is
`journalctl --user -u wayvnc -n 40 --no-pager` and only shows the startup banner and
`Warning: ../src/ctl-server.c: 788: Deleting stale control socket path "/run/user/1000/wayvncctl"`.

## What the client did

User connected with Apple Screen Sharing.app to the tunnel (5901 → remote 5900).
Local log:

```
log show --last 10m --style compact --predicate 'process == "Screen Sharing" AND (eventMessage CONTAINS[c] "vnc" OR eventMessage CONTAINS[c] "error")'
```

```
(ScreenSharing) readsocket error -1
(ScreenSharing) Communications error
(ScreenSharing) connection failure 2
(ScreenSharing) connection failed 2
```

and `lsof` showed the Screen process stuck in `CLOSE_WAIT` toward `127.0.0.1:5901`.

## What the probe said

Raw handshake answered `RFB 003.008` and `n_security_types: 1  types: [1]` → None only.
Nothing wrong with the tunnel (the banner came through it), nothing wrong with sway/wayvnc.
Screen Sharing.app only speaks Apple auth and VNC auth (type 2), so it drops the connection;
`enable_auth=true` in wayvnc 0.9 means VeNCrypt/TLS+PAM, which Screen Sharing.app also cannot
speak — no wayvnc setting makes the Apple client work.

## Resolution

```bash
/Applications/TigerVNC.app/Contents/MacOS/vncviewer 127.0.0.1:5901 -SecurityTypes None
```

Connected (ESTABLISHED, window up). The old Screen Sharing process stayed behind in CLOSE_WAIT
and was closed by the user. Mouse/resolution complaints after this step are covered in
`wayvnc-sway-resolution-pointer.md` — they are NOT an authentication or tunnel issue.

Note: the user asks "is port 5901 open?" as a lead-in to this workflow — answer with the
listening process, its target, and whether it is LAN-exposed, then move to the handshake probe.
