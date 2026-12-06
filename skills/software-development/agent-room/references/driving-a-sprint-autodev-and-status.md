# Driving a sprint: /autodev, board status, and the "silent 204" gotcha

Runtime-operation notes for advancing an agent-room sprint from *outside* the UI (e.g. from Hermes),
independent of editing agent-room's own source.

## Sending `/autodev` (and other slash commands)

The MCP `send_message` tool refuses every slash command except `/summary`, so to fire `/autodev`
you POST to the room's `__say` endpoint directly:

```bash
curl -s -w "\nHTTP %{http_code}\n" -X POST \
  http://127.0.0.1:5566/r/<room-id>/__say \
  -H 'Content-Type: application/json' \
  --data '{"text":"/autodev"}'
```

`<room-id>` is the `id` field from `/__rooms` (e.g. `agent-room-56091f`). Success returns **HTTP 204**
(empty body).

## Reading board status

```bash
curl -s http://127.0.0.1:5566/r/<room-id>/__board | python3 -c \
  "import sys,json; d=json.load(sys.stdin); s=d['status']; print('state:',s['state']); print('reason:',s['reason']); print('autoDev:',json.dumps(s['autoDev'])); print('board:',d.get('board')); print('title:',d.get('title'))"
```

Useful fields:

- `status.state` / `status.reason` — `working` vs `waiting` ("Waiting for the User").
- `status.autoDev` — `{ status, cycle, max, reason, waiting, offer }`. `offer` is non-null when a
  worker instruction is ready to be sent by `/autodev`.
- `board` — the currently-open discussion path, or `null` when no board is active.
- `title` — e.g. `"New sprint (not started)"` when nothing is loaded.

## Pitfall: a 204 does NOT mean the command acted

`POST /__say` returns HTTP 204 whenever the server *accepted* the message, **even when there is no
active board or no pending auto-dev offer**. If `__board` shows `board: null`, `title: "New sprint
(not started)"`, `status.state: "waiting"`, and `autoDev.offer: null`, then the `/autodev` was a
no-op — there is no sprint running for it to advance, and no pending offer to send.

**Always verify after the POST by re-reading `__board`** and checking that `board` is a real
discussion path and/or `autoDev.offer` changed. Do not report "sprint advanced" on the strength of a
204 alone.

## Watchdog pattern (notify-on-stop, not heartbeats)

To be told only when a sprint *stops* (rather than spammed with status every N minutes), a
`no_agent` cron runs a `sprint-watch.py` script every 5m that emits nothing while the board is
`working`, and emits a single alert when state flips to `stopped`. Key point: the script must
emit STABLE output (booleans modulo state-change detection, no timestamps) so unchanged runs stay
silent and only real transitions alert.

## Recognising "the sprint already finished"

A completed sprint leaves, in `discussions/<name>/`:
- `closing-statement.md` — decisions, verification, commit SHAs, "Completed and merged into main".
- `pending-instructions.md` — either `None` (all sent) or the unsent worker instruction.

If `closing-statement.md` exists and `pending-instructions.md` says `None`, the sprint is done;
there is no pending `/autodev` to fire regardless of what the live room title implies.
