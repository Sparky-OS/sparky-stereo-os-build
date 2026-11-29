#!/usr/bin/env python3
"""Check fixture reachability from the isolated VM, without relying on its PIM clients."""
import base64
import http.client
import imaplib
import json
import smtplib
from email.message import EmailMessage
from pathlib import Path
import urllib.request

HOST = "pim66-fixture.test"
USER = "pimlab"
password = Path("/run/pim66-fixture-auth").read_text().strip()

with imaplib.IMAP4(HOST, 143, timeout=8) as inbox:
    inbox.login(USER, password)
    status, _items = inbox.select("INBOX", readonly=True)
    assert status == "OK"
    _, messages = inbox.search(None, "HEADER", "Message-ID", "<pim66-imap@pim66-fixture.test>")
    assert messages[0]
    _, content = inbox.fetch(messages[0].split()[0], "(RFC822)")
    assert any(isinstance(part, tuple) and b"PIM66 inbox receipt." in part[1] for part in content)
print("IMAP retrieved the seeded message")

with smtplib.SMTP(HOST, 2525, timeout=8) as outgoing:
    message = EmailMessage()
    message["From"] = f"{USER}@{HOST}"
    message["To"] = f"sink@{HOST}"
    message["Subject"] = "PIM66 SMTP fixture"
    message["Message-ID"] = "<pim66-smtp@pim66-fixture.test>"
    message.set_content("Local SMTP receipt.")
    assert not outgoing.send_message(message)
print("SMTP accepted the local test message")

with urllib.request.urlopen(f"https://{HOST}/status.php", timeout=8) as response:
    assert json.load(response)["productname"] == "Nextcloud"
print("Nextcloud-kind status is reachable over fixture TLS")

auth = "Basic " + base64.b64encode(f"{USER}:{password}".encode()).decode()
ical = b"BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//PIM66//DAv fixture//EN\r\nBEGIN:VEVENT\r\nUID:pim66-calendar\r\nDTSTAMP:20261125T000000Z\r\nDTSTART:20261201T120000Z\r\nSUMMARY:PIM66 calendar receipt\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
vcard = b"BEGIN:VCARD\r\nVERSION:3.0\r\nUID:pim66-card\r\nFN:PIM66 Contact Receipt\r\nN:Receipt;PIM66 Contact;;;\r\nEND:VCARD\r\n"


def dav(method, path, *, payload=None, headers=None):
    headers = dict(headers or {})
    headers["Authorization"] = auth
    conn = http.client.HTTPConnection(HOST, 5232, timeout=8)
    try:
        conn.request(method, path, body=payload, headers=headers)
        response = conn.getresponse()
        return response.status, response.read()
    finally:
        conn.close()


for coll, ns, kind, filename, mime, payload in [
    ("calendar", "urn:ietf:params:xml:ns:caldav", "calendar", "item.ics", "text/calendar", ical),
    ("contacts", "urn:ietf:params:xml:ns:carddav", "addressbook", "card.vcf", "text/vcard", vcard),
]:
    path = f"/{USER}/{coll}/"
    props = (
        f'<D:mkcol xmlns:D="DAV:" xmlns:x="{ns}"><D:set><D:prop>'
        f'<D:resourcetype><D:collection/><x:{kind}/></D:resourcetype>'
        f'</D:prop></D:set></D:mkcol>'
    )
    code, _ = dav("MKCOL", path, payload=props, headers={"Content-Type": "application/xml"})
    assert code in (201, 405), (coll, code)
    code, _ = dav("PUT", path + filename, payload=payload, headers={"Content-Type": mime})
    assert code in (201, 204), (coll, code)
    code, result = dav("PROPFIND", path, headers={"Depth": "1"})
    assert code == 207 and filename.encode() in result, (coll, code)
    code, result = dav("GET", path + filename)
    assert code == 200 and b"PIM66" in result, (coll, code)
    print(f"DAV {kind} returned the seeded item")
