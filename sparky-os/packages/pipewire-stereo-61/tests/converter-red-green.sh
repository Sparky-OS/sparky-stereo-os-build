#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# Red and green for patches 0006 and 0008 (row 682: a camera's held mode through the video adapter's FFmpeg converter).
#   0006: the V4L2 source asked for one format at a time offers what it offers all at once (one-at-a-time.c, on
#         fake-v4l2.c's camera holding YUYV 1280x720 at 10). Red: the raw formats without a modifier are missing.
#   0008: the converter offers a camera's held mode first, as it is when compressed and without a modifier when raw, then
#         the held size converted, and no raw format of any size; the same format on both sides is answered with a Buffers
#         param and the port does not ask to allocate (converter-held-format.c). Red: the first format is the camera's first
#         raw mode, the held size is not first, a modifier is offered, and a format of any size ends the list.
#   0008, the frame size: the same Motion-JPEG on both sides asks for buffers that hold the camera's largest frame (two
#         bytes a pixel with only the outside port's format, the video adapter's order, and with both; the follower's own
#         size once the inside port has its buffers), a frame that fits arrives whole and one larger than the buffer is
#         not passed on (converter-frame-size.c). Red: one byte a pixel in the adapter's order, or the larger frame
#         passed on.
#   0009: the frame the copy dropped is put on the converter's node properties (sparky.video.frame-dropped, with its
#         size and the buffer's), for the video adapter to pass on to the camera's node (converter-frame-size.c's last
#         line). Red: nothing on the node's properties (+stereo3d8 said it in its log only).
# Usage: converter-red-green.sh STOCK_V4L2 PATCHED_V4L2 STOCK_VIDEOCONVERT PATCHED_VIDEOCONVERT WORK [SPA_INCLUDE_DIR]
#   (STOCK_VIDEOCONVERT is the converter without 0008 and 0009; for 0009 alone, the frame size rows of +stereo3d8's
#   converter pass and its told row fails: run converter-frame-size against it by hand)
#   (in a container with gcc; never on a desktop)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SV=$(readlink -f "${1:?the libspa-v4l2.so without patch 0006}")
PV=$(readlink -f "${2:?the libspa-v4l2.so with patch 0006}")
SC=$(readlink -f "${3:?the libspa-videoconvert.so without patch 0008}")
PC=$(readlink -f "${4:?the libspa-videoconvert.so with patch 0008}")
WORK=$(mkdir -p "${5:?a work folder}" && cd "$5" && pwd)
if [ -n "${6:-}" ]; then INC=(-I"$6"); else read -r -a INC <<<"$(pkg-config --cflags libspa-0.2)"; fi
cc -shared -fPIC -Wall -Werror -o "$WORK/fake-v4l2.so" "$HERE/fake-v4l2.c" -ldl
cc -Wall -Werror -o "$WORK/one-at-a-time" "$HERE/one-at-a-time.c" "${INC[@]}" -ldl
cc -Wall -Werror -o "$WORK/converter-held-format" "$HERE/converter-held-format.c" "${INC[@]}" -ldl
cc -Wall -Werror -o "$WORK/converter-frame-size" "$HERE/converter-frame-size.c" "${INC[@]}" -ldl
failed=0
verdict() { # verdict NAME EXPECT_OK OUTPUT
	if [ "$2" = yes ]; then echo "PASS $1: $3"; else echo "FAIL $1: $3"; failed=1; fi
}
for v in stock patched; do
	[ $v = stock ] && lib=$SV || lib=$PV
	out=$(FAKE_V4L2_HELD=yuyv LD_PRELOAD="$WORK/fake-v4l2.so" "$WORK/one-at-a-time" "$lib" 2>"$WORK/one-$v.err") && same=yes || same=no
	# stock: red expected (the one-at-a-time list is short); patched: green expected
	if [ $v = stock ]; then [ $same = no ] && ok=yes || ok=no; else ok=$same; fi
	verdict "one-at-a-time-$v" $ok "$(echo "$out" | tr '\n' ' ')"
done
for v in stock patched; do
	[ $v = stock ] && lib=$SC || lib=$PC
	out=$("$WORK/converter-held-format" "$lib" 2>"$WORK/convert-$v.err") || true
	echo "$out" | sed "s/^/   $v: /"
	mj=$(echo "$out" | grep '^held MJPG')
	yu=$(echo "$out" | grep '^held YUYV')
	good=no
	case "$mj" in "held MJPG: offers MJPG 2592x1944 15, then I420 2592x1944 15; 0 formats of any size; set on both ports: Buffers param answered, asks to allocate no") ;; *) mj=bad ;; esac
	case "$yu" in "held YUYV: offers YUYV 1280x720 10, then YUYV 1280x720 10; 0 formats of any size; set on both ports: Buffers param answered, asks to allocate no") ;; *) yu=bad ;; esac
	[ "$mj" != bad ] && [ "$yu" != bad ] && good=yes
	if [ $v = stock ]; then [ $good = no ] && ok=yes || ok=no; else ok=$good; fi
	verdict "converter-held-format-$v" $ok "$( [ $good = yes ] && echo 'the held mode first, as it is or without a modifier, then the held size, no format of any size; buffers the link allocates' || echo 'not the held mode first, a modifier offered, a format of any size offered, or the port asks to allocate' )"
done
for v in stock patched; do
	[ $v = stock ] && lib=$SC || lib=$PC
	out=$("$WORK/converter-frame-size" "$lib" 2>"$WORK/frame-$v.err") || true
	echo "$out" | sed "s/^/   $v: /"
	good=no
	if echo "$out" | grep -qx "buffers: 10077696 bytes with only the outside port's format (the adapter's order), 10077696 with both, 12000000 after the follower's buffers (two bytes a pixel 10077696, the follower's 12000000)" &&
		echo "$out" | grep -q '^frames: 400000 bytes into 1000000: arrived, 400000 bytes; 2000000 bytes into 1000000: not passed on'; then
		good=yes
	fi
	if [ $v = stock ]; then [ $good = no ] && ok=yes || ok=no; else ok=$good; fi
	verdict "converter-frame-size-$v" $ok "$( [ $good = yes ] && echo 'buffers that hold the camera'"'"'s largest frame; a larger frame not passed on' || echo 'buffers of one byte a pixel in the adapter'"'"'s order, or a larger frame passed on' )"
	told=no
	echo "$out" | grep -qx 'node: sparky.video.frame-dropped = 2000000 bytes, the buffer holds 1000000' && told=yes
	if [ $v = stock ]; then [ $told = no ] && ok=yes || ok=no; else ok=$told; fi
	verdict "converter-frame-dropped-told-$v" $ok "$( [ $told = yes ] && echo 'the dropped frame on the node'"'"'s properties, with its size' || echo 'nothing on the node'"'"'s properties' )"
done
exit $failed
