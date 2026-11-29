#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare a snapshot with independent plaintext journal and D-Bus readings."""

import argparse
from decimal import Decimal
import json
import os
import re
import subprocess


def read(*args):
    return subprocess.run(
        args, check=True, capture_output=True, text=True, env={**os.environ, "LC_ALL": "C"},
    ).stdout.strip()


def timeline_ms(query, *terms):
    result = subprocess.run(
        ("journalctl", "-b", "-q", "-o", "short-monotonic", "--no-pager", "-g", query, *terms),
        check=False, capture_output=True, text=True, env={**os.environ, "LC_ALL": "C"},
    )
    if result.returncode and (result.returncode != 1 or result.stderr):
        raise RuntimeError(result.stderr.strip())
    return [
        int(Decimal(match) * 1_000_000)
        for match in re.findall(r"^\[\s*(\d+\.\d+)\]", result.stdout, flags=re.MULTILINE)
    ]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("record")
    options = parser.parse_args()
    with open(options.record, encoding="utf-8") as source:
        observed = json.load(source)

    active = read("loginctl", "show-seat", "seat0", "-p", "ActiveSession", "--value")
    session = int(read("loginctl", "show-session", active, "-p", "TimestampMonotonic", "--value"))
    service = read("loginctl", "show-session", active, "-p", "Service", "--value")
    automatic = service.endswith("-autologin")
    desktop = [
        t for t in timeline_ms(
            "Plasma Shell startup completed", "_SYSTEMD_USER_UNIT=plasma-plasmashell.service",
        ) if t >= session
    ][0]
    greeter = [
        t for t in timeline_ms("syncAndRender: frame rendered in", "_SYSTEMD_USER_UNIT=plasma-login.service")
        if t <= session
    ]
    # D-Bus reading is independent of the collector's systemctl output parsing.
    def system_time(name):
        output = read(
            "busctl", "--system", "get-property", "org.freedesktop.systemd1",
            "/org/freedesktop/systemd1", "org.freedesktop.systemd1.Manager", name,
        )
        return int(output.split()[-1])

    firmware = system_time("FirmwareTimestampMonotonic")
    loader = system_time("LoaderTimestampMonotonic")
    initrd = system_time("InitRDTimestampMonotonic")
    userspace = system_time("UserspaceTimestampMonotonic")
    kernel = system_time("KernelTimestamp")
    finish = system_time("FinishTimestampMonotonic")
    expected = {
        "automatic_login": automatic,
        "firmware_us": firmware - loader if firmware > loader > 0 else None,
        "loader_us": loader or None,
        "kernel_us": (initrd or userspace) if kernel else None,
        "initrd_us": userspace - initrd if initrd and userspace >= initrd else None,
        "greeter_from_kernel_us": None if automatic or not greeter else greeter[0],
        "session_from_kernel_us": session,
        "desktop_from_kernel_us": desktop,
    }
    for key, value in expected.items():
        assert observed[key] == value, (key, observed[key], value)
    print(json.dumps({
        "expected": expected, "journal_tolerance_us": 0,
        "display_manager_service": service, "finish_timestamp_reference_us": finish,
    }, indent=2))


if __name__ == "__main__":
    main()
