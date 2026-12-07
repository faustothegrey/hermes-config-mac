# FRITZ!Box IPSec + Android / legacy IKEv1 detail

Session notes from diagnosing a FRITZ!Box 7490 remote-access VPN that a modern Android tablet couldn't connect to (built-in VPN menu showed only IKEv2 options).

## The core mismatch

- **FRITZ!Box 7490** (2013-era, EOL hardware) remote-access VPN is **IPSec = IKEv1 + PSK + XAuth** (Cisco-style Xauth). It does NOT do certificates, IKEv2, or WireGuard.
- Modern clients dropped exactly this combo:
  - strongSwan Android app → IKEv2-only, no PSK (never had it).
  - Many Android OEM skins removed "IPSec Xauth PSK" from Settings → VPN.
- Result: no free, maintained IKEv1-PSK-XAuth client remains for such tablets.

## strongSwan facts (sourced)

- strongSwan **6.1.0** release notes / What's New: "IKEv1 is now disabled by default. Support will be removed in a future release, likely within the next year." Re-enable at compile time with `--enable-ikev1`.
  - src: https://docs.strongswan.org/docs/latest/news/whatsNew.html
  - src: https://github.com/strongswan/strongswan/releases
- strongSwan **Android client** official docs ("Known Limitations"): "Only IKEv2 is supported … PSK authentication is not supported" (server always authenticated by RSA/ECDSA cert). So it can never match a Fritz!Box PSK tunnel.
  - src: https://docs.strongswan.org/docs/latest/os/androidVpnClient.html
- Older strongSwan APKs (≤ 2.3.2, pre-2023) still carried IKEv1 + XAuth PSK (feature #415 "IKEv1 XAuth RSA" implies the PSK variant already existed; dropped when the app tracked the 6.x daemon).

## Android built-in IKEv1 weakness (sourced)

- AOSP's built-in IPsec client is a patched `ipsec-tools` (racoon); it only proposes **legacy algorithms** — MODP1024 DH and weaker. If the server offers MODP2048/stronger only, negotiation silently fails.
  - src: StackOverflow answer 79347362 (Douglas Kosovic), "Connecting to IPsec IKEv1 VPN Server on Android devices".
- Some modern Android versions additionally flag IKEv1 / IKEv2-PSK VPNs as "not secure".
  - src: https://fritz.com/…/3692 android reports VPN not secure

## Working clients for FRITZ!Box IKEv1+XAuth+PSK

1. Android built-in "IPSec Xauth PSK" — works on stock Android that still ships it (AVM's documented path).
2. Old strongSwan APK (≤2.3.2) via trusted APK archive — carries IKEv1 Xauth PSK.
3. NCP Secure Entry Client (commercial, full IPsec) — AVM-era Android recommendation.
4. macOS built-in "Cisco IPSec" profile — still IKEv1-capable.
5. Shrew Soft VPN (2013, unmaintained) — Windows last resort.
   - src: superuser.com/q/1566117 (FritzBox 7490 + Windows 10, no IKEv1 Xauth in built-in client).

## AVM's own Android guide flow

FRITZ!Box UI → Internet → Permit Access → VPN (IPSec) → per-user "VPN Settings" exposes the params (server address, PSK/identifier, XAuth username/password). Android side: Settings → Network & Internet → VPN → new profile → "IPSec Xauth PSK".
  - src: https://fritz.com/en/apps/knowledge-base/fritz-box-7490/1060_setting-up-an-ipsec-vpn-to-the-fritz-box-in-android

## Strategic note

FRITZ!Box 7490 is EOL and IKEv1-only — the durable fix is replacing it with a WireGuard-capable box (7590/5530/6591, or a GL.iNet/Tailscale appliance), after which the official WireGuard Android app connects via QR code in seconds and is robust behind NAT/LTE. This matches the user's own prior note that "WireGuard is more robust than IPSec behind NAT/LTE".
