#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""fake-systemd.py LOG [--exec PATH] [--journal FILE] [--login-start SECONDS] [--tick SECONDS] [--unit NAME]

A stand-in for the person's systemd (org.freedesktop.systemd1 on the session bus) for one oneshot service and its timer,
NAME.service and NAME.timer (NAME: sparky-stereo-spaceweather unless given). A container rig has no systemd user
instance, so a program that asks systemd to start or stop its units needs this to be tested at all. Every StartUnit and
StopUnit call is one JSON line in LOG (time, method, unit, mode, the caller's process name); so is every start and end
of the service.
  StartUnit NAME.service  runs --exec (its output appended to --journal), one run at a time as systemd's start job does
  StartUnit NAME.timer    the timer active, its next elapse the service's last start + --tick, or at once when that has
                          passed (systemd's OnUnitActiveSec); a timer already active is left as it is
  StopUnit NAME.timer     the timer inactive and its next elapse dropped; a running service goes on
--login-start N: the timer active from the stand-in's start, its first elapse N seconds later (OnStartupSec: the unit is
enabled for every user, so a login starts it). Without it the timer starts inactive. --tick defaults to 300 (5 minutes).
"""
import argparse
import json
import os
import subprocess
import sys
import time
from datetime import datetime, timezone

from gi.repository import Gio, GLib

XML = '''<node><interface name="org.freedesktop.systemd1.Manager">
<method name="StartUnit"><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="o" direction="out"/></method>
<method name="StopUnit"><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="o" direction="out"/></method>
</interface></node>'''

parser = argparse.ArgumentParser()
parser.add_argument('log')
parser.add_argument('--exec', dest='program')
parser.add_argument('--journal')
parser.add_argument('--login-start', type=float)
parser.add_argument('--tick', type=float, default=300)
parser.add_argument('--unit', default='sparky-stereo-spaceweather')
args = parser.parse_args()
SERVICE, TIMER = args.unit + '.service', args.unit + '.timer'
state = {'jobs': 0, 'running': None, 'last_start': None, 'timer_active': False, 'elapse': None}


def log(**line):
	line = {'time': datetime.now(timezone.utc).isoformat(timespec='milliseconds'), **line}
	with open(args.log, 'a') as out:
		out.write(json.dumps(line) + '\n')


def caller(conn, sender):
	try:
		pid = conn.call_sync('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus',
			'GetConnectionUnixProcessID', GLib.Variant('(s)', (sender,)), GLib.VariantType('(u)'), 0, 1000, None).unpack()[0]
		return open('/proc/%d/comm' % pid).read().strip()
	except Exception as error:  # the caller may have gone already
		return 'unknown (%s)' % error


def run(why):
	if state['running'] is not None:
		log(event='merged', unit=SERVICE, why=why)
		return
	state['last_start'] = time.monotonic()
	if not args.program:
		log(event='run', unit=SERVICE, why=why, program=None)
		return
	out = open(args.journal, 'a') if args.journal else subprocess.DEVNULL
	child = subprocess.Popen([args.program], stdout=out, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL)
	state['running'] = child.pid
	log(event='run', unit=SERVICE, why=why, pid=child.pid)
	started = time.monotonic()

	def ended(pid, status):
		state['running'] = None
		log(event='exit', unit=SERVICE, pid=pid, status=os.waitstatus_to_exitcode(status), seconds=round(time.monotonic() - started, 3))
		if out is not subprocess.DEVNULL:
			out.close()
	GLib.child_watch_add(GLib.PRIORITY_DEFAULT, child.pid, ended)


def schedule(delay):
	if state['elapse'] is not None:
		GLib.source_remove(state['elapse'])

	def elapse():
		state['elapse'] = None
		if state['timer_active']:
			run('timer')
			schedule(args.tick)
		return False
	state['elapse'] = GLib.timeout_add(int(max(0, delay) * 1000), elapse)


def call(conn, sender, path, iface, method, params, inv):
	unit, mode = params.unpack()
	log(event='call', method=method, unit=unit, mode=mode, caller=caller(conn, sender))
	if unit not in (SERVICE, TIMER):
		inv.return_dbus_error('org.freedesktop.systemd1.NoSuchUnit', 'Unit %s not found.' % unit)
		return
	state['jobs'] += 1
	if method == 'StartUnit' and unit == SERVICE:
		run('StartUnit')
	elif method == 'StartUnit' and not state['timer_active']:
		state['timer_active'] = True
		since = None if state['last_start'] is None else time.monotonic() - state['last_start']
		schedule(0 if since is None else args.tick - since)
	elif method == 'StopUnit' and unit == TIMER and state['timer_active']:
		state['timer_active'] = False
		if state['elapse'] is not None:
			GLib.source_remove(state['elapse'])
			state['elapse'] = None
	inv.return_value(GLib.Variant('(o)', ('/org/freedesktop/systemd1/job/%d' % state['jobs'],)))


def acquired(conn, name):
	conn.register_object('/org/freedesktop/systemd1', Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], call, None, None)
	log(event='ready', login_start=args.login_start, tick=args.tick)
	if args.login_start is not None:
		state['timer_active'] = True
		schedule(args.login_start)


Gio.bus_own_name(Gio.BusType.SESSION, 'org.freedesktop.systemd1', Gio.BusNameOwnerFlags.NONE, None, acquired,
	lambda *a: sys.exit('name lost'))
GLib.MainLoop().run()
