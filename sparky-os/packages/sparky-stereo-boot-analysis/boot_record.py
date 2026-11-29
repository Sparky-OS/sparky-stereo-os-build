#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Read systemd and Plasma's records for the current startup."""

import argparse
import fcntl
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile


HISTORY_SIZE = 32
SYSTEM_PROPERTIES = (
    "FirmwareTimestampMonotonic",
    "LoaderTimestampMonotonic",
    "KernelTimestamp",
    "InitRDTimestampMonotonic",
    "UserspaceTimestampMonotonic",
    "SoftRebootsCount",
)
SESSION_PROPERTIES = ("User", "Service", "Seat", "Class", "Type", "TimestampMonotonic")
DESKTOP_MESSAGE = "kde.plasmashell: Plasma Shell startup completed"
GREETER_FRAME = re.compile(r"^qt\.scenegraph\.time\.renderloop: .* syncAndRender: frame rendered in ")
JOURNAL_FIELDS = (
    "_BOOT_ID", "_UID", "_EXE", "_SYSTEMD_USER_UNIT",
    "__MONOTONIC_TIMESTAMP", "__REALTIME_TIMESTAMP", "MESSAGE",
)
AUTOMATIC_LOGIN = {"plasmalogin-autologin", "sddm-autologin"}


class MeasurementError(Exception):
    """The available records do not establish a measurement."""


def command(*args, no_match=False):
    result = subprocess.run(
        args, check=False, capture_output=True, text=True, timeout=15,
        env={**os.environ, "LC_ALL": "C"},
    )
    if no_match and result.returncode == 1 and not result.stderr and not result.stdout:
        return ""
    if result.returncode:
        raise MeasurementError(result.stderr.strip() or args[0])
    return result.stdout


def properties(args, names):
    output = command(*args[:2], *(f"--property={name}" for name in names), *args[2:])
    return dict(line.split("=", 1) for line in output.splitlines() if "=" in line)


def positive_integer(value):
    if isinstance(value, str) and value.isascii() and value.isdecimal():
        integer = int(value)
        if 0 < integer < 2**64 - 1:
            return integer
    return None


def boot_phases(manager):
    if positive_integer(manager.get("SoftRebootsCount")):
        raise MeasurementError("soft-reboot")
    firmware = positive_integer(manager.get("FirmwareTimestampMonotonic"))
    loader = positive_integer(manager.get("LoaderTimestampMonotonic"))
    if firmware is not None and loader is not None and firmware <= loader:
        firmware = None
    userspace = positive_integer(manager.get("UserspaceTimestampMonotonic"))
    initrd = positive_integer(manager.get("InitRDTimestampMonotonic"))
    kernel = None
    if manager.get("KernelTimestamp") not in {None, "", "n/a"}:
        kernel = initrd or userspace
    return {
        "firmware_us": firmware - loader if firmware is not None and loader is not None else None,
        "loader_us": loader,
        "kernel_us": kernel,
        "initrd_us": userspace - initrd if initrd and userspace and initrd <= userspace else None,
    }


def journal(*matches, pattern):
    output = command(
        "journalctl", "--boot", "--no-pager", "--quiet", "--output=json",
        "--output-fields=" + ",".join(JOURNAL_FIELDS), "--grep=" + pattern, *matches,
        no_match=True,
    )
    return [json.loads(line) for line in output.splitlines()]


def mark(entries, boot_id, unit, predicate, *, earliest=0, latest=None):
    for entry in entries:
        message = entry.get("MESSAGE")
        when = positive_integer(entry.get("__MONOTONIC_TIMESTAMP"))
        if (
            entry.get("_BOOT_ID") == boot_id
            and entry.get("_SYSTEMD_USER_UNIT") == unit
            and when is not None
            and when >= earliest
            and (latest is None or when <= latest)
            and isinstance(message, str)
            and predicate(message)
        ):
            return entry
    return None


