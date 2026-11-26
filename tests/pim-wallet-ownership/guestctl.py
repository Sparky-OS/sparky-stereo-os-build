#!/usr/bin/env python3
"""Drive the test guest's local QMP and control sockets."""
import argparse
import json
import os
import re
import socket
import sys
import time
from pathlib import Path


def connect(path):
    client = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    client.settimeout(12)
    # Linux limits the string passed to connect(), including parent directories.
    # Address the existing directory by file descriptor to keep that string short.
    try:
        directory = os.open(path.parent, os.O_RDONLY | os.O_DIRECTORY)
        try:
            client.connect(f"/proc/self/fd/{directory}/{path.name}")
        finally:
            os.close(directory)
    except OSError:
        client.close()
        raise
    return client


def qmp_session(path, requests):
    with connect(path) as client, client.makefile("rwb") as stream:
        greeting = json.loads(stream.readline())
        if "QMP" not in greeting:
            raise RuntimeError("Unexpected QMP greeting")
        for action, options in [("qmp_capabilities", {}), *requests]:
            request = {"execute": action, "arguments": options}
            stream.write((json.dumps(request) + "\n").encode())
            stream.flush()
            while True:
                response = json.loads(stream.readline())
                if "error" in response:
                    raise RuntimeError(f"QMP {action} failed: {response['error']}")
                if "return" in response:
                    break
            if action == "send-key":
                time.sleep(0.12)


def run_guest_script(path, script, timeout):
    if "\x00" in script:
        raise ValueError("NUL is not valid in a guest script")
    ready = re.compile(rb"\r?\n\[pim66-ready\]\r?\n")
    pattern = re.compile(rb"\r?\n\[pim66-status:(\d+)\]\r?\n")
    with connect(path) as client:
        client.settimeout(timeout)
        client.sendall(b"\nstty -echo; printf '\\n[pim66-ready]\\n'\n")
        received = b""
        while not ready.search(received):
            chunk = client.recv(8192)
            if not chunk:
                raise RuntimeError("Guest serial console disconnected before ready")
            received += chunk
        command = "(\n" + script + "\n); pim66_status=$?; printf '\\n[pim66-status:%s]\\n' \"$pim66_status\"\n"
        client.sendall(command.encode())
        received = b""
        while True:
            chunk = client.recv(8192)
            if not chunk:
                raise RuntimeError("Guest serial console disconnected without a result")
            received += chunk
            match = pattern.search(received)
            if match:
                sys.stdout.buffer.write(received[:match.start()].replace(b"\r\n", b"\n"))
                return int(match[1])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("case")
    parser.add_argument("action", choices=["shell", "screenshot", "login", "key", "quit"])
    parser.add_argument("arg", nargs="?")
    parser.add_argument("--timeout", type=int, default=60)
    args = parser.parse_args()
    if not re.fullmatch(r"[a-z0-9-]+", args.case):
        parser.error("Invalid case name")
    if args.action == "shell":
        return run_guest_script(args.directory / f"{args.case}.control.sock", sys.stdin.read(), args.timeout)
    qmp = args.directory / f"{args.case}.qmp.sock"
    if args.action == "screenshot":
        if not args.arg or not re.fullmatch(r"[a-zA-Z0-9_.-]+\.png", args.arg):
            parser.error("A simple PNG filename is required")
        requests = [("screendump", {"filename": f"/bench/{args.arg}", "format": "png"})]
    elif args.action == "quit":
        requests = [("quit", {})]
    else:
        if args.action == "login":
            password = (args.directory / "guest-login").read_text().strip()
            if not re.fullmatch(r"[0-9a-f]+", password):
                raise ValueError("Invalid synthetic login password")
            keys = ["ctrl+a", *password, "ret"]
        else:
            keys = [args.arg or ""]
        requests = [
            ("send-key", {"keys": [{"type": "qcode", "data": key} for key in combo.split("+")],
                          "hold-time": 50})
            for combo in keys
        ]
    qmp_session(qmp, requests)
    return 0


if __name__ == "__main__":
    sys.exit(main())
