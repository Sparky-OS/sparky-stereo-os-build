# SPDX-License-Identifier: GPL-3.0-or-later

from collections import deque
import re
import shlex
from statistics import median

HISTORY_MINIMUM = 10
UNIT_PROPERTIES = ("Id", "After", "InactiveExitTimestampMonotonic", "ActiveEnterTimestampMonotonic", "Result")
UNIT = re.compile(r"^[A-Za-z0-9_.:@\\-]+\.(?:service|target|mount|device|socket|path|timer|slice)$")


def number(value):
    try:
        return int(value or "0")
    except (ValueError, TypeError):
        return 0


def waiting_time(record):
    ready = record.get("usable_from_kernel_us")
    if not ready:
        return None
    if record.get("automatic_login"):
        return ready
    greeter = record.get("greeter_from_kernel_us")
    if greeter:
        return greeter + ready - record["session_from_kernel_us"]
    return None


def unusual(value, prior):
    values = sorted(v for v in prior if v is not None)
    if value is None or len(values) < HISTORY_MINIMUM:
        return None
    middle = median(values)
    spread = median(abs(v - middle) for v in values)
    if value > max(values[-1], middle + max(4 * spread, middle / 5)):
        return {"baseline_us": middle, "spread_us": spread, "samples": len(values)}
    return None


def ordered_path(root, read_units, limit):
    """Read one systemd manager. An edge needs ordering and a start in this boot."""
    units = read_units([root])
    if not units:
        return []
    end = units[0]
    seen = {end["Id"]}
    queue = deque([(end, limit)])
    path = []
    while queue:
        unit, latest = queue.popleft()
        start = number(unit.get("InactiveExitTimestampMonotonic"))
        finish = number(unit.get("ActiveEnterTimestampMonotonic"))
        if (start and start <= latest) or unit["Id"].endswith((".mount", ".device")):
            duration = finish - start if start < finish <= latest else None
            path.append({"unit": unit["Id"], "duration_us": duration, "finish_us": finish})
        # The parent cannot be held by an activation that happened after its own start.
        through = min(latest, start or latest)
        names = [name for name in shlex.split(unit.get("After", ""))
                 if UNIT.fullmatch(name) and name not in seen]
        seen.update(names)
        for predecessor in read_units(names):
            if predecessor["Id"].endswith((".target", ".device", ".mount")) or number(predecessor.get("InactiveExitTimestampMonotonic")):
                queue.append((predecessor, through))
    return path


def derive(record, records):
    peers = [row for row in records if row.get("boot_id") != record["boot_id"]
             and row.get("automatic_login") == record["automatic_login"]
             and waiting_time(row) is not None]
    if len(peers) < HISTORY_MINIMUM:
        return []
    output = []
    wait = waiting_time(record)
    result = unusual(wait, (waiting_time(row) for row in peers))
    if result:
        output.append({"kind": "slow-boot", "duration_us": wait, **result})
    old_units = {}
    for row in peers:
        for unit in row.get("path", []):
            old_units.setdefault((unit.get("scope"), unit["unit"]), []).append(unit["duration_us"])
    for unit in record.get("path", []):
        result = unusual(unit["duration_us"], old_units.get((unit.get("scope"), unit["unit"]), []))
        # Ignore duration changes too small to account for a noticeable share of this start.
        if result and wait is not None and unit["duration_us"] - result["baseline_us"] > wait / 20:
            output.append({"kind": "slow-unit", **unit, **result})
    for problem in record.get("boot_problems", []):
        output.append(problem)
    return output