def make_record(boot_id, manager, session, desktop_entries, greeter_entries):
    if session.get("Seat") != "seat0" or session.get("Class") != "user":
        raise MeasurementError("no-local-desktop-session")
    session_start = positive_integer(session.get("TimestampMonotonic"))
    if session_start is None:
        raise MeasurementError("session-timestamp-missing")
    desktop = mark(
        desktop_entries, boot_id, "plasma-plasmashell.service",
        lambda message: message == DESKTOP_MESSAGE, earliest=session_start,
    )
    if desktop is None:
        raise MeasurementError("plasma-desktop-marker-missing")
    automatic = session.get("Service") in AUTOMATIC_LOGIN
    greeter = None if automatic else mark(
        greeter_entries, boot_id, "plasma-login.service", GREETER_FRAME.match,
        latest=session_start,
    )
    return {
        "version": 1,
        "boot_id": boot_id,
        "realtime_us": positive_integer(desktop.get("__REALTIME_TIMESTAMP")),
        "automatic_login": automatic,
        **boot_phases(manager),
        "greeter_from_kernel_us": int(greeter["__MONOTONIC_TIMESTAMP"]) if greeter else None,
        "greeter_status": "rendered" if greeter else ("skipped" if automatic else "unmeasured"),
        "session_from_kernel_us": session_start,
        "desktop_from_kernel_us": int(desktop["__MONOTONIC_TIMESTAMP"]),
    }


def snapshot():
    boot_id = Path("/proc/sys/kernel/random/boot_id").read_text().strip().replace("-", "")
    manager = properties(("systemctl", "show"), SYSTEM_PROPERTIES)
    seat_session = command("loginctl", "show-seat", "seat0", "-p", "ActiveSession", "--value").strip()
    if not seat_session:
        raise MeasurementError("no-local-desktop-session")
    session = properties(("loginctl", "show-session", "--", seat_session), SESSION_PROPERTIES)
    uid = positive_integer(session.get("User"))
    if uid is None or session.get("Class") != "user":
        raise MeasurementError("no-local-desktop-session")
    desktop_entries = journal(
        f"_UID={uid}", "_EXE=/usr/bin/plasmashell",
        "_SYSTEMD_USER_UNIT=plasma-plasmashell.service",
        pattern=r"^kde\.plasmashell: Plasma Shell startup completed$",
    )
    greeter_entries = [] if session.get("Service") in AUTOMATIC_LOGIN else journal(
        "_COMM=plasma-login-gr", "_SYSTEMD_USER_UNIT=plasma-login.service",
        pattern=GREETER_FRAME.pattern,
    )
    return make_record(boot_id, manager, session, desktop_entries, greeter_entries)


def save_record(directory, record):
    directory.mkdir(mode=0o755, parents=True, exist_ok=True)
    history_file = directory / "history.json"
    with (directory / ".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            history = json.loads(history_file.read_text(encoding="utf-8"))
        except FileNotFoundError:
            history = []
        if not isinstance(history, list) or any(
            not isinstance(earlier, dict) or not isinstance(earlier.get("boot_id"), str)
            for earlier in history
        ):
            raise MeasurementError("invalid-history")
        if any(earlier["boot_id"] == record["boot_id"] for earlier in history):
            return False
        history = [*history, record][-HISTORY_SIZE:]
        with tempfile.NamedTemporaryFile(
            dir=directory, mode="w", encoding="utf-8", delete=False,
        ) as output:
            temporary = Path(output.name)
            try:
                os.fchmod(output.fileno(), 0o644)
                json.dump(history, output, separators=(",", ":"))
                output.write("\n")
                output.flush()
                os.fsync(output.fileno())
                temporary.replace(history_file)
                directory_fd = os.open(directory, os.O_RDONLY | os.O_DIRECTORY)
                try:
                    os.fsync(directory_fd)
                finally:
                    os.close(directory_fd)
            finally:
                temporary.unlink(missing_ok=True)
        return True


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--state-directory", type=Path)
    args = parser.parse_args()
    try:
        record = snapshot()
        if args.state_directory:
            save_record(args.state_directory, record)
    except (MeasurementError, OSError, ValueError, subprocess.SubprocessError) as error:
        parser.exit(1, f"boot observation: {error}\n")
    print(json.dumps(record))


if __name__ == "__main__":
    main()
