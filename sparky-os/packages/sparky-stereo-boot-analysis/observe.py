#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Read a Plasma session's window events and record the first complete boot."""

import argparse
import json
import os
from pathlib import Path
import select
import socket
import subprocess
import time

from boot_record import (
    AUTOMATIC_LOGIN, DESKTOP_MESSAGE, MeasurementError, SESSION_PROPERTIES,
    SYSTEM_PROPERTIES, boot_phases, command, journal, mark, positive_integer,
    properties, save_record,
)
from findings import UNIT_PROPERTIES, derive, ordered_path
from fstab_edit import FSTAB, LOCK, apply, reportable_entries

PACKAGE = "sparky-stereo-boot-analysis"
DIRECTORY = Path("/var/lib/sparky-stereo-boot-analysis")
SOCKET = "/run/sparky-stereo-boot-analysis.sock"
KWIN = ("_EXE=/usr/bin/kwin_wayland", "_EXE=/usr/bin/kwin_x11")
KWIN_UNITS = ("plasma-kwin_wayland.service", "plasma-kwin_x11.service")
READY = "js: SPARKY_BOOT_READY"
GREETER = "js: SPARKY_BOOT_GREETER"
SPLASH = "js: SPARKY_BOOT_SPLASH_GONE"
SCOPE = "seat0"


def boot_id():
    return Path("/proc/sys/kernel/random/boot_id").read_text().strip().replace("-", "")


def records():
    try:
        result = json.loads((DIRECTORY / "history.json").read_text(encoding="utf-8"))
    except FileNotFoundError:
        return []
    if not isinstance(result, list) or any(not isinstance(row, dict) for row in result):
        raise MeasurementError("invalid-history")
    return result


def problem(key, message, *args, evidence=""):
    command("/usr/bin/sparky-stereo-problems", "keep", "--boot", "--quiet",
            "--severity", "notice", "--output", evidence, PACKAGE, key, message, *map(str, args))


def clear(key):
    command("/usr/bin/sparky-stereo-problems", "clear", "--boot", PACKAGE, key)


def local_session():
    selected = command("loginctl", "show-seat", SCOPE, "-p", "ActiveSession", "--value").strip()
    if not selected:
        raise MeasurementError("no-local-desktop-session")
    info = properties(("loginctl", "show-session", "--", selected), SESSION_PROPERTIES)
    if info.get("Seat") != SCOPE or info.get("Class") != "user" or info.get("Type") not in {"wayland", "x11"}:
        raise MeasurementError("no-local-desktop-session")
    return info


def timestamp(entry):
    return int(entry["__MONOTONIC_TIMESTAMP"]) if entry else None


def first(logs, identifier, units, message, **times):
    entries = [mark(logs, identifier, unit, lambda text: text == message, **times) for unit in units]
    return min((line for line in entries if line), default=None, key=timestamp)


def units(reader, names):
    if not names:
        return []
    output = command(
        *reader, "show", *(f"--property={name}" for name in UNIT_PROPERTIES), "--", *names,
    )
    return [
        props for block in output.strip().split("\n\n")
        if (props := dict(line.split("=", 1) for line in block.splitlines() if "=" in line)).get("Id")
    ]


def unfinished_jobs(limit, field, *matches):
    text = command(
        "journalctl", "-b", "--no-pager", "-o", "json",
        f"--output-fields=MESSAGE,{field},JOB_RESULT,JOB_TYPE", *matches, "JOB_TYPE=start",
    )
    messages = {}
    for line in text.splitlines():
        log = json.loads(line)
        if timestamp(log) > limit or log.get("JOB_RESULT") in {None, "done"}:
            continue
        unit = log.get(field)
        if isinstance(unit, str):
            messages.setdefault(unit, log)
    return messages


def job_problems(path, system_limit, usable, user):
    jobs = {
        "system": unfinished_jobs(system_limit, "UNIT", "_PID=1"),
        "session": unfinished_jobs(usable, "USER_UNIT", "_COMM=systemd", f"_SYSTEMD_UNIT=user@{user}.service"),
    }
    system_units = {item["unit"] for item in path if item["scope"] == "system"}
    result = []
    contents = FSTAB.read_bytes()
    for device, entry in reportable_entries(contents):
        timed_out = jobs["system"].get(device, {})
        if device in system_units and timed_out.get("JOB_RESULT") == "timeout":
            result.append({"kind": "drive-timeout", "unit": device, **entry,
                           "evidence": timed_out.get("MESSAGE", "")})
    for item in path:
        unit, scope = item["unit"], item["scope"]
        log = jobs[scope].get(unit, {})
        if unit.endswith(".service") and log.get("JOB_RESULT") == "failed":
            result.append({"kind": "failed-unit", "unit": unit, "scope": scope,
                           "evidence": log.get("MESSAGE", "")})
    return result


