#!/usr/bin/env python3
"""Probe an RFB/VNC endpoint: banner + advertised security types.

Usage: python3 rfb_probe.py [host] [port]     (default 127.0.0.1 5901)

Why: the server *tells you* its security-type list in the first bytes, which
decides which client can talk to it. Run this through the SSH tunnel: if it
answers "RFB 003.008", the tunnel and the server are both fine and any client
failure is a protocol/security mismatch, not a network problem.

Security type codes: 1=None (no auth) 2=VncAuth 16=Tight 18=TLS 19=VeNCrypt
30/33/35=Apple/ARD. macOS Screen Sharing.app rejects [1] (None); TigerVNC
accepts it with -SecurityTypes None.
"""
import socket
import sys

NAMES = {
    1: "None (no auth)",
    2: "VncAuth",
    16: "Tight",
    18: "TLS",
    19: "VeNCrypt",
    30: "Apple",
    33: "Apple (ARD)",
    35: "Apple (ARD)",
}

host = sys.argv[1] if len(sys.argv) > 1 else "127.0.0.1"
port = int(sys.argv[2]) if len(sys.argv) > 2 else 5901

sock = socket.create_connection((host, port), timeout=5)
sock.settimeout(5)

banner = sock.recv(12)
print("banner:", banner.decode(errors="replace").strip())
if not banner.startswith(b"RFB 003.008"):
    print("not an RFB 3.8 server -> security list not negotiated this way")
    sys.exit(0)

sock.sendall(b"RFB 003.008\n")
count = sock.recv(1)
if not count:
    print("connection closed after version exchange (server rejected client)")
    sys.exit(1)
count = count[0]
if count == 0:
    size = int.from_bytes(sock.recv(4), "big")
    reason = sock.recv(size).decode(errors="replace")
    print("server refused:", reason)
    sys.exit(1)

types = list(sock.recv(count))
print("n_security_types:", count)
print("security types:", [(t, NAMES.get(t, "?")) for t in types])
if types == [1]:
    print("hint: None only -> use TigerVNC (-SecurityTypes None); Screen Sharing.app will refuse")
sock.close()
