#!/usr/bin/python3 -I
"""Row 681: a sleeping NAS in front of the guest's servers.

Listens on LISTEN_ADDR at each port and forwards to TARGET_ADDR at the same port. The connection is accepted at once and
a greeting the server sends before any request passes (a sleeping NAS's network side and its programs are awake). The
first request while asleep starts the wake-up: nothing the server answers reaches any client until DELAY seconds have
passed since that request, like a NAS spinning its disks up. A bare connection that asks nothing wakes nothing. Once awake
it stays awake until no data has passed for IDLE seconds. Control files in /run/mf681-sleepy: "delay" (seconds, default 20), "idle" (default 600),
"sleep" (present: fall asleep now; removed when read). Every event is logged with its UTC time.

usage: sleepy.py LISTEN_ADDR TARGET_ADDR PORT...
"""
import asyncio
import datetime
import os
import sys

CTL = "/run/mf681-sleepy"
state = {"awake_at": None, "last": 0.0, "waking_since": None}


def now():
    return asyncio.get_event_loop().time()


def log(msg):
    print(datetime.datetime.now(datetime.timezone.utc).strftime("%H:%M:%S.%f")[:-3], msg, flush=True)


def ctl(name, default):
    try:
        with open(os.path.join(CTL, name)) as f:
            return float(f.read().strip())
    except (OSError, ValueError):
        return default


def check_sleep():
    p = os.path.join(CTL, "sleep")
    if os.path.exists(p):
        os.unlink(p)
        state["awake_at"] = None
        state["waking_since"] = None
        log("asleep (asked)")
    elif state["awake_at"] is not None and now() - state["last"] > ctl("idle", 600):
        state["awake_at"] = None
        state["waking_since"] = None
        log("asleep (idle)")


def start_waking():
    check_sleep()
    if state["awake_at"] is None and state["waking_since"] is None:
        state["waking_since"] = now()
        log("waking up, %.0f s" % ctl("delay", 20))


async def wait_awake():
    check_sleep()
    if state["awake_at"] is None and state["waking_since"] is not None:
        while now() - state["waking_since"] < ctl("delay", 20):
            await asyncio.sleep(0.2)
        if state["awake_at"] is None:
            state["awake_at"] = now()
            log("awake")


async def pipe(reader, writer, to_client):
    try:
        while True:
            data = await reader.read(65536)
            if not data:
                break
            if to_client:
                await wait_awake()
            else:
                start_waking()
            state["last"] = now()
            writer.write(data)
            await writer.drain()
    except (ConnectionError, OSError):
        pass
    finally:
        try:
            writer.close()
        except OSError:
            pass


def handler(target, port):
    async def handle(creader, cwriter):
        peer = cwriter.get_extra_info("peername")
        log("connection %s -> %d" % (peer[0] if peer else "?", port))
        try:
            sreader, swriter = await asyncio.open_connection(target, port)
        except OSError as e:
            log("server %d refused: %s" % (port, e))
            cwriter.close()
            return
        await asyncio.gather(pipe(creader, swriter, False), pipe(sreader, cwriter, True))
    return handle


async def main():
    listen, target = sys.argv[1], sys.argv[2]
    os.makedirs(CTL, exist_ok=True)
    servers = [await asyncio.start_server(handler(target, int(p)), listen, int(p)) for p in sys.argv[3:]]
    log("sleepy on %s for %s, ports %s" % (listen, target, " ".join(sys.argv[3:])))
    await asyncio.gather(*(s.serve_forever() for s in servers))


asyncio.run(main())
