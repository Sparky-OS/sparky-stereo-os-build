#!/usr/bin/python3
"""Exercise VLC's installed Secret Service keystore against the private HTTPS fixture."""
import argparse
import ctypes as c
from pathlib import Path
import time

PTR, STR = c.c_void_p, c.c_char_p
LOGIN = c.CFUNCTYPE(None, PTR, PTR, STR, STR, STR, c.c_bool)
CANCEL = c.CFUNCTYPE(None, PTR, PTR)


class DialogCallbacks(c.Structure):
    _fields_ = [('error', PTR), ('login', LOGIN), ('question', PTR),
                ('progress', PTR), ('cancel', CANCEL), ('update_progress', PTR)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--save-test-password', type=Path)
    args = parser.parse_args()
    password = args.save_test_password.read_bytes().strip() if args.save_test_password else None
    print('VLC phase=loading', flush=True)
    vlc = c.CDLL('libvlc.so.5')

    def bind(name, result, *types):
        function = getattr(vlc, 'libvlc_' + name)
        function.restype = result
        function.argtypes = types
        return function

    new = bind('new', PTR, c.c_int, c.POINTER(STR))
    dialogs = bind('dialog_set_callbacks', None, PTR, c.POINTER(DialogCallbacks), PTR)
    post = bind('dialog_post_login', c.c_int, PTR, STR, STR, c.c_bool)
    dismiss = bind('dialog_dismiss', c.c_int, PTR)
    media_new = bind('media_new_location', PTR, PTR, STR)
    player_new = bind('media_player_new_from_media', PTR, PTR)
    play = bind('media_player_play', c.c_int, PTR)
    state = bind('media_player_get_state', c.c_int, PTR)
    stop = bind('media_player_stop', None, PTR)
    player_release = bind('media_player_release', None, PTR)
    media_release = bind('media_release', None, PTR)
    release = bind('release', None, PTR)
    options = (STR * 4)(b'--ignore-config', b'--keystore=secret', b'--no-video',
                        b'--aout=dummy')
    instance = new(len(options), options)
    if not instance:
        return 1
    print('VLC phase=initialized', flush=True)
    prompts = 0
    store_requested = False

    @LOGIN
    def login(_ctx, dialog, _title, _text, _username, can_save):
        nonlocal prompts, store_requested
        prompts += 1
        if not (password and can_save and prompts == 1):
            dismiss(dialog)
            return
        store_requested = post(dialog, b'pimlab', password, True) == 0

    @CANCEL
    def cancel(_ctx, dialog):
        dismiss(dialog)

    callbacks = DialogCallbacks(None, login, None, None, cancel, None)
    dialogs(instance, c.byref(callbacks), None)
    location = b'https://pim66-fixture.test/remote.php/dav/files/pimlab/tone.wav'
    media = media_new(instance, location)
    player = player_new(media)
    success = False
    try:
        if play(player) != 0:
            return 1
        deadline = time.monotonic() + 25
        print('VLC phase=waiting-for-playback', flush=True)
        while time.monotonic() < deadline:
            current = state(player)
            if current in (3, 6):
                success = True
                break
            if current == 7:
                break
            time.sleep(.1)
        print(f'VLC playback={success} login_prompts={prompts} store_requested={store_requested}', flush=True)
    finally:
        stop(player)
        player_release(player)
        media_release(media)
        release(instance)
    print('VLC phase=released', flush=True)
    return 0 if success and prompts == bool(password) and store_requested == bool(password) else 1


if __name__ == '__main__':
    raise SystemExit(main())
