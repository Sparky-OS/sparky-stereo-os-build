# SPDX-License-Identifier: GPL-3.0-or-later
"""One synthetic paired panel in a disposable network namespace with only lo."""
import hashlib
import json
import re
import socket
import ssl
import subprocess
from pathlib import Path

ADDRESS = "192.0.2.1"


def listener(port):
    sock = socket.socket()
    sock.bind((ADDRESS, port))
    sock.listen(1)
    sock.settimeout(12)
    return sock


def certificate(cert, key, name):
    subprocess.run([
        "openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes",
        "-keyout", key, "-out", cert, "-subj", "/CN=" + name, "-days", "1",
    ], check=True, stderr=subprocess.DEVNULL)


def describe(conn, identity):
    conn.settimeout(3)
    if not conn.makefile("rb").readline(4096).startswith(b"GET /phone.xml "):
        raise ValueError("Unexpected description request")
    xml = (f'<headset xmlns="urn:sparky-os:headset:1"><identity>{identity}</identity>'
           '<controlPort>12300</controlPort></headset>').encode()
    conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/xml\r\nConnection: close\r\n"
                 b"Content-Length: " + str(len(xml)).encode() + b"\r\n\r\n" + xml)
    print("Targeted description read")


def grant(msg, panel):
    if (msg["identity"] != panel["identity"] or msg["username"] != "panel"
            or msg["security"] != "nla" or not 1 <= msg["port"] <= 65535
            or not re.fullmatch("[a-f0-9]{64}", msg["certificateFingerprint"])
            or not msg["password"]):
        raise ValueError("Incorrect endpoint or grant")
    for key in ("width", "height", "splitEye", "refreshMilliHz", "anySize"):
        if msg["panel"][key] != panel[key]:
            raise ValueError("Grant changed " + key)
    Path("secret").write_text(msg["password"])
    Path("pin").write_text(msg["certificateFingerprint"])
    Path("endpoint.tmp").write_text(str(msg["port"]))
    Path("endpoint.tmp").rename("endpoint")
    print("Received lease grant 2340x1080 NLA with SHA256 pin")


def main():
    if Path.home() != Path("/tmp/row/home") or Path.cwd() != Path("/tmp/row"):
        raise RuntimeError("Use a disposable rig home")
    root = Path.home() / ".config/kdeconnect"
    root.mkdir(parents=True)
    certificate(root / "certificate.pem", root / "privateKey.pem", "pc")
    certificate("phone.pem", "phone.key", "panel")
    pem = Path("phone.pem").read_text()
    identity = hashlib.sha256(ssl.PEM_cert_to_DER_cert(pem)).hexdigest()
    (root / "trusted_devices").write_text(
        '[test]\nname=Test headset\ncertificate="@ByteArray(' + pem.replace("\n", "\\n") + ')"\n')
    panel = json.loads(Path("panel.json").read_text())
    panel["identity"] = identity
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain("phone.pem", "phone.key")
    ctx.load_verify_locations(str(root / "certificate.pem"))
    ctx.verify_mode = ssl.CERT_REQUIRED
    with listener(12299) as http, listener(12300) as control:
        Path("prepared").touch()
        with http.accept()[0] as conn:
            describe(conn, identity)
        with control.accept()[0] as wire:
            wire.settimeout(15)
            with ctx.wrap_socket(wire, server_side=True) as conn:
                if conn.getpeercert(True) != ssl.PEM_cert_to_DER_cert((root / "certificate.pem").read_text()):
                    raise ValueError("Unexpected computer")
                print("Paired TLS control established")
                conn.sendall(json.dumps(dict(panel=panel)).encode() + b"\n")
                for raw in conn.makefile("rb"):
                    msg = json.loads(raw)
                    if msg["action"] == "ping":
                        conn.sendall(b'{"action":"pong"}\n')
                    elif msg["action"] == "connect" and not Path("endpoint").exists():
                        grant(msg, panel)
                    else:
                        raise ValueError("Unexpected control action")
                print("Control disconnected")


if __name__ == "__main__":
    main()