def snapshot():
    identifier = boot_id()
    session = local_session()
    user = positive_integer(session.get("User"))
    session_start = positive_integer(session.get("TimestampMonotonic"))
    if user is None or session_start is None:
        raise MeasurementError("session-timestamp-missing")
    events = journal(f"_UID={user}", *KWIN, pattern=r"^js: SPARKY_BOOT_(READY|SPLASH_GONE)$")
    ready = first(events, identifier, KWIN_UNITS, READY, earliest=session_start)
    if not ready:
        raise MeasurementError("plasma-presentation-marker-missing")
    usable = timestamp(ready)
    containment = journal(f"_UID={user}", "_EXE=/usr/bin/plasmashell",
                          pattern=r"^kde\.plasmashell: Plasma Shell startup completed$")
    shell = first(containment, identifier, ("plasma-plasmashell.service",), DESKTOP_MESSAGE, earliest=session_start)
    splash = first(events, identifier, KWIN_UNITS, SPLASH, earliest=session_start)
    automatic = session.get("Service") in AUTOMATIC_LOGIN
    greeter = None
    if not automatic:
        events = journal("_SYSTEMD_USER_UNIT=plasma-login-kwin_wayland.service", *KWIN,
                         pattern=r"^js: SPARKY_BOOT_GREETER$")
        greeter = first(events, identifier, ("plasma-login-kwin_wayland.service",), GREETER, latest=session_start)
    system_limit = timestamp(greeter) or session_start
    phases = boot_phases(properties(("systemctl", "show"), SYSTEM_PROPERTIES))
    path = []
    for scope, root, reader, limit in (
        ("system", "display-manager.service", ["systemctl"], system_limit),
        ("session", "plasma-workspace.target", ["systemctl", "--user", "--machine", f"{user}@.host"], usable),
    ):
        if scope == "session":
            import pwd
            reader[3] = pwd.getpwuid(user).pw_name + "@.host"
        path.extend({"scope": scope, **item} for item in ordered_path(root, lambda names: units(reader, names), limit))
    return {
        "version": 2, "boot_id": identifier,
        "realtime_us": positive_integer(ready.get("__REALTIME_TIMESTAMP")),
        "automatic_login": automatic, **phases,
        "greeter_from_kernel_us": timestamp(greeter),
        "session_from_kernel_us": session_start,
        "desktop_from_kernel_us": timestamp(shell),
        "splash_from_kernel_us": timestamp(splash),
        "usable_from_kernel_us": usable,
        "path": path, "boot_problems": job_problems(path, system_limit, usable, user),
    }


def wait_for_record():
    if any(row.get("boot_id") == boot_id() for row in records()):
        return
    with subprocess.Popen([
        "journalctl", "-b", "-f", "--lines=all", "--no-pager", "--quiet", "-o", "cat",
        "--grep=^js: SPARKY_BOOT_READY$", *KWIN,
    ], stdout=subprocess.PIPE, text=True) as stream:
        try:
            if not select.select([stream.stdout], [], [], 90)[0] or not stream.stdout.readline():
                raise MeasurementError("plasma-presentation-marker-missing")
            record = snapshot()
        finally:
            stream.terminate()
            stream.wait(timeout=5)
    record["findings"] = derive(record, records())
    if save_record(DIRECTORY, record):
        clear("measurement")
        for notice in record["findings"]:
            kind = notice["kind"]
            if kind == "failed-unit":
                # The system manager's existing failure handler covers system units.
                if notice["scope"] == "session":
                    problem(f"failed:{notice['unit']}", "LOCAL6", notice["unit"], evidence=notice["evidence"])
                continue
            if kind == "drive-timeout":
                problem(f"drive:{notice['line']}", "LOCAL4", notice["source"], notice["mount"],
                        evidence=notice["evidence"])
            elif kind == "slow-boot":
                problem("slow-boot", "LOCAL2")
            elif kind == "slow-unit":
                problem(f"slow:{notice['scope']}:{notice['unit']}", "LOCAL3", notice["unit"])


def read_record():
    record = next((row for row in reversed(records()) if row.get("boot_id") == boot_id()), None)
    problems = json.loads(command("/usr/bin/sparky-stereo-problems", "list", "--json", PACKAGE))
    return {"latest": record, "history": records(), "problems": problems}


def repair(index, digest):
    if os.geteuid() != 0:
        raise MeasurementError("authorization-required")
    report = next((row for row in records() if row.get("boot_id") == boot_id()), {})
    if not any(item.get("kind") == "drive-timeout" and item["line"] == index and item["digest"] == digest
               for item in report.get("findings", [])):
        raise MeasurementError("fstab-entry-unavailable")
    apply(FSTAB, LOCK, index, digest)
    clear(f"drive:{index}")


def main():
    parser = argparse.ArgumentParser()
    actions = parser.add_subparsers(dest="command", required=True)
    for name in ("read", "wake", "record"):
        actions.add_parser(name)
    update = actions.add_parser("repair")
    update.add_argument("index", type=int)
    update.add_argument("digest")
    args = parser.parse_args()
    try:
        if args.command == "wake":
            with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as client:
                client.settimeout(2)
                client.sendto(b"record", SOCKET)
        elif args.command == "record":
            with socket.socket(fileno=3) as trigger:
                trigger.setblocking(False)
                while select.select([trigger], [], [], 0)[0]:
                    trigger.recv(16)
            wait_for_record()
        elif args.command == "read":
            print(json.dumps(read_record()))
        else:
            repair(args.index, args.digest)
    except (MeasurementError, OSError, ValueError, subprocess.SubprocessError) as error:
        if args.command == "record":
            try:
                problem("measurement", "LOCAL1", error, evidence=str(error))
            except (MeasurementError, OSError, subprocess.SubprocessError) as report_error:
                parser.exit(1, f"{error}\n{report_error}\n")
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
