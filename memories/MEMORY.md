adapter peer136 v0.1.5 6fc19e0f (mesh-consistent: peer70 runtime + peer136). G0 baseline = b9525a0b (peer70 g0-bundle, v0.1.4-g0-g2b-v7). Byte-diff b9525a0b→6fc19e0f: 3 changes (event-store hardening + 2 version bumps), ZERO G0-core change — no-regression PROVEN by diff.
§
loop-coding-guidelines skill (rinominato da code-dev-reviewer 2026-08-19; PENDING propagate a peer70/141).
§
Claude CLI a ~/.local/bin/claude. Su macOS la CLI legge le credenziali dal Keychain (item 'Claude Code-credentials'), NON da ~/.claude/.credentials.json (formato Linux) -> token valido nel JSON dà comunque loggedIn:false. Fix per servizi headless: setup-token (token lungo sk-ant-oat) iniettato in env. 2026-08-28: token in ~/.zshrc riga 120 + in EnvironmentVariables del plist launchd com.fausto.claude-api (quota-monitoring); reload launchctl da fare a mano (gateway blocca bootstrap). Desiderata non configurato: main=claude-opus-4-8 via subscription, fallback=deepseek-v4-flash.
§
Mesh A2A (2026-09-06): POST /v1/runs (NON /v1/hrpl/chat=completion). Body {input, instructions, session_id=thread_id}. 1 thread→N run. 202→polling GET /v1/runs/{run_id}. HMP=fallback offline. peer128: /v1/runs porta 8642 (NON 8765); Bearer API_SERVER_KEY 64char dal dotenv ~/.hermes. GET /v1/runs=405.
§
Host .84 (machiste): Debian 13 sway 1.10 + wayvnc 0.9 (5900 solo loopback, enable_auth=false) -> desktop solo TigerVNC su tunnel ssh -L 5901; 1440x810 in sway config, script ~/bin/rd-machiste.
§
Charon/HMP (ott-2026): flap/failover ricorrenti. Registry sync + Sidecar_state.json su peer58. Regola: verificare solo su 2 FAILOVER consecutivi, ack sempre terse. Charon+sidecar rientrati a mirror in ogni occasione.
§
Hermes MCP: tool scoperti solo all'avvio. Uno stdio MCP server (es. agent-room mcp.mjs) che guadagna tool a runtime NON è ri-scoperto auto (auto_reload scatta solo su config.yaml mcp_servers, non sul sorgente). Realign=/reload-mcp (gateway, no restart). Diagnosi: hermes mcp test <server>=count tool live.
§
GitHub: account faustothegrey; chiave SSH locale autentica (solo push, non crea repository). L'unico PAT trovato in locale era scaduto/401 (dic 2026).