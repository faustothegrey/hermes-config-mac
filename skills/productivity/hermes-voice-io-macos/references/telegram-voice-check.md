# Telegram full-voice readiness — probes and the 2026-12 edge-tts 403

Answer "can I talk to you by voice right now?" per DIRECTION. The two halves fail
independently: a working STT plus a dead TTS still means "no, only half".

## 1. Config + per-chat mode

```
cd ~/.hermes && grep -n -A30 "^tts:" config.yaml | head -60   # tts.provider, tts.edge.voice
cat ~/.hermes/gateway_voice_mode.json                         # {"telegram:<chat_id>": "all"}
```

`gateway_voice_mode.json` values: `off` | `voice_only` | `all` (`/voice on|off|tts` in chat).
With `voice.auto_tts: true` and mode `all`, every reply is spoken — so an outbound TTS
failure is not "the voice feature is off", it is broken TTS affecting every turn.

`hermes status | grep -i "tts\|speech"` prints "Speech-to-text: included by subscription, not
currently selected" even when `stt.provider: local` is what the gateway uses. Cosmetic.

## 2. Inbound STT round-trip (no waiting on a real memo)

```
say -v "?" | grep it_                                  # Alice / Eddy / Federica …
say -v Alice "Ciao, questa è una prova del riconoscimento vocale in italiano." \
  -o /tmp/stt_test.wav --data-format=LEI16@16000
python3 - <<'PY'
from faster_whisper import WhisperModel
m = WhisperModel('base', device='cpu', compute_type='int8')
segs, info = m.transcribe('/tmp/stt_test.wav', language='it')
print(info.language, info.language_probability, ''.join(s.text for s in segs))
PY
```

Verified 2026-12: `it 1.0` and an exact transcript. Model `base` is cached at
`~/.cache/whisper/base.pt`.

Per-interpreter check — the gateway uses `~/.hermes/hermes-agent/venv/bin/python`
(uv venv, NO pip module), which can lack `faster_whisper` while system python3 has it:

```
~/.hermes/hermes-agent/venv/bin/python -c "import faster_whisper"
```

If missing it is a lazy dep (`tools/lazy_deps.py` key `stt.faster_whisper`, pinned
faster-whisper==1.2.1 + sounddevice + numpy) auto-installed into the venv on the first voice
memo (`tools/transcription_tools.py` → `ensure("stt.faster_whisper", prompt=False)`).
Expect a one-time ~1 min install delay on the first memo.

## 3. Outbound TTS

Call the `text_to_speech` tool with the configured provider. Verbatim failure seen
2026-12-20 with edge-tts 7.2.8 (system, `/usr/local/bin/edge-tts`, python@3.13) and 7.2.7
(Hermes venv):

```
403, message='Invalid response status',
url='wss://speech.platform.bing.com/consumer/speech/synthesize/readaloud/edge/v1?...'
```

System clock was correct (UTC vs CET consistent) — not clock skew. `openai` provider (via
Nous subscription, `gpt-4o-mini-tts`, voice `alloy`) synthesizes fine and is a usable
fallback, though the voice is non-Italian.

## 4. Candidate fix, probed out-of-band

```
cd /tmp && uv venv tts_probe -q --python 3.13
uv pip install -q --python /tmp/tts_probe/bin/python edge-tts==7.4.2
/tmp/tts_probe/bin/edge-tts --voice it-IT-ElsaNeural --text "Prova di sintesi vocale." \
  --write-media /tmp/prova_742.mp3 && ls -l /tmp/prova_742.mp3
```

7.4.2 → 14,976-byte mp3, i.e. the handshake works again. Live repair (only after the user
says yes): `uv pip install --python ~/.hermes/hermes-agent/venv/bin/python edge-tts==7.4.2`.
Note `tools/lazy_deps.py` pins `tts.edge: ("edge-tts==7.2.7",)` — check the pin so a later
refresh does not undo the upgrade, and bump it if the repo is being edited.

## 5. Offering the choice

Fausto decides. Present exactly two paths — upgrade edge-tts (keeps native Italian Elsa) vs.
switch `tts.provider` to `openai` (works now, English-accented voice) — and if he answers
"non toccare niente", make NO change: report the two-half status and the one-command fix.
