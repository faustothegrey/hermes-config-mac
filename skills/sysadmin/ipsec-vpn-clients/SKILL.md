---
name: ipsec-vpn-clients
description: Use when connecting a device to an IPsec VPN.
---

# IPsec VPN clients & legacy IKEv1

Connecting laptops/phones/tablets to an IPsec VPN — especially **legacy IKEv1 + PSK + XAuth** (the "Cisco-style" combo used by Fritz!Box and older firewalls) — and figuring out which client still supports it.

## Always start here: identify the SERVER's protocol

Before recommending a client, nail down what the server actually speaks. Guessing wastes turns (asking "where does strongSwan run" was wrong — strongSwan wasn't installed anywhere; the server was a Fritz!Box).

- **Fritz!Box / Cisco-style = IKEv1 + PSK + XAuth**. No certificates, no IKEv2 fallback on old models (e.g. 7490).
- **Modern gateways = IKEv2** (EAP-MSCHAPv2, cert, or PSK) or WireGuard.
- When in doubt, inspect the box: from the home LAN, `curl -s http://<gateway>/login_sid.lua` returns XML with `<Users>` (usernames) even unauthenticated, and the login page HTML contains the model string (`grep -ioE 'FRITZ!Box [0-9A-Z ]+'`).

## Key deprecation facts (verify freshness before re-quoting)

- **strongSwan 6.1+** disables IKEv1 at build time by default; slated for full removal "within the next year". Re-enable only via compile flag `--enable-ikev1` (plugin `ikev1`).
- **strongSwan Android app**: current version is **IKEv2-only AND has never supported PSK** (deliberate security stance — server must be authenticated by X.509 cert). So it CANNOT connect to a Fritz!Box/Cisco IKEv1-PSK tunnel, in any version. Do not recommend it for that case.
- **Android built-in VPN** IKEv1 (`IPSec Xauth PSK`) is implemented on `ipsec-tools`/racoon — it only supports **weak legacy algorithms** (MODP1024/3DES-SHA1, weaker DH). If the server offers only those, built-in works; if it needs MODP2048/stronger, it silently fails. Many OEM skins (Samsung etc.) also *removed* the IKEv1 options entirely, leaving only IKEv2 types.

## Client support matrix — IKEv1 + PSK + XAuth (the combo older Fritz!Box needs)

| Client | Supports IKEv1+PSK+XAuth? | Notes |
|---|---|---|
| Android built-in "IPSec Xauth PSK" | ✅ (on stock Android) | AVM's documented method; weak-algo limited; absent on some OEM skins |
| Android `strongSwan` app | ❌ | IKEv2-only, no PSK ever |
| Old strongSwan APK (≤2.3.2) | ✅ | had IKEv1 + XAuth PSK before removal; sideload from trusted archive only |
| NCP Secure Entry Client | ✅ | commercial; full IPsec, AVM-era recommendation |
| macOS built-in (`IPSec` profile, `Cisco IPSec`) | ✅ | still ships IKEv1; see scutil below |
| Windows 10/11 built-in | ❌ | only IKEv2 (EAP / L2TP-PSK), no IKEv1 XAuth |
| Shrew Soft VPN (2013, unmaintained) | ✅ | last resort on Windows |

## Diagnostic commands

macOS — list native VPN profiles (type/state) without digging through System Settings:
```
scutil --nc list
```
Shows profiles like `* (Disconnected) <UUID> IPSec "HOME" [IPSec]`. "IPSec" type = IKEv1; "VPN (IKEv2)" = IKEv2.

Check your current network position before assuming "outside home":
```
ipconfig getifaddr en0          # LAN IP (e.g. 192.168.178.x = still home)
route -n get default            # gateway + interface
```

Identify a Fritz!Box model/firmware unauthenticated (see above). Logged-in users are also visible in `login_sid.lua` (`<Users><User>fausto</User>…`).

## Pitfalls

- **Don't assume the failing device is where Hermes runs.** Check whether strongSwan/`ipsec`/`charon` exists at all before diagnosing a "strongSwan problem": `which ipsec; brew list | grep -i swan; ps aux | grep -iE 'charon|swan|racoon|ikev'`.
- **"I need an IKEv1 client" ≠ "install strongSwan".** strongSwan (app and daemon) is the wrong tool for IKEv1-PSK. Lead with the server's actual protocol, not the tool the user named.
- **EOL home router with IKEv1-only VPN → the real fix is replacement**, not a client hack. Fritz!Box 7490 has no WireGuard and no IKEv2; flag the strategic fix (WireGuard-capable box) even while giving an immediate client workaround.
- IKEv1 + PSK + XAuth is cryptographically weak. Note it, but don't lecture — the user is often stuck with legacy hardware.

## References
- `references/fritzbox-ikev1-android.md` — FRITZ!Box IPSec specifics (IKEv1+XAuth+PSK, algo limitations) and strongSwan/framework support facts with sources.
