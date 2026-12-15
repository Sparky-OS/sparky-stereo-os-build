#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""fake-nm.py STATE_FILE: a stand-in NetworkManager on a private system bus, after the proof rig's
scripts/google-standin/fake-nm.py (skill stereo-proof-rig): Connectivity, Metered and State as NetworkManager names them.
STATE_FILE holds "unmetered" (Metered 2, State 70), "metered" (Metered 1), "guess-metered" (Metered 3) or "offline"
(State 20, Connectivity 1); a change is published with PropertiesChanged."""
import sys
from gi.repository import Gio, GLib

XML = '''<node><interface name="org.freedesktop.NetworkManager">
<property name="Connectivity" type="u" access="read"/><property name="Metered" type="u" access="read"/>
<property name="State" type="u" access="read"/><property name="NetworkingEnabled" type="b" access="read"/>
<property name="Version" type="s" access="read"/><property name="PrimaryConnection" type="o" access="read"/>
<method name="CheckConnectivity"><arg type="u" direction="out"/></method>
</interface></node>'''
STATE = sys.argv[1]
current = {'state': None}


def read():
	try:
		return open(STATE).read().strip() or 'unmetered'
	except OSError:
		return 'unmetered'


def value(name):
	s = current['state']
	return {'Connectivity': GLib.Variant('u', 1 if s == 'offline' else 4),
		'Metered': GLib.Variant('u', {'metered': 1, 'guess-metered': 3}.get(s, 2)),
		'State': GLib.Variant('u', 20 if s == 'offline' else 70), 'NetworkingEnabled': GLib.Variant('b', True),
		'Version': GLib.Variant('s', '1.58.1'), 'PrimaryConnection': GLib.Variant('o', '/')}[name]


def acquired(connection, name):
	info = Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0]
	connection.register_object('/org/freedesktop/NetworkManager', info,
		lambda c, s, p, i, m, params, inv: inv.return_value(GLib.Variant('(u)', (4,))),
		lambda c, s, p, i, prop: value(prop), None)

	def poll():
		state = read()
		if state != current['state']:
			current['state'] = state
			changed = GLib.Variant('(sa{sv}as)', ('org.freedesktop.NetworkManager',
				{k: value(k) for k in ('Metered', 'State', 'Connectivity')}, []))
			connection.emit_signal(None, '/org/freedesktop/NetworkManager', 'org.freedesktop.DBus.Properties',
				'PropertiesChanged', changed)
			print(state, flush=True)
		return True
	poll()
	GLib.timeout_add(200, poll)


current['state'] = read()
Gio.bus_own_name(Gio.BusType.SYSTEM, 'org.freedesktop.NetworkManager', Gio.BusNameOwnerFlags.NONE, None, acquired,
	lambda *a: sys.exit('name lost'))
GLib.MainLoop().run()
