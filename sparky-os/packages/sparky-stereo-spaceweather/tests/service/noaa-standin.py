#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""noaa-standin.py FIXTURES CONTROL_DIR CERT KEY: NOAA SWPC's two addresses on 127.0.0.1:443 over HTTPS, answered from the
study's samples, so no test ever reaches the agency. CONTROL_DIR/mode picks the answer:
  fresh      the aurora grid with its Observation Time 10 minutes ago and its Forecast Time CONTROL_DIR/lead minutes ahead
             (default 50) (default mode)
  past       the same with its Forecast Time 30 minutes ago
  runs       NOAA's model run every 5 minutes: the file of the run at or before now, Observation Time 10 minutes before
             the run, Forecast Time CONTROL_DIR/lead minutes after it, Last-Modified the run's time; a new run, a new body
  sample     the sample's bytes as fetched
  notfound   404 with NOAA's own 404 page
  reset      the connection closed with a reset after the request is read
  slow:N     the answer after N seconds
  html       200 with an HTML page instead of JSON
CONTROL_DIR/clock, when present, holds the time the stand-in takes as now (seconds since the epoch), for a test that
moves the program's clock (libfaketime). A matching If-None-Match or If-Modified-Since gets 304 with no body. Every request is one JSON line in
CONTROL_DIR/requests.jsonl: time, client address, method, path, HTTP version, every header, the answer's status and
bytes on the wire.
"""
import email.utils
import gzip
import hashlib
import http.server
import json
import os
import socket
import ssl
import struct
import sys
import threading
import time
from datetime import datetime, timedelta, timezone

FIXTURES, CONTROL, CERT, KEY = sys.argv[1:5]
GRID = open(os.path.join(FIXTURES, 'ovation-aurora-2026-12-15T0234Z.json'), 'rb').read()
FLARE = open(os.path.join(FIXTURES, 'xray-flares-latest-2026-12-15T0235Z.json'), 'rb').read()
MISSING = open(os.path.join(FIXTURES, 'missing-404.html'), 'rb').read()
PATHS = {'/json/ovation_aurora_latest.json': 'grid', '/json/goes/primary/xray-flares-latest.json': 'flare'}
lock = threading.Lock()
# a body keeps its validators until the mode or CONTROL_DIR/generation changes, as NOAA's file does between model runs
bodies = {}


def mode():
	try:
		return open(os.path.join(CONTROL, 'mode')).read().strip() or 'fresh'
	except OSError:
		return 'fresh'


def iso(t):
	return t.strftime('%Y-%m-%dT%H:%M:00Z')


def clock():
	try:
		return datetime.fromtimestamp(float(open(os.path.join(CONTROL, 'clock')).read()), timezone.utc)
	except (OSError, ValueError):
		return datetime.now(timezone.utc)


def lead():
	try:
		return int(open(os.path.join(CONTROL, 'lead')).read())
	except (OSError, ValueError):
		return 50


def generation():
	try:
		return open(os.path.join(CONTROL, 'generation')).read().strip()
	except OSError:
		return ''


def body_for(kind, current):
	now = clock().replace(second=0, microsecond=0)
	if current == 'runs':
		now = now.replace(minute=now.minute - now.minute % 5)
	key = (kind, current, generation(), lead(), now if current == 'runs' else None)
	with lock:
		if key not in bodies:
			if kind == 'flare':
				data = json.loads(FLARE)
				data[0]['time_tag'] = iso(now)
				body = json.dumps(data).encode()
			elif current == 'sample':
				body = GRID
			else:
				ahead = lead() if current != 'past' else -30
				head, rest = GRID.split(b'"Data Format"', 1)
				head = json.dumps({'Observation Time': iso(now - timedelta(minutes=10)),
					'Forecast Time': iso(now + timedelta(minutes=ahead))})[:-1].encode() + b', '
				body = head + b'"Data Format"' + rest
			etag = '"%s"' % hashlib.sha256(body).hexdigest()[:16]
			bodies[key] = (body, etag, email.utils.format_datetime(now, usegmt=True))
		return bodies[key]


class Handler(http.server.BaseHTTPRequestHandler):
	protocol_version = 'HTTP/1.1'

	def log_message(self, *args):
		pass

	def record(self, status, wire):
		line = {'time': datetime.now(timezone.utc).isoformat(timespec='seconds'), 'client': self.client_address[0],
			'method': self.command, 'path': self.path, 'version': self.request_version,
			'headers': [[k, v] for k, v in self.headers.items()], 'status': status, 'wire_bytes': wire}
		with lock, open(os.path.join(CONTROL, 'requests.jsonl'), 'a') as out:
			out.write(json.dumps(line) + '\n')

	def answer(self, status, body, headers):
		self.send_response(status)
		for k, v in headers:
			self.send_header(k, v)
		self.send_header('Content-Length', str(len(body)))
		self.end_headers()
		if body and self.command != 'HEAD':
			self.wfile.write(body)
		self.record(status, len(body))

	def do_GET(self):
		current = mode()
		kind = PATHS.get(self.path)
		if current.startswith('slow:'):
			time.sleep(float(current.split(':', 1)[1]))
			current = 'fresh'
		if current == 'reset':
			self.record('reset', 0)
			self.connection.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
			self.connection.close()
			self.close_connection = True
			return
		if kind is None or current == 'notfound':
			return self.answer(404, MISSING, [('Content-Type', 'text/html; charset=iso-8859-1')])
		if current == 'html' and kind == 'grid':
			return self.answer(200, b'<html><body>maintenance</body></html>', [('Content-Type', 'text/html')])
		body, etag, modified = body_for(kind, current)
		common = [('Cache-Control', 'max-age=60'), ('ETag', etag), ('Last-Modified', modified)]
		if self.headers.get('If-None-Match') == etag or (self.headers.get('If-None-Match') is None
				and self.headers.get('If-Modified-Since') == modified):
			return self.answer(304, b'', common)
		if 'gzip' in (self.headers.get('Accept-Encoding') or ''):
			return self.answer(200, gzip.compress(body, mtime=0), common + [('Content-Type', 'application/json'),
				('Content-Encoding', 'gzip'), ('Vary', 'Accept-Encoding')])
		return self.answer(200, body, common + [('Content-Type', 'application/json')])


context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(CERT, KEY)
context.set_alpn_protocols(['http/1.1'])
server = http.server.ThreadingHTTPServer(('127.0.0.1', 443), Handler)
server.socket = context.wrap_socket(server.socket, server_side=True)
open(os.path.join(CONTROL, 'standin-ready'), 'w').write('ready\n')
server.serve_forever()
