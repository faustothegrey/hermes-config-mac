# Make the sway resolution stick (persist in config + one-command connect)

Follow-up case to `wayvnc-sway-resolution-pointer.md`: the user asks
"can we script the resolution change every time I connect?".
Answer is two layers — persist in sway config (server side) **and** wrap tunnel+mode+viewer
in one local script.

## Layer 1 — persist the custom mode in sway's config

`swaymsg "output LVDS-1 mode --custom 1440x810@60Hz"` is per-session (lost on reboot / sway
restart). The same command works **as a config line** in `~/.config/sway/config`:

```
output LVDS-1 mode --custom 1440x810@60Hz
```

- Backup first: `cp ~/.config/sway/config ~/.config/sway/config.bak-$(date +%Y%m%d-%H%M%S)`.
- Sway stores `output <name>` blocks and re-applies them when the output appears, so it also
  fires on a cold sway start — no `exec` + `sleep` hack needed.
- Apply live without a restart: `swaymsg reload`.
- **Verify by A/B reload** (stronger than eyeballing the value):
  1. copy the new config aside, put the backup back, `swaymsg reload` → expect native mode
     (e.g. `1920x1080`)
  2. restore the new config, `swaymsg reload` → expect the custom mode (`1440x810`)
  That proves the config line — not leftover runtime state — is what sets the mode.

Read the current mode without python3/jq on the remote:

```bash
swaymsg -t get_outputs | tr -d ' \n' \
  | sed -n 's/.*"current_mode":{"width":\([0-9]*\),"height":\([0-9]*\).*/\1x\2/p'
```

## Layer 2 — one local script for the whole connect flow

`templates/rd-connect.zsh` in this skill; on this machine installed as `~/bin/rd-machiste`
(`~/bin` is a symlink to `~/scripts_and_conf/bin`, which is where the user's own scripts live).

Idempotent by design: `nc -z 127.0.0.1 5901` → reuse tunnel; read remote mode → set only if
different; `pgrep -f "vncviewer 127.0.0.1:5901"` → don't stack viewers. `--no-viewer` runs
tunnel + resolution only, which is how to test it headlessly.

Test sequence used (real output):

```
# remote forced to 1920x1080 first
tunnel  : già attivo su 127.0.0.1:5901
schermo : LVDS-1 -> 1440x810 (era 1920x1080)
# second run
tunnel  : già attivo su 127.0.0.1:5901
schermo : già 1440x810
```

## Pitfalls

- **`swaynag --message "There are errors in your config file"` can be pre-existing.** It
  respawns on every `swaymsg reload` even after you `pkill swaynag`, which makes it look like
  your new line broke the config. Before blaming your edit: reload with the *backup* config —
  swaynag still appears → pre-existing. `sway -C -c ~/.config/sway/config` prints nothing about
  config (only `libseat`/DRM noise, because validation still tries to start a backend);
  `WLR_BACKENDS=headless WLR_RENDERER=pixman sway -C -c …` is silent. So the message does not
  tell you which line is wrong, and it is cosmetic — report it, don't chase it unless asked.
- Sway here is **not a systemd user unit**: `ps -o ppid= -p <sway pid>` → `login -- fausto`, and
  `/proc/<pid>/fd/2 -> /dev/tty1`. `journalctl --user -u sway` is empty and `journalctl --user`
  has no sway lines → don't hunt the sway log; it isn't collected.
- `swaymsg -t get_commands` returns nothing on sway 1.10.1 — don't use it to check whether
  `--custom` is supported; just send the command and look for `"success": true`.
- Keep the same Tunnel/reuse logic in the script: a plain `ssh -N -L …` backgrounded from the
  agent dies with the session; inside the user's own script it survives.
