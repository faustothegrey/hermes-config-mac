Charon flappa (4-ott): 36 failover / 36 recovery. Sidecar watchdog triggera falsi failover mentre Charon è UP.
§
adapter peer136 v0.1.5 6fc19e0f (mesh-consistent: peer70 runtime + peer136). G0 baseline = b9525a0b (peer70 g0-bundle, v0.1.4-g0-g2b-v7). Byte-diff b9525a0b→6fc19e0f: 3 changes (event-store hardening + 2 version bumps), ZERO G0-core change — no-regression PROVEN by diff.
§
loop-coding-guidelines skill (rinominato da code-dev-reviewer 2026-08-19; PENDING propagate a peer70/141).
§
Claude CLI a ~/.local/bin/claude. Su macOS la CLI legge le credenziali dal Keychain (item 'Claude Code-credentials'), NON da ~/.claude/.credentials.json (formato Linux) -> token valido nel JSON dà comunque loggedIn:false. Fix per servizi headless: setup-token (token lungo sk-ant-oat) iniettato in env. 2026-08-28: token in ~/.zshrc riga 120 + in EnvironmentVariables del plist launchd com.fausto.claude-api (quota-monitoring); reload launchctl da fare a mano (gateway blocca bootstrap). Desiderata non configurato: main=claude-opus-4-8 via subscription, fallback=deepseek-v4-flash.
§
Mesh A2A (2026-09-06): POST /v1/runs (NON /v1/hrpl/chat=completion). Body {input, instructions, session_id=thread_id}. 1 thread→N run. 202→polling GET /v1/runs/{run_id}. HMP=fallback offline. peer128: /v1/runs porta 8642 (NON 8765); Bearer API_SERVER_KEY 64char dal dotenv ~/.hermes. GET /v1/runs=405.
§
HMP phantom flap (7-ott, 1300x): solo ack terse. Escalation rifiutata. Verifica solo su 2 FAILOVER consecutivi. Sidecar_state.json su peer58.
§
HMP failover genuino 8-ott + RECOVERY 18-ott: Charon peer70 registry sync fallito (1367x), registry su peer58. RECOVERY OK — Charon rientrato, sidecar rientrato a mirror in entrambe le occasioni.
§
agent-room MCP (config.yaml → node ~/Software/agent-room/src/mcp.mjs, porta 5566). 6 tool: list_rooms, list_boards, read_board, open_board, send_message, get_usage. MCP non crea board né istruisce worker — solo lettura/apertura + send_message. Reload: /reload-mcp now. Web bind 0.0.0.0:5566. Rete casa: Fritz!Box, VPN IPSec, subnet 192.168.178.x; Mac LAN 192.168.178.112, firewall OFF; fuori casa serve VPN (IPSec fragile dietro NAT/LTE, WireGuard più robusto).