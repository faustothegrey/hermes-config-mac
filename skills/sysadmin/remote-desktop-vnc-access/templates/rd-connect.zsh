#!/bin/zsh
# rd-connect — one command to open a sway/wayvnc desktop over an SSH tunnel with the
# RIGHT resolution, every time. Copy, edit the CONFIG block, install as ~/bin/rd-<host>.
#
# Why: sway's `mode --custom` is per-session; the viewer does not scale, so a mode that
# drifts back to the native one re-breaks the mouse/clipping. This script is idempotent:
# it reuses the tunnel, sets the mode only if it differs, and does not stack viewers.
#
# Usage: rd-connect [--no-viewer]

set -u

# --- CONFIG -----------------------------------------------------------------
HOST="user@192.168.x.y"                        # ssh target
LOCAL_PORT=5901                                # local end of the tunnel (must match the viewer URL)
REMOTE_VNC="127.0.0.1:5900"                    # where wayvnc listens on the remote (loopback only)
OUTPUT="LVDS-1"                                # sway output name (swaymsg -t get_outputs)
MODE="1440x810@60Hz"                           # custom mode that fits the client monitor
VIEWER="/Applications/TigerVNC.app/Contents/MacOS/vncviewer"
VIEWER_ARGS=(-SecurityTypes None -RemoteResize=0 -Shared=1)
OPEN_VIEWER=1
[[ "${1:-}" == "--no-viewer" ]] && OPEN_VIEWER=0

# resolve the sway IPC socket remotely by glob, so a sway restart (new pid) doesn't break it
SWAY="SWAYSOCK=\$(ls /run/user/1000/sway-ipc.*.sock 2>/dev/null | head -1)"

# --- 1. tunnel (reuse if already up) ----------------------------------------
if nc -z 127.0.0.1 $LOCAL_PORT 2>/dev/null; then
  echo "tunnel  : già attivo su 127.0.0.1:$LOCAL_PORT"
else
  nohup ssh -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 \
    -L $LOCAL_PORT:$REMOTE_VNC $HOST >/tmp/rd-connect-tunnel.log 2>&1 &
  for i in {1..15}; do
    nc -z 127.0.0.1 $LOCAL_PORT 2>/dev/null && break
    sleep 0.5
  done
  nc -z 127.0.0.1 $LOCAL_PORT 2>/dev/null \
    || { echo "ERRORE: tunnel non attivo (vedi /tmp/rd-connect-tunnel.log)"; exit 1; }
  echo "tunnel  : attivo"
fi

# --- 2. remote mode (only if needed) ----------------------------------------
# NOTE: no python3/jq assumed on the remote → compact the JSON and use sed.
cur=$(ssh -o ConnectTimeout=8 -o BatchMode=yes $HOST \
  "$SWAY swaymsg -t get_outputs | tr -d ' \n' | sed -n 's/.*\"current_mode\":{\"width\":\([0-9]*\),\"height\":\([0-9]*\).*/\1x\2/p'" 2>/dev/null)

if [[ "$cur" == "${MODE%%@*}" ]]; then
  echo "schermo : già $cur"
else
  out=$(ssh -o ConnectTimeout=8 -o BatchMode=yes $HOST \
    "$SWAY swaymsg \"output $OUTPUT mode --custom $MODE\" 2>&1" 2>&1)
  if echo "$out" | grep -q '"success": true'; then
    echo "schermo : $OUTPUT -> ${MODE%%@*} (era ${cur:-sconosciuto})"
  else
    echo "schermo : WARN set fallito -> $(echo $out | tr -d '\n')"
  fi
fi

# --- 3. viewer (only if not already running) --------------------------------
if [[ $OPEN_VIEWER -eq 1 ]]; then
  if pgrep -f "vncviewer 127.0.0.1:$LOCAL_PORT" >/dev/null 2>&1; then
    echo "viewer  : già in esecuzione"
  else
    echo "viewer  : avvio TigerVNC"
    nohup "$VIEWER" 127.0.0.1:$LOCAL_PORT "${VIEWER_ARGS[@]}" >/tmp/rd-connect-viewer.log 2>&1 &
  fi
fi
