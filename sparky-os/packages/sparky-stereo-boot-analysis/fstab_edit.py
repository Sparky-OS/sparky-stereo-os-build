# SPDX-License-Identifier: GPL-3.0-or-later

import fcntl
from hashlib import sha256
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import tempfile

FSTAB = Path("/etc/fstab")
LOCK = Path("/run/sparky-boot-fstab.lock")
SAFE_SOURCE = re.compile(r"^(?:(UUID|LABEL|PARTUUID|PARTLABEL)=([A-Za-z0-9_.-]+)|(/dev/[A-Za-z0-9_./-]+))$")


def entries(contents):
    for index, line in enumerate(contents.splitlines(keepends=True), 1):
        fields = list(re.finditer(rb"[^\s#]+", line.split(b"#", 1)[0]))
        if len(fields) < 4:
            continue
        source, destination, filesystem, options = [
            field.group().decode("utf-8", errors="replace") for field in fields[:4]
        ]
        match = SAFE_SOURCE.fullmatch(source)
        if (not match or not destination.startswith(("/mnt/", "/media/"))
                or ".." in PurePosixPath(destination).parts or filesystem == "swap"):
            continue
        option_set = set(options.split(","))
        if option_set & {"noauto", "nofail", "x-systemd.automount", "_netdev"}:
            continue
        device = match[3] or f"/dev/disk/by-{match[1].lower()}/{match[2]}"
        patched = line[:fields[3].end()] + b",nofail,x-systemd.automount" + line[fields[3].end():]
        yield index, source, destination, device, line, patched


def reportable_entries(contents):
    for index, source, destination, device, original, changed in entries(contents):
        cmd = ["systemd-escape", "--path", "--suffix=device", device]
        unit = subprocess.run(cmd, check=True, capture_output=True, text=True).stdout.strip()
        yield unit, {
            "line": index, "source": source, "mount": destination,
            "before": original.decode("utf-8", errors="replace").rstrip("\r\n"),
            "after": changed.decode("utf-8", errors="replace").rstrip("\r\n"),
            "digest": sha256(contents).hexdigest(),
        }


def apply(path, lock_path, index, digest):
    with os.fdopen(os.open(lock_path, os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW, 0o600), "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW), "rb") as source:
            info = os.fstat(source.fileno())
            contents = source.read()
        if not stat.S_ISREG(info.st_mode) or info.st_uid != 0:
            raise ValueError("unsafe-fstab")
        if sha256(contents).hexdigest() != digest:
            raise ValueError("fstab-changed")
        replacement = next((patched for n, _, _, _, _, patched in entries(contents) if n == index), None)
        if replacement is None:
            raise ValueError("fstab-entry-unavailable")
        lines = contents.splitlines(keepends=True)
        lines[index - 1] = replacement
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as output:
            temporary = Path(output.name)
            try:
                os.fchmod(output.fileno(), stat.S_IMODE(info.st_mode))
                os.fchown(output.fileno(), info.st_uid, info.st_gid)
                output.write(b"".join(lines))
                output.flush()
                os.fsync(output.fileno())
                current = path.lstat()
                if (current.st_dev, current.st_ino, current.st_ctime_ns) != (info.st_dev, info.st_ino, info.st_ctime_ns):
                    raise ValueError("fstab-changed")
                temporary.replace(path)
            finally:
                temporary.unlink(missing_ok=True)
