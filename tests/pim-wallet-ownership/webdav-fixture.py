#!/usr/bin/env python3
"""Loopback-account DAV fixture for the isolated proof network."""
import base64
import hmac
import io
import json
import ssl
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit
from xml.sax.saxutils import escape


ROOT = Path("/bench")
USER = "pimlab"
REALM = "PIM66 Local DAV"
TOKEN = (ROOT / "fixture-auth").read_text().strip()
BASIC = "Basic " + base64.b64encode(f"{USER}:{TOKEN}".encode()).decode()
FIXTURE_TEXT = b"Independent DAV receipt\n"


class DavHandler(BaseHTTPRequestHandler):
    def log_message(self, _format, *_args):
        pass

    def send(self, code, data=b"", mime=None, **headers):
        self.send_response(code)
        self.send_header("DAV", "1, 2")
        self.send_header("Content-Length", str(len(data)))
        if mime:
            self.send_header("Content-Type", mime)
        for name, value in headers.items():
            self.send_header(name.replace("_", "-"), value)
        self.end_headers()
        if data and self.command != "HEAD":
            self.wfile.write(data)

    def authenticate(self):
        authorized = hmac.compare_digest(self.headers.get("Authorization", ""), BASIC)
        # Audit only protocol, path and authorization outcome.
        print(f"{self.command}\t{urlsplit(self.path).path}\tauthorized={int(authorized)}", flush=True)
        if not authorized:
            self.send(401, WWW_Authenticate=f'Basic realm="{REALM}"')
        return authorized

    def do_OPTIONS(self):
        self.send(200, Allow="OPTIONS, HEAD, GET, PROPFIND")

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        path = urlsplit(self.path).path
        if path == "/status.php":
            info = {"installed": True, "maintenance": False, "version": "31.0.0.1",
                    "versionstring": "31.0.0", "productname": "Nextcloud"}
            self.send(200, json.dumps(info).encode(), "application/json")
        elif path in ("/health", "/"):
            self.send(200, b"PIM66 local fixture\n", "text/plain")
        elif path.endswith("/tone.wav"):
            if not self.authenticate():
                return
            stream = io.BytesIO()
            with wave.open(stream, 'wb') as tone:
                tone.setparams((1, 2, 8000, 0, 'NONE', 'not compressed'))
                tone.writeframes(bytes(32000))
            self.send(200, stream.getvalue(), "audio/wav")
        elif self.authenticate():
            payload = FIXTURE_TEXT if path.endswith("/hello.txt") else b""
            self.send(200, payload, "text/plain")

    def do_PROPFIND(self):
        body_len = int(self.headers.get("Content-Length", "0"))
        if body_len:
            self.rfile.read(body_len)
        if not self.authenticate():
            return
        path = urlsplit(self.path).path
        is_file = path.endswith("/hello.txt")
        folder = path if path.endswith("/") else path + "/"
        entries = [self.describe(path if is_file else folder, is_file)]
        if not is_file and self.headers.get("Depth") != "0":
            entries.append(self.describe(folder + "hello.txt", True))
        result = '<d:multistatus xmlns:d="DAV:">' + "".join(entries) + "</d:multistatus>"
        self.send(207, result.encode(), "application/xml; charset=utf-8")

    @staticmethod
    def describe(path, is_file):
        name = "hello.txt" if is_file else "PIM66 files"
        resource_type = "" if is_file else "<d:collection/>"
        length = len(FIXTURE_TEXT) if is_file else 0
        content_type = "text/plain" if is_file else "httpd/unix-directory"
        return (
            "<d:response><d:href>" + escape(path) + "</d:href><d:propstat>"
            f"<d:prop><d:displayname>{name}</d:displayname>"
            f"<d:resourcetype>{resource_type}</d:resourcetype>"
            f"<d:getcontentlength>{length}</d:getcontentlength>"
            f"<d:getcontenttype>{content_type}</d:getcontenttype>"
            "</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>"
        )


with ThreadingHTTPServer(("0.0.0.0", 443), DavHandler) as server:
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(ROOT / "fixture-cert.pem", ROOT / "fixture-key.pem")
    server.socket = context.wrap_socket(server.socket, server_side=True)
    server.serve_forever()
