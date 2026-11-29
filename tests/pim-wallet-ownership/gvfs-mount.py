#!/usr/bin/env python3
"""Drive the installed GVfs DAV worker without printing its test credential."""
import argparse
import ctypes as c
import sys
from pathlib import Path


class GError(c.Structure):
    _fields_ = [("domain", c.c_uint), ("code", c.c_int), ("message", c.c_char_p)]


def function(lib, name, restype, *argtypes):
    fn = getattr(lib, name)
    fn.restype = restype
    fn.argtypes = argtypes
    return fn


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--give-secret", type=Path)
    args = parser.parse_args()
    password = args.give_secret.read_bytes().strip() if args.give_secret else None

    v, s, i = c.c_void_p, c.c_char_p, c.c_int
    gio = c.CDLL("libgio-2.0.so.0")
    glib = c.CDLL("libglib-2.0.so.0")
    gobject = c.CDLL("libgobject-2.0.so.0")
    new_file = function(gio, "g_file_new_for_uri", v, s)
    new_operation = function(gio, "g_mount_operation_new", v)
    set_user = function(gio, "g_mount_operation_set_username", None, v, s)
    set_secret = function(gio, "g_mount_operation_set_password", None, v, s)
    set_save = function(gio, "g_mount_operation_set_password_save", None, v, i)
    reply = function(gio, "g_mount_operation_reply", None, v, i)
    signal_connect = function(gobject, "g_signal_connect_data", c.c_ulong, v, s, v, v, v, i)
    loop_new = function(glib, "g_main_loop_new", v, v, i)
    loop_run = function(glib, "g_main_loop_run", None, v)
    loop_quit = function(glib, "g_main_loop_quit", None, v)
    file_mount = function(gio, "g_file_mount_enclosing_volume", None, v, i, v, v, v, v)
    file_finish = function(gio, "g_file_mount_enclosing_volume_finish", i, v, v, c.POINTER(c.POINTER(GError)))

    prompts = 0
    result = 1
    loop = loop_new(None, 0)

    @c.CFUNCTYPE(None, v, s, s, s, i, v)
    def answer(op, _message, _user, _domain, flags, _data):
        nonlocal prompts
        prompts += 1
        if password is None or prompts > 1:
            reply(op, 1)  # G_MOUNT_OPERATION_ABORTED
            return
        if not flags & 8:  # G_ASK_PASSWORD_SAVING_SUPPORTED
            reply(op, 1)
            return
        set_user(op, b"pimlab")
        set_secret(op, password)
        set_save(op, 2)  # G_PASSWORD_SAVE_PERMANENTLY
        reply(op, 0)  # G_MOUNT_OPERATION_HANDLED

    @c.CFUNCTYPE(None, v, v, v)
    def finished(obj, async_result, _data):
        nonlocal result
        err = c.POINTER(GError)()
        if file_finish(obj, async_result, c.byref(err)):
            result = 0
        elif err:
            print(f"mount GIO error code={err.contents.code}")
        loop_quit(loop)

    url = b"davs://pimlab@pim66-fixture.test/remote.php/dav/files/pimlab/"
    file = new_file(url)
    operation = new_operation()
    signal_connect(operation, b"ask-password", c.cast(answer, v), None, None, 0)
    file_mount(file, 0, operation, None, c.cast(finished, v), None)
    loop_run(loop)
    print(f"GVfs mount result={result} credential_prompts={prompts}")
    return result


if __name__ == "__main__":
    sys.exit(main())
