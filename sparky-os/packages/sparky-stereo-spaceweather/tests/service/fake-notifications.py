#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""fake-notifications.py LOG: a stand-in desktop notification server on the session bus; each Notify is one JSON line in LOG."""
import json
import sys
from gi.repository import Gio, GLib

XML = '''<node><interface name="org.freedesktop.Notifications">
<method name="Notify"><arg type="s" direction="in"/><arg type="u" direction="in"/><arg type="s" direction="in"/>
<arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="as" direction="in"/><arg type="a{sv}" direction="in"/>
<arg type="i" direction="in"/><arg type="u" direction="out"/></method>
<method name="GetServerInformation"><arg type="s" direction="out"/><arg type="s" direction="out"/><arg type="s" direction="out"/><arg type="s" direction="out"/></method>
</interface></node>'''
count = [0]


def call(conn, sender, path, iface, method, params, inv):
	if method == 'Notify':
		app, _, icon, summary, body = params.unpack()[:5]
		count[0] += 1
		with open(sys.argv[1], 'a') as out:
			out.write(json.dumps({'app': app, 'icon': icon, 'summary': summary, 'body': body}) + '\n')
		inv.return_value(GLib.Variant('(u)', (count[0],)))
	else:
		inv.return_value(GLib.Variant('(ssss)', ('standin', 'sw857', '1', '1.2')))


def acquired(conn, name):
	conn.register_object('/org/freedesktop/Notifications', Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], call, None, None)


Gio.bus_own_name(Gio.BusType.SESSION, 'org.freedesktop.Notifications', Gio.BusNameOwnerFlags.NONE, None, acquired,
	lambda *a: sys.exit('name lost'))
GLib.MainLoop().run()
