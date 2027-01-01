#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: SOURCE=krdp|kpipewire [NEXT=N] next-source.sh BASE_DIR OUT; SOURCE_DATE_EPOCH is the recipe's date.
# KRdp (+16): BASE_DIR holds the published krdp_6.7.4-1+stereo3d15 (round r1204b's pool).
# KPipeWire (+13): BASE_DIR holds the staged kpipewire_6.7.4-1+stereo3d12.
# KPipeWire NEXT=14: BASE_DIR holds the staged kpipewire_6.7.4-1+stereo3d13.
# KPipeWire NEXT=15: BASE_DIR holds the staged kpipewire_6.7.4-1+stereo3d14 (stage folder kpipewire14).
# KRdp NEXT=17: BASE_DIR holds the staged krdp_6.7.4-1+stereo3d16.
# KPipeWire NEXT=16: BASE_DIR holds the staged kpipewire_6.7.4-1+stereo3d15 (stage folder kpipewire15).
# KRdp NEXT=18: BASE_DIR holds the staged krdp_6.7.4-1+stereo3d17 (stage folder krdp17).
# KRdp NEXT=19: BASE_DIR holds the staged krdp_6.7.4-1+stereo3d18 (stage folder krdp18).
# KPipeWire NEXT=17: BASE_DIR holds the staged kpipewire_6.7.4-1+stereo3d16 (stage folder kpipewire16).
# KPipeWire NEXT=18: BASE_DIR holds the staged kpipewire_6.7.4-1+stereo3d17 (stage folder kpipewire17).
# KRdp NEXT=20: BASE_DIR holds the staged krdp_6.7.4-1+stereo3d19 (stage folder krdp19).
# KRdp NEXT=21: BASE_DIR holds the staged krdp_6.7.4-1+stereo3d20 (stage folder krdp20).
# KPipeWire NEXT=19 (the quantiser ceiling and the key frame interval): BASE_DIR holds the staged kpipewire_6.7.4-1+stereo3d18 (stage folder kpipewire18).
# KRdp NEXT=22: BASE_DIR holds the staged krdp_6.7.4-1+stereo3d21 (stage folder krdp21).
# KPipeWire NEXT=20 (a ceiling per encoder): BASE_DIR holds the published kpipewire_6.7.4-1+stereo3d19 (stage folder kpipewire19).
# KRdp NEXT=27 (the line per encoder): BASE_DIR holds the staged krdp_6.7.4-1+stereo3d26 (stage folder krdp26), which round r1208a did not take.
# KRdp NEXT=31 (the computer's controller works the phone's menu): BASE_DIR holds the staged krdp_6.7.4-1+stereo3d30 (/var/lib/sparky-lanes/flat-redmi-1299/stage).
# KRdp NEXT=32 (the person's switch, times, copies, the seat, the problems record): BASE_DIR holds the same staged krdp_6.7.4-1+stereo3d30; +31 is not its base.
# KRdp NEXT=36 (six texts in nine languages): BASE_DIR holds the staged krdp_6.7.4-1+stereo3d35 (/var/lib/sparky-lanes/menu-keys-1301/stage).
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../.." && pwd)
base=$(realpath -e "${1:?Usage: next-source.sh BASE_DIR OUT}")
out=$(realpath -m "${2:?Usage: next-source.sh BASE_DIR OUT}")
case "${SOURCE:?Set SOURCE to krdp or kpipewire}:${NEXT:-}" in
    krdp: | krdp:16)
        dsc="$base/krdp_6.7.4-1+stereo3d15.dsc"
        sha=145deb9f2c50d66b64165232e4e7ef4620e7c100254dbad1991ffba37cc37636
        version=6.7.4-1+stereo3d16
        # The pose receiver and its local recovery (unchanged from the unpublished +14), the HEVC kept when the
        # graphics capabilities arrive late, and Yury MonZon's fe003738 (Origin: backport, so not in the provenance list)
        series=(order762-paired-tracking.patch order762-local-pose-recovery.patch
                r1070-0001-VideoStream-keep-the-headset-channel-HEVC-when-caps-arrive-late.patch
                r1034-0001-VideoStream-stop-waiting-for-acknowledgements-the-client-suspended.patch)
        ours=("${series[@]:0:3}")
        # The stream at 60 pictures a second needs KPipeWire +13's frame-rate limit and KWin +72's pacer.
        control=('Depends: libkpipewirerecord6 (>= 6.7.4-1+stereo3d9), ${misc:Depends},|Depends: libkpipewirerecord6 (>= 6.7.4-1+stereo3d13), ${misc:Depends},'
                 'Breaks: kwin-common (<< 4:6.7.4-2+stereo3d21),|Breaks: kwin-common (<< 4:6.7.4-2+stereo3d72),')
        items=('Receive the paired headset'"'"'s pose (row 762'"'"'s receiver and its local recovery) and keep the headset channel'"'"'s HEVC when the graphics capabilities arrive late (row 1070).'
               'Stop waiting for frame acknowledgements a client suspended: upstream fe003738 by Yury MonZon (BUG 520260), on both of the edition'"'"'s send paths.'
               'Depend on KPipeWire +stereo3d13 and KWin +stereo3d72, which the stream needs for 60 pictures a second (row 1034).')
        ;;
    kpipewire: | kpipewire:13)
        dsc="$base/kpipewire_6.7.4-1+stereo3d12.dsc"
        sha=5a0f86df447083c1616b3bb20b32a1c5183703cd946365d0c9892a285721a222
        version=6.7.4-1+stereo3d13
        # c1ae0bdd by pStrikeZ 73 (Origin: backport, so not in the provenance list), then ours
        series=(r1072-0001-VAAPI-give-scale_vaapi-an-explicit-output-colour-standard.patch
                r1072-0002-HEVC-signal-the-transfer-the-samples-carry-gamma-2.2.patch
                r1034-0001-produce-keep-the-maximum-frame-rate-in-nanoseconds.patch)
        ours=("${series[@]:1:2}")
        control=()
        items=('Give the VA-API scaler an explicit output colour standard, the desktop'"'"'s own gamma 2.2: upstream c1ae0bdd by pStrikeZ 73, in the encoder that serves H.264 and HEVC; HEVC signals gamma 2.2 (row 1072).'
               'Keep the maximum frame rate in nanoseconds with a frame of credit, so a 60 Hz screencast keeps every frame (row 1034).')
        ;;
    kpipewire:14)
        dsc="$base/kpipewire_6.7.4-1+stereo3d13.dsc"
        sha=f6fe9a889bd293b825199616581cfedc5005555cf37d1593fba45605fb8020bb
        version=6.7.4-1+stereo3d14
        # upstream b33eaf22 and 78bb6a42 by Nick Haghiri (Origin: backport, so not in the provenance list)
        series=(r1034-0002-Rebuild-the-encoder-when-the-source-stream-is-resized.patch
                r1034-0003-Drop-stale-frame-state-when-rebuilding-the-encoder-on-resize.patch)
        ours=()
        control=()
        items=('Rebuild the encoder when the source stream is resized and drop the frames of the old size: upstream b33eaf22 and 78bb6a42 by Nick Haghiri, so a phone'"'"'s or headset'"'"'s virtual screen that changes mode keeps its picture (row 1034).')
        ;;
    kpipewire:15)
        dsc="$base/kpipewire_6.7.4-1+stereo3d14.dsc"
        sha=fa66d71450dd73f28065afd1465f8478a832af1391031c5c4ce47f17812588b2
        version=6.7.4-1+stereo3d15
        # ours (the shared CUDA device), then upstream 2706ba68 by David Edmundson and 72b3776a by Zhongli Wu
        # (Origin: backport, so not in the provenance list)
        series=(r1034-0004-HEVCEncoder-one-CUDA-device-for-every-hevc_nvenc-encoder.patch
                r1034-0005-Support-size-requests.patch
                r1034-0006-PipeWireBaseEncodedStream-Apply-a-requested-size-set-before-starting.patch)
        ours=("${series[@]:0:1}")
        control=()
        items=('Make one CUDA device for every hevc_nvenc encoder of the process, so a resized stream'"'"'s rebuilt encoder starts at once (row 1034).'
               'Ask the stream for a size: upstream 2706ba68 by David Edmundson and 72b3776a by Zhongli Wu, so a phone'"'"'s app that takes one size gets exactly that size (row 1034).')
        ;;
    krdp:17)
        dsc="$base/krdp_6.7.4-1+stereo3d16.dsc"
        sha=01df394ef08fec7d5c6a69261f157e44c27ebfda4af8475dc99e6c8bbc247a8d
        version=6.7.4-1+stereo3d17
        series=(r1034-0002-HeadsetChannel-send-each-picture-at-its-own-size-to-an-app-that-takes-it.patch
                r1034-0003-VideoStream-ask-the-compositor-for-the-panel-s-size-never-more.patch
                r1034-0004-HeadsetChannel-read-the-phone-s-reason-in-its-stop-and-log-it.patch
                r1034-0005-VideoStream-ask-no-size-for-an-app-that-takes-any-size.patch)
        ours=("${series[@]}")
        # the size request needs KPipeWire +15, and the stream at the transmission size KWin +73
        control=('Depends: libkpipewirerecord6 (>= 6.7.4-1+stereo3d13), ${misc:Depends},|Depends: libkpipewirerecord6 (>= 6.7.4-1+stereo3d15), ${misc:Depends},'
                 'Breaks: kwin-common (<< 4:6.7.4-2+stereo3d72),|Breaks: kwin-common (<< 4:6.7.4-2+stereo3d73),')
        items=('Send the headset channel'"'"'s pictures at their own size to an app that takes any size and tell every stop, with the reason the phone gives (row 1034).'
               'Ask the stream for the panel'"'"'s size as its canvas for an app that takes one size; for an app that takes any size ask nothing, so the compositor sends the transmission size Display Settings gives the screen, never above the panel (row 1034).'
               'Depend on KPipeWire +stereo3d15 and KWin +stereo3d73 (row 1034).')
        ;;
    kpipewire:16)
        dsc="$base/kpipewire_6.7.4-1+stereo3d15.dsc"
        sha=36accb94b9cfd651980bc8f0e562fbdfa629fb4de482599686fef1f3bc7f440d
        version=6.7.4-1+stereo3d16
        series=(r1034-0007-PipeWireSourceStream-report-buffers-that-carry-no-memory.patch)
        ours=("${series[@]}")
        control=()
        items=('Report a stream whose buffers carry no memory once, after about a second, instead of a warning for every frame, so its owner can tell the person (row 1034).')
        ;;
    krdp:18)
        dsc="$base/krdp_6.7.4-1+stereo3d17.dsc"
        sha=64e9256481c4ff044485dcb88a9333cd63bee47877df23c56b80155da3dfa37c
        version=6.7.4-1+stereo3d18
        series=(r1034-0006-VideoStream-tell-the-person-when-the-encoder-gets-no-picture.patch)
        ours=("${series[@]}")
        # the report of buffers without memory comes from KPipeWire +16
        control=('Depends: libkpipewirerecord6 (>= 6.7.4-1+stereo3d15), ${misc:Depends},|Depends: libkpipewirerecord6 (>= 6.7.4-1+stereo3d16), ${misc:Depends},')
        # the person is told through the problems engine: LOCAL3 to LOCAL5 join the catalogue, in ten languages
        catalogue_add=1
        items=('When the encoder gets no picture, make the stream again once and tell the person; a second stop within 30 s ends the session with the reason, never a still picture (row 1034).'
               'Depend on KPipeWire +stereo3d16 (row 1034).')
        ;;
    kpipewire:17)
        dsc="$base/kpipewire_6.7.4-1+stereo3d16.dsc"
        sha=8d3b1f2606d7e2fb8ef015e60899af49e38c5db27e6c48eacc0e3e9d1bfda9ca
        version=6.7.4-1+stereo3d17
        series=(r1034-0008-H264NVENCEncoder-convert-with-the-BT.709-matrix-and-say-so.patch)
        ours=("${series[@]}")
        control=()
        items=('Convert the desktop for NVENC'"'"'s H.264 with the BT.709 matrix the receivers use ([MS-RDPEGFX] 3.3.8.3.1) and mark it in the stream; with swscale'"'"'s BT.601 every colour arrived shifted (row 1034).')
        ;;
    krdp:19)
        dsc="$base/krdp_6.7.4-1+stereo3d18.dsc"
        sha=772b348d84603c630ad3ecc65e9c296b8132361cd0942a5a6200927fcec58954
        version=6.7.4-1+stereo3d19
        series=(r1034-0007-HeadsetChannel-log-the-acknowledgement-s-age-and-the-frames-in-flight.patch
                r1034-0008-HeadsetChannel-grow-the-window-only-while-it-raises-the-rate.patch)
        ours=("${series[@]}")
        control=()
        items=('Keep as many headset frames unacknowledged as raise the rate: a window aimed at the panel'"'"'s refresh, sized from the round trip, kept only while it brings more frames, so a far link holds 60 a second and a slow phone or link is not given frames that only wait (row 1034).'
               'Log the acknowledgement'"'"'s age and the frames in flight once a second (row 1034).')
        ;;
    kpipewire:18)
        dsc="$base/kpipewire_6.7.4-1+stereo3d17.dsc"
        sha=471087d37fae668a027e2ca7b0cceb2c9ef1f034c7b6b967962844d916914d98
        version=6.7.4-1+stereo3d18
        series=(r1034-0009-NVENC-convert-the-picture-on-the-card-with-the-BT.709-matrix.patch
                r1034-0010-NVENC-prepare-the-card-s-conversion-once-a-process.patch)
        ours=("${series[@]}")
        control=()
        # the new signal, at the version that brings it
        symbols=('libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream17pictureConversionEbRK7QString@Base 6.7.4-1+stereo3d18')
        items=('Convert the picture for NVENC'"'"'s H.264 and HEVC on the graphics card (scale_cuda, BT.709, the stream'"'"'s range) instead of on the processor, on the encoder'"'"'s own CUDA device; the same colours, about half the producer'"'"'s processor time (row 1034).'
               'Prepare the card'"'"'s conversion once a process on a thread of its own, the processor converting meanwhile, so no picture waits about 7 s for the driver to compile it (row 1034).'
               'When the card'"'"'s conversion cannot start, convert on the processor as before and say why through the new pictureConversion() signal (row 1034).')
        ;;
    kpipewire:19)
        dsc="$base/kpipewire_6.7.4-1+stereo3d18.dsc"
        sha=5b26cb844c698529bed32c91d884039d6730a0c92b99e206f90ce3ae11d8f381
        version=6.7.4-1+stereo3d19
        series=(r1034-0011-Encoder-a-quantiser-ceiling-for-every-codec-variable-bitrate-under-it.patch
                r1034-0012-Encoder-a-key-frame-interval-a-consumer-can-set.patch)
        ours=("${series[@]}")
        control=()
        # the new methods, at the version that brings them
        symbols=('libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream19setMaximumQuantizerESt8optionalIhE@Base 6.7.4-1+stereo3d19'
                 'libkpipewirerecord6| _ZNK25PipeWireBaseEncodedStream16maximumQuantizerEv@Base 6.7.4-1+stereo3d19'
                 'libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream19setKeyFrameIntervalEi@Base 6.7.4-1+stereo3d19'
                 'libkpipewirerecord6| _ZNK25PipeWireBaseEncodedStream16keyFrameIntervalEv@Base 6.7.4-1+stereo3d19')
        items=('A quantiser ceiling for every video codec (setMaximumQuantizer), changeable while encoding; with it the VA-API encoders and hevc_nvenc run variable bitrate under the target instead of constant bitrate, so a picture that needs fewer bits sends fewer instead of being padded to the target (row 1034).'
               'A key frame interval a consumer can set (setKeyFrameInterval), for every encoder with a fixed one; 0 keeps each encoder'"'"'s own (row 1034).')
        ;;
    krdp:20)
        dsc="$base/krdp_6.7.4-1+stereo3d19.dsc"
        sha=db80fd1925d4f14988d0c088846775e083b8990bc77d4ade7d503ce81d7e2e88
        version=6.7.4-1+stereo3d20
        series=(r1034-0009-VideoStream-tell-the-person-when-the-picture-is-converted-on-the-processor.patch)
        ours=("${series[@]}")
        # the signal comes from KPipeWire +18
        control=('Depends: libkpipewirerecord6 (>= 6.7.4-1+stereo3d16), ${misc:Depends},|Depends: libkpipewirerecord6 (>= 6.7.4-1+stereo3d18), ${misc:Depends},')
        # LOCAL6 and LOCAL7 join the catalogue, in ten languages
        catalogue_add=1
        catalogue_dir=catch-capability-lang-add-20
        catalogue_rules='--subject LOCAL3=LOCAL4,LOCAL5|--subject LOCAL3=LOCAL4,LOCAL5 --subject LOCAL6=LOCAL7'
        items=('Tell the person once a session when the graphics card cannot convert the headset'"'"'s picture for its encoder and the processor does it, and clear it when the card converts again (row 1034).'
               'Depend on KPipeWire +stereo3d18 (row 1034).')
        ;;
    krdp:21)
        dsc="$base/krdp_6.7.4-1+stereo3d20.dsc"
        sha=44dbb66a17f98251168cc5434c3e86c02320a7c7bd4b0c2ef361186fe8323526
        version=6.7.4-1+stereo3d21
        series=(r1034-0010-TransmissionSearch-the-automatic-transmission-resolution-s-rule.patch
                r1034-0011-VideoStream-calibrate-the-automatic-transmission-resolution-on-the-target.patch
                r1034-0012-HeadsetChannel-while-the-transmission-search-measures-the-window-is-the-round-trip-s-size.patch
                r1034-0013-krdp_headset_osd-keep-the-line-inside-the-headset-screen-s-width.patch)
        ours=("${series[@]}")
        # the person's transmission size is read through libkscreen +13 (its symbols carry the version); the line on the
        # headset's screen is a layer-shell overlay (Debian's layer-shell-qt)
        control=('               libkpipewire-dev (>= 6.7.4-1+stereo3d7),|               libkpipewire-dev (>= 6.7.4-1+stereo3d7),
               libkscreen-dev (>= 4:6.7.4-1+stereo3d13+lc1),
               liblayershellqtinterface-dev,')
        # LOCAL8 ("calibrating auto resolution") joins the catalogue, in ten languages
        catalogue_add=1
        catalogue_dir=catch-capability-lang-add-21
        catalogue_rules='--subject LOCAL3=LOCAL4,LOCAL5 --subject LOCAL6=LOCAL7|--subject LOCAL3=LOCAL4,LOCAL5 --subject LOCAL6=LOCAL7'
        items=('Calibrate the headset'"'"'s automatic transmission resolution on what the phone acknowledges: the desktop'"'"'s own size for 2 s, then the highest size that holds 60 pictures a second, then the same sizes at 30 with no frame dropped; shown on the headset'"'"'s screen as "Calibrating auto resolution" (row 1034).'
               'Never change a transmission size the person chose in Display Settings; read it through libkscreen (row 1034).'
               'While the search measures, the headset channel'"'"'s window is the round trip'"'"'s own size, so the search measures the link and the phone, not the window'"'"'s growth (row 1034).')
        ;;
    krdp:22)
        dsc="$base/krdp_6.7.4-1+stereo3d21.dsc"
        sha=937173114cdd018811fe1902291b379341311acfef067ffccaaff065d38c211f
        version=6.7.4-1+stereo3d22
        series=(r1034-0014-RateSteering-the-encoder-s-bit-rate-follows-what-the-phone-acknowledges.patch
                r1034-0015-TransmissionSearch-repeat-a-failed-window-keep-the-stream-when-nothing-holds.patch
                r1034-0016-VideoStream-steer-the-headset-s-encoder-by-its-acknowledgements-under-the-line.patch)
        ours=("${series[@]}")
        # the quantiser ceiling for both codecs is KPipeWire +19's (setMaximumQuantizer)
        control=('               libkpipewire-dev (>= 6.7.4-1+stereo3d7),|               libkpipewire-dev (>= 6.7.4-1+stereo3d19),')
        items=('Steer a headset'"'"'s encoder by what the phone acknowledges, on both codecs: its bit rate starts at the panel'"'"'s ceiling, is lowered to what the link delivered when the acknowledgements come later than the link'"'"'s own delay, and raised again while they come in time; every change is a judged try that is undone when it does not pay (row 1034).'
               'Hold the picture to the line of the numbers in force with the encoder'"'"'s quantiser ceiling (HEVC 23 and H.264 21; 22 and 20 for the second numbers, the stricter of VA-API'"'"'s and NVENC'"'"'s measured lines), so a picture that needs more bits is not sent worse: the link backs up and the encoder is paused, the frame never encoded (row 1034).'
               'Judge each transmission size with the steering settled, measure a failed window once more before stepping down, and when no size holds either set of numbers leave the stream as it was before the search (row 1034).')
        ;;
    krdp:23)
        dsc="$base/krdp_6.7.4-1+stereo3d22.dsc"
        sha=4794bd746dbd820b2348d9143766e0133c6817a83e8447e6b43c3e645bd77945
        version=6.7.4-1+stereo3d23
        series=(r1034-0017-RateSteering-each-transmission-size-its-own-ceiling-three-quarters-of-the-link.patch
                r1034-0018-VideoStream-keep-the-calibration-per-paired-device-and-kind-of-connection.patch)
        ours=("${series[@]}")
        # no build dependency changes
        control=()
        # LOCAL9 to LOCAL13 (the desktop's resolution not sent, its buttons, their subject) join the catalogue, in ten languages
        catalogue_add=1
        catalogue_dir=catch-capability-lang-add-23
        catalogue_rules='--subject LOCAL3=LOCAL4,LOCAL5 --subject LOCAL6=LOCAL7|--subject LOCAL3=LOCAL4,LOCAL5 --subject LOCAL6=LOCAL7 --subject LOCAL13=LOCAL9,LOCAL10,LOCAL11,LOCAL12'
        items=('Give each transmission size its own bit rate ceiling and three quarters of what the link carried, judge it afresh, wait for the link to drain before measuring a size, and give the phone as long to acknowledge as its link needs for the frames in flight (row 1034).'
               'Keep the calibration'"'"'s result per paired device and kind of connection (wired, Wi-Fi, this computer'"'"'s hotspot, Wi-Fi Direct, USB) and use it again at the next Catch; krdpserver --calibrate-again forgets it (row 1034).'
               'Tell the person when the desktop'"'"'s resolution cannot be sent holding the automatic mode'"'"'s requirements, with Open Display Configuration and Calibrate again (LOCAL9 to LOCAL13, ten languages) (row 1034).')
        ;;
    krdp:24)
        dsc="$base/krdp_6.7.4-1+stereo3d23.dsc"
        sha=7b963b5bdabc03f14611427c3940df1f1a076aa0a39d8f95992dd108b9c38983
        version=6.7.4-1+stereo3d24
        series=(r1034-0019-TransmissionSearch-HeadsetChannel-VideoStream-a-full-link-recovers-a-shorter-search-the-ne.patch
                r1034-0020-HeadsetChannel-VideoStream-frames-go-behind-a-large-picture-only-while-they-add-at-most-ha.patch
                r1034-0021-VideoStream-after-a-drain-the-lead-in-ends-on-the-new-size-s-first-acknowledged-picture.patch
                r1034-0022-VideoStream-a-window-climbing-out-of-its-key-frame-is-a-near-miss-no-key-frame-for-a-late.patch
                r1034-0023-VideoStream-a-window-is-not-ended-at-once-while-it-climbs-out-of-its-key-frame.patch
                r1034-0024-RateSteering-VideoStream-a-drain-measures-the-link-and-the-new-size-s-target-is-three-quar.patch)
        ours=("${series[@]}")
        # no build dependency changes
        control=()
        # LOCAL14 (the size and rate nearest the numbers, told), LOCAL15 and its subject LOCAL16 (a calibration that could not
        # be kept, told once) join the catalogue, in ten languages
        catalogue_add=1
        catalogue_dir=catch-capability-lang-add-24
        catalogue_rules='--subject LOCAL3=LOCAL4,LOCAL5 --subject LOCAL6=LOCAL7 --subject LOCAL13=LOCAL9,LOCAL10,LOCAL11,LOCAL12|--subject LOCAL3=LOCAL4,LOCAL5 --subject LOCAL6=LOCAL7 --subject LOCAL13=LOCAL9,LOCAL10,LOCAL11,LOCAL12,LOCAL14 --subject LOCAL16=LOCAL15'
        items=('Let a full link recover: a new transmission size starts on a drained link (the encoder waits until the frames of the size before were acknowledged, at most 4 s) with its target from what the link carried while it drained, and frames go behind a large picture while all they add stays within half its bytes, on HEVC and H.264; a steered headset stream on H.264 no longer drops a late encoded frame for a key frame (row 1034).'
               'Shorten the transmission search: a window that can no longer come near its number ends at once unless it is still climbing out of its key frame, only a near miss is measured again and with no new bit rate, and a size that delivered under half of 30 a second is not tried at the second numbers (row 1034).'
               'When no size holds either set of numbers, send the size and rate whose window came nearest its number and tell the person (LOCAL14); a calibration that cannot be kept is told once (LOCAL15, LOCAL16); ten languages (row 1034).')
        ;;
    krdp:25)
        dsc="$base/krdp_6.7.4-1+stereo3d24.dsc"
        sha=dccd1796e3f32bfe182755f0f2ff62630311860134ab274cf691f5bec605f25f
        version=6.7.4-1+stereo3d25
        series=(r1034-0025-VideoStream-a-link-format-chosen-on-the-phone-is-the-transmission-s-size-and-packing.patch)
        ours=("${series[@]}")
        # no build dependency changes, no catalogue change
        control=()
        items=('A link format chosen on the phone (sbs-720, tb-720, tb-half-720, sbs-half-720) is the transmission'"'"'s size and packing: for an app that takes pictures of any size its canvas is asked of the compositor from the start and the automatic search does not run, as for a size chosen in Display Settings; the desktop keeps the screen'"'"'s mode; a size the person chooses on the headset screen'"'"'s page is sent in the format'"'"'s packing and Automatic gives the format back; an older app is unchanged (row 1034).'
               'The steering'"'"'s ceiling is taken on the packed picture, and the person'"'"'s size and the phone'"'"'s format start without a drain hold (row 1034).')
        ;;
    krdp:26)
        dsc="$base/krdp_6.7.4-1+stereo3d25.dsc"
        sha=9665748e561849bd81f706219e8ca31f2e8bcb8f55908d8ccbc4c5492907a8c4
        version=6.7.4-1+stereo3d26
        series=(r1034-0026-PanelDescriptor-a-link-format-the-app-only-guessed-is-set-aside-and-the-computer-calibrate.patch
                r1034-0027-TransmissionNumbers-the-quantiser-line-per-transmission-size.patch)
        ours=("${series[@]}")
        # no build dependency changes, no catalogue change
        control=()
        items=('A link format the Android app only guessed (its own Automatic, marked linkFormatAutomatic) is set aside where this server'"'"'s confirmed descriptor reaches the phone (its own discovery over ssdp and usb, a descriptor file): the computer calibrates the transmission as on the native link; over KDE Connect, whose reply gives the phone its own descriptor, the guess stays the format; a format the person chose and an older app are unchanged (row 1034).'
               'The encoder'"'"'s quantiser line is taken per transmission size (TransmissionNumbers::Lines, measured per size with the area shrink and the receiver'"'"'s enlargement), so a picture sent below the desktop'"'"'s size holds the 10 % and 5 % artifact numbers too (row 1034).')
        ;;
    kpipewire:20)
        dsc="$base/kpipewire_6.7.4-1+stereo3d19.dsc"
        sha=8e2e8635a4711ebb19719d273e589c3161ee98d7862f7a44aaab32762a21e836
        version=6.7.4-1+stereo3d20
        series=(r1034-0013-Encoder-a-quantiser-ceiling-per-encoder-and-which-encoder-opened.patch)
        ours=("${series[@]}")
        control=()
        # the new methods and signal, at the version that brings them
        symbols=('libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream27setEncoderMaximumQuantizersERK5QHashI7QStringhE@Base 6.7.4-1+stereo3d20'
                 'libkpipewirerecord6| _ZNK25PipeWireBaseEncodedStream24encoderMaximumQuantizersEv@Base 6.7.4-1+stereo3d20'
                 'libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream13encoderOpenedERK7QString@Base 6.7.4-1+stereo3d20')
        items=('A quantiser ceiling per encoder (setEncoderMaximumQuantizers, by FFmpeg'"'"'s name of the encoder), taken by the encoder that opens from its first picture, and a signal that says which encoder opened (encoderOpened); a consumer that sets none sees no change (row 1034).')
        ;;
    kpipewire:22)
        # Supersede the unpublished +21 directly from published +20. The
        # four added symbols first ship with the DEP-3 patches in +22.
        # The frame packing SEI of a network screen's 3D format, for a DLNA television's own player (not built
        # for publication, which proved the change from the +stereo3d20 source tree in its rig)
        dsc="$base/kpipewire_6.7.4-1+stereo3d20.dsc"
        sha=6449b0768a0b2b676ec83fbe5247a9d7a1c7def55baf7307f3a52dd09aa4785a
        version=6.7.4-1+stereo3d22
        series=(r888-0001-Encoder-write-the-frame-packing-a-consumer-names-while-encoding.patch
                r888-0002-Produce-close-the-old-encoder-before-the-remade-one-opens.patch
                r888-0003-Produce-a-remade-encoder-that-cannot-be-made-is-told-and-the-stream-ends.patch
                r888-0004-Produce-at-a-constant-rate-one-clock-and-one-credit-for-new-and-repeated-frames.patch)
        ours=("${series[@]}")
        control=()
        symbols=('libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream15setFramePackingERKNS_12FramePackingE@Base 6.7.4-1+stereo3d22'
                 'libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream20canWriteFramePackingERK7QStringRKNS_12FramePackingE@Base 6.7.4-1+stereo3d22'
                 'libkpipewirerecord6| _ZNK25PipeWireBaseEncodedStream12FramePacking7isValidEb@Base 6.7.4-1+stereo3d22'
                 'libkpipewirerecord6| _ZNK25PipeWireBaseEncodedStream12framePackingEv@Base 6.7.4-1+stereo3d22')
        items=('The H.264 and HEVC encoders write the frame packing SEI a consumer names (setFramePacking, with the SEI'"'"'s own fields: every frame_packing_arrangement_type of H.264 Table D-9 and H.265 Table D.8, the quincunx flag, content_interpretation_type 0, 1 or 2), while they encode, from Stereo 3D side data on each frame; a change makes the next frame one key frame with the new mark (HEVC VA-API is opened again for it); canWriteFramePacking answers per value and encoder (libx264 content 1 only, libopenh264 and libx265 none); a refused frame keeps the change for the next one; nothing changes for a consumer that names none (row 888).'
               'When the card'"'"'s conversion for NVENC is settled during a stream, the old encoder is closed before the remade one opens: the new NVENC session opened beside the old one on the process'"'"'s one CUDA context, and a thread of the NVIDIA driver'"'"'s video library born with the old session faulted at the new session'"'"'s first frames, so every stream that met the remake could end in a crash (row 888).'
               'A remade encoder that cannot be made is told through encodingError and the stream ends (destroy, queued from the PipeWire callback), as restartEncoder and recoverFilter end, and a parameter change before destroy runs does not set the stream up again; before, one log line and a null encoder that the consumer waited on (row 888).'
               'At a constant rate, new and repeated frames spend one credit on one steady clock: the repeat timer counted from each new frame and encoded outside the credit, so a stream asked for 30 pictures a second carried 35 to 41 (row 888). The repeat timer is a precise one for every consumer; without a constant rate it keeps its one repeat after 100 ms, now within a millisecond of it.')
        ;;
    kpipewire:23)
        # Supersede the unpublished +22 (and +21) directly from published +20.
        # The four added symbols first ship with the DEP-3 patches in +23.
        # The frame packing SEI of a network screen's 3D format, for a DLNA television's own player (not built
        # for publication, which proved the change from the +stereo3d20 source tree in its rig)
        dsc="$base/kpipewire_6.7.4-1+stereo3d20.dsc"
        sha=6449b0768a0b2b676ec83fbe5247a9d7a1c7def55baf7307f3a52dd09aa4785a
        version=6.7.4-1+stereo3d23
        series=(r888-0001-Encoder-write-the-frame-packing-a-consumer-names-while-encoding.patch
                r888-0002-Produce-close-the-old-encoder-before-the-remade-one-opens.patch
                r888-0003-Produce-a-remade-encoder-that-cannot-be-made-is-told-and-the-stream-ends.patch
                r888-0004-Produce-at-a-constant-rate-one-clock-and-one-credit-for-new-and-repeated-frames.patch
                r888-0005-Produce-an-encoder-rebuilt-for-a-new-size-that-cannot-be-made-is-told-and-the-stream-ends.patch
                r888-0006-Produce-close-the-old-encoder-before-the-one-rebuilt-for-a-new-size-opens.patch
                r888-0007-Encoder-one-small-NVENC-session-opened-first-and-kept-for-the-process-s-life.patch)
        ours=("${series[@]}")
        control=()
        symbols=('libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream15setFramePackingERKNS_12FramePackingE@Base 6.7.4-1+stereo3d23'
                 'libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream20canWriteFramePackingERK7QStringRKNS_12FramePackingE@Base 6.7.4-1+stereo3d23'
                 'libkpipewirerecord6| _ZNK25PipeWireBaseEncodedStream12FramePacking7isValidEb@Base 6.7.4-1+stereo3d23'
                 'libkpipewirerecord6| _ZNK25PipeWireBaseEncodedStream12framePackingEv@Base 6.7.4-1+stereo3d23')
        items=('The H.264 and HEVC encoders write the frame packing SEI a consumer names (setFramePacking, with the SEI'"'"'s own fields: every frame_packing_arrangement_type of H.264 Table D-9 and H.265 Table D.8, the quincunx flag, content_interpretation_type 0, 1 or 2), while they encode, from Stereo 3D side data on each frame; a change makes the next frame one key frame with the new mark (HEVC VA-API is opened again for it); canWriteFramePacking answers per value and encoder (libx264 content 1 only, libopenh264 and libx265 none); a refused frame keeps the change for the next one; nothing changes for a consumer that names none (row 888).'
               'When the card'"'"'s conversion for NVENC is settled during a stream, the old encoder is closed before the remade one opens, as restartEncoder and recoverFilter do: with NVIDIA'"'"'s driver 615.71.09 KRdp died seconds later in every run that closed the process'"'"'s first NVENC session while the remade one was open (SIGSEGV in libnvcuvid.so.1, 10.75 to 10.82 s after the first frame), and lived in every run with the old one closed first (three runs each, alone on the card, with each other change of the series left out in turn); NVIDIA'"'"'s developer forum reports that use after free since driver 520.56.06 (topic 269974) (row 888).'
               'A remade encoder that cannot be made is told through encodingError and the stream ends (destroy, queued from the PipeWire callback), as restartEncoder and recoverFilter end, and a parameter change before destroy runs does not set the stream up again; before, one log line and a null encoder that the consumer waited on (row 888).'
               'At a constant rate, new and repeated frames spend one credit on one steady clock: the repeat timer counted from each new frame and encoded outside the credit, so a stream asked for 30 pictures a second carried 35 to 41 (row 888). The repeat timer is a precise one for every consumer; without a constant rate it keeps its one repeat after 100 ms, now within a millisecond of it.'
               'An encoder rebuilt for a new size of the source that cannot be made is told through encodingError and the stream ends, as a failed remake ends; before, one log line and the worker threads stopped with a null encoder that the consumer waited on (row 888).'
               'An encoder rebuilt for a new size of the source closes the old one first, as a remake does: on the published +20, and on this series without the change, KRdp died seconds after the screen it streamed was turned (SIGSEGV in libnvcuvid.so.1, three runs of three each), and with it lived through both turns (three of three) (row 888).'
               'One small NVENC session (256x144) is opened before the process'"'"'s first NVENC encoder, on the CUDA device the encoders share, kept open while the process runs and closed at its exit, the workaround NVIDIA'"'"'s developer forum gives for the same use after free (topic 269974): with two streams in one process, the first-opened one ending while the other runs, a KRdp server with two clients, the picture converted on the processor, died each time its first client left (SIGSEGV in libnvcuvid.so.1, 10.84 to 10.89 s after the first frame, seven runs of seven without the change), and with the session kept it lived (three of three with the processor'"'"'s conversion, three of three with the card'"'"'s). The session is closed by an exit handler registered after the driver'"'"'s own, which waits for every NVENC session still open: without it a program that had opened NVENC never ended. When the session cannot be opened, the NVENC encoder that asked is not made and the log says why; KPipeWire'"'"'s choice goes on to the next encoder, and a stream that forced NVENC does not start (row 888).')
        ;;
    kpipewire:25)
        # Supersede the unpublished +21, +22 and +23 directly from published +20: the whole of +23's series, r888-0007 with
        # its header corrected, and r888-0008 and r888-0009 after it (+24 is the picture fixes, on the same +23).
        # The four added symbols carry +25, the first of this series meant for publication, so a program built on them
        # (the Throw) asks for the generation whose streams tell why they end.
        # The frame packing SEI of a network screen's 3D format, for a DLNA television's own player (not built
        # for publication, which proved the change from the +stereo3d20 source tree in its rig)
        dsc="$base/kpipewire_6.7.4-1+stereo3d20.dsc"
        sha=6449b0768a0b2b676ec83fbe5247a9d7a1c7def55baf7307f3a52dd09aa4785a
        version=6.7.4-1+stereo3d25
        series=(r888-0001-Encoder-write-the-frame-packing-a-consumer-names-while-encoding.patch
                r888-0002-Produce-close-the-old-encoder-before-the-remade-one-opens.patch
                r888-0003-Produce-a-remade-encoder-that-cannot-be-made-is-told-and-the-stream-ends.patch
                r888-0004-Produce-at-a-constant-rate-one-clock-and-one-credit-for-new-and-repeated-frames.patch
                r888-0005-Produce-an-encoder-rebuilt-for-a-new-size-that-cannot-be-made-is-told-and-the-stream-ends.patch
                r888-0006-Produce-close-the-old-encoder-before-the-one-rebuilt-for-a-new-size-opens.patch
                r888-0007-Encoder-one-small-NVENC-session-opened-first-and-kept-for-the-process-s-life.patch
                r888-0008-Produce-an-encoder-that-cannot-be-restarted-or-recovered-is-told-before-the-stream-ends.patch
                r888-0009-Encoder-a-small-NVENC-session-that-cannot-be-opened-is-tried-once-and-said-once.patch)
        ours=("${series[@]}")
        control=()
        symbols=('libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream15setFramePackingERKNS_12FramePackingE@Base 6.7.4-1+stereo3d25'
                 'libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream20canWriteFramePackingERK7QStringRKNS_12FramePackingE@Base 6.7.4-1+stereo3d25'
                 'libkpipewirerecord6| _ZNK25PipeWireBaseEncodedStream12FramePacking7isValidEb@Base 6.7.4-1+stereo3d25'
                 'libkpipewirerecord6| _ZNK25PipeWireBaseEncodedStream12framePackingEv@Base 6.7.4-1+stereo3d25')
        items=('The H.264 and HEVC encoders write the frame packing SEI a consumer names (setFramePacking, with the SEI'"'"'s own fields: every frame_packing_arrangement_type of H.264 Table D-9 and H.265 Table D.8, the quincunx flag, content_interpretation_type 0, 1 or 2), while they encode, from Stereo 3D side data on each frame; a change makes the next frame one key frame with the new mark (HEVC VA-API is opened again for it); canWriteFramePacking answers per value and encoder (libx264 content 1 only, libopenh264 and libx265 none); a refused frame keeps the change for the next one; nothing changes for a consumer that names none (row 888).'
               'When the card'"'"'s conversion for NVENC is settled during a stream, the old encoder is closed before the remade one opens, as restartEncoder and recoverFilter do: with NVIDIA'"'"'s driver 615.71.09 KRdp died seconds later in every run that closed the process'"'"'s first NVENC session while the remade one was open (SIGSEGV in libnvcuvid.so.1, 10.75 to 10.82 s after the first frame), and lived in every run with the old one closed first (three runs each, alone on the card, with each other change of the series left out in turn); NVIDIA'"'"'s developer forum reports that use after free since driver 520.56.06 (topic 269974) (row 888).'
               'A remade encoder that cannot be made is told through encodingError and the stream ends (destroy, queued from the PipeWire callback), as restartEncoder and recoverFilter end, and a parameter change before destroy runs does not set the stream up again; before, one log line and a null encoder that the consumer waited on (row 888).'
               'At a constant rate, new and repeated frames spend one credit on one steady clock: the repeat timer counted from each new frame and encoded outside the credit, so a stream asked for 30 pictures a second carried 35 to 41 (row 888). The repeat timer is a precise one for every consumer; without a constant rate it keeps its one repeat after 100 ms, now within a millisecond of it.'
               'An encoder rebuilt for a new size of the source that cannot be made is told through encodingError and the stream ends, as a failed remake ends; before, one log line and the worker threads stopped with a null encoder that the consumer waited on (row 888).'
               'An encoder rebuilt for a new size of the source closes the old one first, as a remake does: on the published +20, and on this series without the change, KRdp died seconds after the screen it streamed was turned (SIGSEGV in libnvcuvid.so.1, three runs of three each), and with it lived through both turns (three of three) (row 888).'
               'One small NVENC session (256x144) is opened before the process'"'"'s first NVENC encoder, on the CUDA device the encoders share, kept open while the process runs and closed at its exit: khizbulin'"'"'s workaround on NVIDIA'"'"'s developer forum for the same use after free (topic 269974), confirmed there by war4peace, bot.nuunuu and jawilso3. With two streams in one process, the first-opened one ending while the other runs, a KRdp server with two clients, the picture converted on the processor, died each time its first client left (SIGSEGV in libnvcuvid.so.1): 10.74 to 10.89 s after the first frame when the client left at 4 or 8 s, 20.68 to 20.80 s after it when the client left at 15 s; with the session kept it lived (three of three with the processor'"'"'s conversion, three of three with the card'"'"'s). The session is closed by an exit handler registered after the driver'"'"'s own, which waits for every NVENC session still open: with the session left open, Spectacle was still running 12 s after an NVENC recording'"'"'s stop. The cost, for the whole life of every process that uses NVENC: one of the card'"'"'s encoder sessions, 4 MiB of card memory and 14 MiB of resident memory (row 888).'
               'An encoder that cannot be opened again after a change of the target bitrate, the quantiser ceiling, the key frame interval or (hevc_vaapi) the frame packing, and a filter graph that cannot be recovered, are told through encodingError, once, before the stream ends, as a failed remake and a failed rebuild for a new size already are; before, the stream finished as if it had been stopped, with nothing told (row 888).'
               'The small NVENC session is tried once in a process: when it cannot be opened (no NVIDIA card, every encoder session of the card taken), NVENC is not used until the program is started again and the log says so once, with the reason, and with what NVIDIA'"'"'s driver does only where an NVIDIA device is there; KPipeWire'"'"'s choice goes on to the next encoder, and a stream that forced NVENC does not start. An NVENC encoder refused for a stream is a warning in the log, no longer a debug line (row 888).')
        ;;
    kpipewire:27)
        # Supersede the unpublished +21 to +25 directly from published +20: +24 as its stage holds it (r888-0001 to
        # 0006, then r1309-0001 to 0003 unchanged, its three build dependencies and its five symbols), r888-0007 to 0009 as
        # +25 had them (0007's header with a corrected figure), and r888-0010 to 0019, five of them
        # upstream's own commits. The four added symbols of the recorder carry +27, the first of this series meant for
        # publication; the five of the picture fixes keep +24.
        dsc="$base/kpipewire_6.7.4-1+stereo3d20.dsc"
        sha=6449b0768a0b2b676ec83fbe5247a9d7a1c7def55baf7307f3a52dd09aa4785a
        version=6.7.4-1+stereo3d27
        series=(r888-0001-Encoder-write-the-frame-packing-a-consumer-names-while-encoding.patch
                r888-0002-Produce-close-the-old-encoder-before-the-remade-one-opens.patch
                r888-0003-Produce-a-remade-encoder-that-cannot-be-made-is-told-and-the-stream-ends.patch
                r888-0004-Produce-at-a-constant-rate-one-clock-and-one-credit-for-new-and-repeated-frames.patch
                r888-0005-Produce-an-encoder-rebuilt-for-a-new-size-that-cannot-be-made-is-told-and-the-stream-ends.patch
                r888-0006-Produce-close-the-old-encoder-before-the-one-rebuilt-for-a-new-size-opens.patch
                r1309-0001-PipeWireSourceItem-show-a-stream-of-two-views-as-one-view.patch
                r1309-0002-PipeWireSourceItem-show-a-pair-in-a-declared-layer-each-view-to-its-eye.patch
                r1309-0003-PipeWireSourceItem-one-connection-for-every-layer-a-refusal-that-lasts-as-long-as-its-reason.patch
                r888-0007-Encoder-one-small-NVENC-session-opened-first-and-kept-for-the-process-s-life.patch
                r888-0008-Produce-an-encoder-that-cannot-be-restarted-or-recovered-is-told-before-the-stream-ends.patch
                r888-0009-Encoder-a-small-NVENC-session-that-cannot-be-opened-is-tried-once-and-said-once.patch
                r888-0010-NVENC-the-card-s-conversion-is-prepared-in-a-process-of-its-own.patch
                r888-0011-NVENC-a-refusal-is-the-codec-s-not-the-card-s.patch
                r888-0012-Every-end-of-an-encoded-stream-is-told-once-and-only-an-end.patch
                r888-0013-Fix-NULL-pointer-dereference-with-SPA-DATA-MemPtr-buffers.patch
                r888-0014-pwhelpers-do-not-miscalculate-the-buffer-size.patch
                r888-0015-encoder-make-sure-to-never-leak-frames.patch
                r888-0016-Don-t-use-dma-buf-with-software-renderers.patch
                r888-0017-stop-leaking-dictionaries.patch
                r888-0018-A-stream-destroyed-after-its-program-s-QCoreApplication-ends-too.patch
                r888-0019-A-stream-stopped-while-its-source-is-not-streaming-keeps-its-last-frames.patch)
        ours=("${series[@]}")
        control=('               libpipewire-0.3-dev (>= 0.3.33~),|               libpipewire-0.3-dev (>= 0.3.33~),
               libstereo-declare-dev (>= 1.12.2~),'
                 '               libwayland-dev,|               libwayland-dev (>= 1.24.0~),'
                 '               qt6-declarative-dev (>= 6.6.0+dfsg~),|               qt6-declarative-dev (>= 6.6.0+dfsg~),
               wayland-protocols,')
        # the helper of r888-0010
        install=('libkpipewirerecord6|usr/lib/${DEB_HOST_MULTIARCH}/libexec/kpipewire-prepare-card-conversion')
        symbols=('libkpipewire6| _ZN18PipeWireSourceItem12updatePolishEv@Base 6.7.4-1+stereo3d24'
                 'libkpipewire6| _ZN18PipeWireSourceItem24stereoLayerActiveChangedEv@Base 6.7.4-1+stereo3d24'
                 'libkpipewire6| _ZN18PipeWireSourceItem25stereoLayerFailureChangedEv@Base 6.7.4-1+stereo3d24'
                 'libkpipewire6| _ZNK18PipeWireSourceItem18stereoLayerFailureEv@Base 6.7.4-1+stereo3d24'
                 'libkpipewire6| _ZNK18PipeWireSourceItem19isStereoLayerActiveEv@Base 6.7.4-1+stereo3d24'
                 'libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream15setFramePackingERKNS_12FramePackingE@Base 6.7.4-1+stereo3d27'
                 'libkpipewirerecord6| _ZN25PipeWireBaseEncodedStream20canWriteFramePackingERK7QStringRKNS_12FramePackingE@Base 6.7.4-1+stereo3d27'
                 'libkpipewirerecord6| _ZNK25PipeWireBaseEncodedStream12FramePacking7isValidEb@Base 6.7.4-1+stereo3d27'
                 'libkpipewirerecord6| _ZNK25PipeWireBaseEncodedStream12framePackingEv@Base 6.7.4-1+stereo3d27')
        items=('The H.264 and HEVC encoders write the frame packing SEI a consumer names (setFramePacking, with the SEI'"'"'s own fields: every frame_packing_arrangement_type of H.264 Table D-9 and H.265 Table D.8, the quincunx flag, content_interpretation_type 0, 1 or 2), while they encode, from Stereo 3D side data on each frame; a change makes the next frame one key frame with the new mark (HEVC VA-API is opened again for it); canWriteFramePacking answers per value and encoder (libx264 content 1 only, libopenh264 and libx265 none); a refused frame keeps the change for the next one; nothing changes for a consumer that names none (row 888).'
               'When the card'"'"'s conversion for NVENC is settled during a stream, the old encoder is closed before the remade one opens, as restartEncoder and recoverFilter do: with NVIDIA'"'"'s driver 615.71.09 KRdp died seconds later in every run that closed the process'"'"'s first NVENC session while the remade one was open (SIGSEGV in libnvcuvid.so.1, 10.75 to 10.82 s after the first frame), and lived in every run with the old one closed first (three runs each, alone on the card, with each other change of the series left out in turn); NVIDIA'"'"'s developer forum reports that use after free since driver 520.56.06 (topic 269974) (row 888).'
               'A remade encoder that cannot be made is told through encodingError and the stream ends (destroy, queued from the PipeWire callback), as restartEncoder and recoverFilter end, and a parameter change before destroy runs does not set the stream up again; before, one log line and a null encoder that the consumer waited on (row 888).'
               'At a constant rate, new and repeated frames spend one credit on one steady clock: the repeat timer counted from each new frame and encoded outside the credit, so a stream asked for 30 pictures a second carried 35 to 41 (row 888). The repeat timer is a precise one for every consumer; without a constant rate it keeps its one repeat after 100 ms, now within a millisecond of it.'
               'An encoder rebuilt for a new size of the source that cannot be made is told through encodingError and the stream ends, as a failed remake ends; before, one log line and the worker threads stopped with a null encoder that the consumer waited on (row 888).'
               'An encoder rebuilt for a new size of the source closes the old one first, as a remake does: on the published +20, and on this series without the change, KRdp died seconds after the screen it streamed was turned (SIGSEGV in libnvcuvid.so.1, three runs of three each), and with it lived through both turns (three of three) (row 888).'
               'One small NVENC session (256x144) is opened before the process'"'"'s first NVENC encoder, on the CUDA device the encoders share, kept open while the process runs and closed at its exit: khizbulin'"'"'s workaround on NVIDIA'"'"'s developer forum for the same use after free (topic 269974), confirmed there by war4peace, bot.nuunuu and jawilso3. With two streams in one process, the first-opened one ending while the other runs, a KRdp server with two clients, the picture converted on the processor, died each time its first client left (SIGSEGV in libnvcuvid.so.1): 10.74 to 10.89 s after the first frame when the client left at 4 or 8 s, 20.68 to 20.80 s after it when the client left at 15 s; with the session kept it lived (three of three with the processor'"'"'s conversion, three of three with the card'"'"'s). The session is closed by an exit handler registered after the driver'"'"'s own, which waits for every NVENC session still open: with the session left open, Spectacle was still running 12 s after an NVENC recording'"'"'s stop. The cost, for the whole life of every process that uses NVENC: one of the card'"'"'s encoder sessions, 4 MiB of card memory and 14 MiB of resident memory (row 888).'
               'An encoder that cannot be opened again after a change of the target bitrate, the quantiser ceiling, the key frame interval or (hevc_vaapi) the frame packing, and a filter graph that cannot be recovered, are told through encodingError, once, before the stream ends, as a failed remake and a failed rebuild for a new size already are; before, the stream finished as if it had been stopped, with nothing told (row 888).'
               'The small NVENC session is tried once in a process: when it cannot be opened (no NVIDIA card, every encoder session of the card taken), NVENC is not used until the program is started again and the log says so once, with the reason, and with what NVIDIA'"'"'s driver does only where an NVIDIA device is there; KPipeWire'"'"'s choice goes on to the next encoder, and a stream that forced NVENC does not start. An NVENC encoder refused for a stream is a warning in the log, no longer a debug line (row 888).'
               'A window'"'"'s live preview on a 3D output (the task manager'"'"'s tooltip) shows the window in 3D: PipeWireSourceItem shows a stream marked as two views side by side in a declared layer under its window, each view to its eye, through libstereo-declare; it drew the whole pair as one picture, so the preview showed two small copies of the window side by side, alike in both eyes (row 1309).'
               'One connection per process holds what the layers share (a thread with its event queue, one registry freed on the compositor with wl_fixes, one of each global); a layer holds only its own surface, subsurface, viewport, declaration and buffers, and exists only while its item is shown whole, so nothing grows on the compositor with the number of previews shown. The subsurface is synchronised with its window, and at a fractional scale the hole and the layer cover the same device pixels (row 1309).'
               'Where the layer cannot be made, the pair is shown as its left view, whole and flat: the read-only properties stereoLayerActive and stereoLayerFailure say so and why, the journal says each reason once (a compositor that takes no stereo content declaration, and an item an effect hides from its window as the sharing dialog'"'"'s chooser does, included), and a refusal lasts only as long as its reason. A window on a 3D output previewed on a 2D output is drawn from its left view. A stream without the mark, and what every recording client receives, are unchanged (row 1309).'
               'Build-Depends: libstereo-declare-dev (>= 1.12.2~) and wayland-protocols for the layer, libwayland-dev (>= 1.24.0~) for wl_fixes; libkpipewire6 takes no Qt private ABI (row 1309).'
               'A program that ends while the card'"'"'s conversion for NVENC is being prepared ends as it should: the preparation (NVIDIA'"'"'s driver compiling scale_cuda, 8 to 14 seconds with an empty compile cache) ran on a thread of the program and the driver'"'"'s free() aborted in the program'"'"'s exit, for one Spectacle'"'"'s after a short recording; it runs in a helper of its own now, kpipewire-prepare-card-conversion, which ends with its program (row 888).'
               'A small NVENC session that cannot be opened turns off NVENC for its own codec, no longer for the other one too (row 888).'
               'Every end of an encoded stream is told through encodingError, once, and only an end: a source the compositor ends (its stream is then finished and destroyed) and a stream that cannot be created (destroying it waited for ever) were told to nobody; the word that an encoder gives no output no longer hides the end that follows; buffers without memory are told once; an end the consumer asked for is told as none (row 888).'
               'Carry five commits of KPipeWire'"'"'s master: a null pointer with SPA_DATA_MemPtr buffers (George G), a copied frame'"'"'s size and leaked frames and dictionaries (Harald Sitter), no dma-buf with software renderers, which leak every import (Andy Weber).'
               'A stream destroyed after its program'"'"'s QCoreApplication finishes its frames, closes its output and ends; it waited for ever, for one Spectacle'"'"'s when the screen it records is turned off (row 888).'
               'A stream stopped while its source stands still or has gone writes the frames its encoder still holds; they were lost, for one a whole short recording of Spectacle'"'"'s whose screen was turned off (row 888).'
               'Supersedes the unpublished +stereo3d21 to +stereo3d25.')
        ;;
    krdp:27)
        dsc="$base/krdp_6.7.4-1+stereo3d26.dsc"
        sha=30133aa41b26221fc5e431a8fb3ce2bc064f5ab3b3d1707677e9a2b59577b071
        version=6.7.4-1+stereo3d27
        series=(r1034-0028-TransmissionNumbers-the-quantiser-line-per-encoder.patch)
        ours=("${series[@]}")
        # the per-encoder ceilings come from KPipeWire +20
        control=('               libkpipewire-dev (>= 6.7.4-1+stereo3d19),|               libkpipewire-dev (>= 6.7.4-1+stereo3d20),'
                 'Depends: libkpipewirerecord6 (>= 6.7.4-1+stereo3d18), ${misc:Depends},|Depends: libkpipewirerecord6 (>= 6.7.4-1+stereo3d20), ${misc:Depends},')
        items=('The encoder'"'"'s quantiser line is taken per encoder as well as per size (TransmissionNumbers::Lines; KPipeWire +20 applies it to the encoder that opens), at no size coarser than +25'"'"'s line: the finer values the bench measured are kept (VA-API HEVC 21 at the desktop'"'"'s size, 19 at three quarters, 22 at two thirds, 21 at a third), so NVIDIA'"'"'s HEVC is no longer held to VA-API'"'"'s line; an encoder the bench did not measure keeps +25'"'"'s line; the log names the encoder and its ceiling (row 1034).'
               'Depend on KPipeWire +stereo3d20 (row 1034).')
        ;;
    krdp:28)
        dsc="$base/krdp_6.7.4-1+stereo3d27.dsc"
        sha=4d6ce65b4f591606803c1634b3c2930938da6683b9a7bc50c997d2a782aa8583
        version=6.7.4-1+stereo3d28
        series=(r1034-0029-headset-the-acknowledgement-deadline-as-a-model-with-the-measured-cases-red.patch
                r1034-0030-headset-a-deadline-that-counts-the-bytes-on-the-link-and-excuses-a-drain.patch
                r1034-0031-headset-a-phone-that-stops-while-the-search-drains-again-and-again-red.patch
                r1034-0032-headset-excuse-the-drain-s-wait-once-after-the-last-acknowledgement.patch)
        ours=("${series[@]}")
        # no build dependency changes, no catalogue change
        control=()
        items=('The headset channel no longer takes a phone whose pictures are still crossing a slow link for a phone that stopped: after the first acknowledgement its deadline is twice the time the unacknowledged bytes need at the link'"'"'s measured rate (a delivery rate as TCP'"'"'s BBR measures it, the highest of the last 10 s), 1 to 5 s, never less than that time and 1 s more, and it does not run while the encoder is held for a drain before a new size (at most the drain'"'"'s 4 s once after the last acknowledgement, however many drains follow); a phone that stops is noticed at the latest 5 s after its last acknowledgement, or the bytes'"'"' time and 1 s more when longer, plus at most those 4 s; the stream stayed HEVC where it fell back to H.264 with the phone acknowledging (row 1034, trap 69).'
               'The bytes the link carried while it drained are read on the counter they started on, and not used when the codec changed during the drain (logged), where an H.264 fallback in the drain was taken for 6.4e19 bit/s (row 1034, trap 69).')
        ;;
    krdp:29)
        dsc="$base/krdp_6.7.4-1+stereo3d28.dsc"
        sha=cd7ee15608ac875a5d538f4f3e801113deccc10e50564707849b8abf263b6289
        version=6.7.4-1+stereo3d29
        series=(r1299-0001-panel-session-warnings.patch
                r1299-0002-panel-control-failures.patch)
        ours=("${series[@]}")
        control=()
        items=('Record the panel name and the reason for a capture, tracking or video failure in the journal. Send the cause to supported paired headsets over the control connection. Preserve the compositor message and stop the connection when the tracking grant fails before initialization.')
        ;;
    krdp:30)
        dsc="$base/krdp_6.7.4-1+stereo3d28.dsc"
        sha=cd7ee15608ac875a5d538f4f3e801113deccc10e50564707849b8abf263b6289
        version=6.7.4-1+stereo3d30
        series=(r1299-0001-panel-session-warnings.patch
                r1299-0002-panel-control-failures.patch
                r1299-0003-panel-refusal-and-stream-lifecycle.patch)
        ours=("${series[@]}")
        control=()
        items=(
            'Report headset capture and channel failures with the device name and send the reason over paired TLS to viewers that request it. Preserve the compositor explanation and scope settings advice to the saved panel refusal.'
            'Warn once per failed secure setup streak. Report a shared capture failure once, close each connection and handle the compositor stream closed event.'
            'Reject an invalid tracking grant before initialization. Queue removal in Server.cpp so an early refusal cannot destroy the connection inside initialize(). The tracking notice on native leases is not reachable today.'
            'The libupnp22 dependency floor rises from 2:22.3.0 to 2:22.4.1. The deb-multimedia build archive now offers 2:22.4.1-dmo1 and no longer lists 2:22.3.0. The Debian build has epoch 1.'
            'Panel changes by Daniel Campos Ramos on KRdp by Arjen Hiemstra, Aleix Pol Gonzalez and KDE contributors.'
        )
        ;;
    krdp:31)
        dsc="$base/krdp_6.7.4-1+stereo3d30.dsc"
        sha=d2bad501a08cda5188c7537fa2e88bde9c30433563fbcaf0f6d1b2147e81e5dd
        version=6.7.4-1+stereo3d31
        series=(r1301-0001-stereotracking-menu-key-message.patch
                r1301-0002-stereotracking-computer-controller-works-the-menu.patch)
        ours=("${series[@]}")
        # libsystemd0 is already a Depends (krdpserver); libKRdp now links it too. No build dependency changes.
        control=()
        items=(
            'A phone that offers the menu keys on the pose channel (capability bit 1 with bit 0) is answered SELECT 3, and KRdp sends it MENU_KEY messages (type 7, as the flat-headset page pose-channel-menu-keys.md defines them); any other phone is answered as before, and no MENU_KEY is ever sent to it (row 1301).'
            'While such a session is live, the game controller connected to the computer works the phone'"'"'s on-screen menu: the Menu button (Start) held with the pad'"'"'s up or down. The controller is not grabbed: the game still receives every button. One controller at a time; a controller that leaves with a key down cancels it; a controller that cannot be read is logged once with its reason and the session goes on (row 1301).'
            'Controllers are found and followed through libsystemd'"'"'s sd-device, which krdpserver already used; no new dependency (row 1301).'
            'Menu keys by Daniel Campos Ramos on KRdp by Arjen Hiemstra, Aleix Pol Gonzalez and KDE contributors.'
        )
        ;;
    krdp:32)
        dsc="$base/krdp_6.7.4-1+stereo3d30.dsc"
        sha=d2bad501a08cda5188c7537fa2e88bde9c30433563fbcaf0f6d1b2147e81e5dd
        version=6.7.4-1+stereo3d32
        series=(r1301-0001-stereotracking-menu-key-message.patch
                r1301-0002-stereotracking-computer-controller-works-the-menu.patch
                r1301-0003-stereotracking-the-person-s-switch-times-copies-seat-and-problems.patch)
        ours=("${series[@]}")
        # libsystemd0 is already a Depends (krdpserver); libKRdp links it for sd-device and now sd-login. No build
        # dependency changes.
        control=()
        # LOCAL18 (a controller that cannot be read for the headset's menu) and its subject LOCAL17 join the catalogue;
        # the nine other languages carry the English sentence until they are translated
        catalogue_add=1
        catalogue_dir=catch-capability-lang-add-32
        catalogue_rules='--subject LOCAL16=LOCAL15|--subject LOCAL16=LOCAL15 --subject LOCAL17=LOCAL18'
        items=(
            'A phone that offers the menu keys on the pose channel (capability bit 1 with bit 0) is answered SELECT 3, and KRdp sends it MENU_KEY messages (type 7, as the flat-headset page pose-channel-menu-keys.md defines them); any other phone is answered as before, and no MENU_KEY is ever sent to it (row 1301).'
            'While such a session is live, the game controller connected to the computer works the phone'"'"'s on-screen menu: the Menu button (Start) held with the pad'"'"'s up or down. The controller is not grabbed: the game still receives every button. One controller at a time; a controller that leaves with a key down cancels it (row 1301).'
            'The person'"'"'s switch: System Settings, Remote Desktop, Headset, "Work the headset'"'"'s menu from this computer'"'"'s controller", on by default; off, the phone'"'"'s offer is not chosen and no controller is opened; a change applies from the phone'"'"'s next connection (row 1301).'
            'A controller that cannot be read is told through the edition'"'"'s problems engine (LOCAL17 and LOCAL18; the nine other languages in English until translated) and cleared when it can be read or leaves (row 1301).'
            'A key change carries the kernel'"'"'s time of the change; a blip under 20 ms is always a press and a release 20 ms apart; a program'"'"'s copy of a pad (Steam'"'"'s virtual controller) that presses within 1 s of the real pad is not followed; while another person'"'"'s session is in front on the seat the controllers are released, and read again when this session is (row 1301).'
            'Controllers are found and followed, and whose session is in front on their seat is read, through libsystemd (sd-device and sd-login); krdpserver already linked libsystemd (for the journal) and it was already a dependency, so none is added (row 1301).'
            'Menu keys by Daniel Campos Ramos on KRdp by Arjen Hiemstra, Aleix Pol Gonzalez and KDE contributors.'
        )
        ;;
    krdp:33)
        dsc="$base/krdp_6.7.4-1+stereo3d30.dsc"
        sha=d2bad501a08cda5188c7537fa2e88bde9c30433563fbcaf0f6d1b2147e81e5dd
        version=6.7.4-1+stereo3d33
        series=(r1301-0001-stereotracking-menu-key-message.patch
                r1301-0002-stereotracking-computer-controller-works-the-menu.patch
                r1301-0003-stereotracking-the-person-s-switch-times-copies-seat-and-problems.patch
                r1301-0004-stereotracking-the-desktop-s-table-a-record-per-controller-a-bluetooth-pad-and-the-clock-limit.patch)
        ours=("${series[@]}")
        # krdp_controller_table links libSDL2 (Debian's sdl2-compat over SDL 3, the library plasma-desktop's Game
        # Controller page uses): its headers to build; libsdl2-2.0-0 comes as a Depends through ${shlibs:Depends}.
        control=('               libpam0g-dev,
|               libpam0g-dev,
               libsdl2-dev (>= 2.24),
')
        # LOCAL17 and LOCAL18 as +32 added them, in their final English; the nine
        # other languages carry the English sentence until they are translated
        catalogue_add=1
        catalogue_dir=catch-capability-lang-add-33
        catalogue_rules='--subject LOCAL16=LOCAL15|--subject LOCAL16=LOCAL15 --subject LOCAL17=LOCAL18'
        items=(
            'A phone that offers the menu keys on the pose channel (capability bit 1 with bit 0) is answered SELECT 3, and KRdp sends it MENU_KEY messages (type 7, as the flat-headset page pose-channel-menu-keys.md defines them); any other phone is answered as before, and no MENU_KEY is ever sent to it (row 1301).'
            'While such a session is live, the game controller connected to the computer works the phone'"'"'s on-screen menu: Start held with the pad'"'"'s up or down. The controller is not grabbed: the game still receives every button. One controller at a time; a controller that leaves with a key down cancels it (row 1301).'
            'Where Start, up and down are on a controller comes from the desktop'"'"'s controller table (SDL'"'"'s game controller database, the one the Game Controller page and games read), looked up by krdp_controller_table in KRdp'"'"'s libexec folder with a 10 s limit; SDL only answers from its database and never acts on the device. A controller the table does not know is read on the kernel'"'"'s codes (BTN_START with the pad keys or the hat); a table that cannot be read is told, never replaced (row 1301).'
            'The person'"'"'s switch: System Settings, Remote Desktop, Headset, "Work the headset'"'"'s menu from this computer'"'"'s controller", on by default; off, the phone'"'"'s offer is not chosen and no controller is opened; a change applies from the phone'"'"'s next connection and alone does not ask for the server'"'"'s restart (row 1301).'
            'A controller that cannot be read is told through the edition'"'"'s problems engine, one record per controller (LOCAL17 and LOCAL18; the nine other languages in English until translated), cleared when it is read or leaves, when the session ends with it gone, when a phone connects with the switch off and when the panel service starts (row 1301).'
            'A key change carries the kernel'"'"'s time of the change; a program'"'"'s copy of a pad (a uinput device, as Steam makes them) that presses within 1 s of a real pad is not followed and is said once per session; a Bluetooth pad (uhid) is a real pad; while another person'"'"'s session, or none, is in front on the seat the controllers are released, and read again when this session is (row 1301).'
            'Head tracking on a link whose round trip is 20 ms or more: a pose whose time is known within up to 100 ms is delivered with that uncertainty, where +32 stopped tracking above 10 ms; above 10 ms the journal says so once per session (STEREO_CLOCK) and nothing is told to the phone (row 1301, Daniel'"'"'s VR tries of 19 December 2026).'
            'New build dependency libsdl2-dev; libsdl2-2.0-0 becomes a dependency through the helper. Controllers and seats are followed through libsystemd, already a dependency (row 1301).'
            'Menu keys by Daniel Campos Ramos on KRdp by Arjen Hiemstra, Aleix Pol Gonzalez and KDE contributors; the controller table is SDL'"'"'s (Sam Lantinga and SDL contributors), through sdl2-compat.'
        )
        ;;
    krdp:34)
        dsc="$base/krdp_6.7.4-1+stereo3d30.dsc"
        sha=d2bad501a08cda5188c7537fa2e88bde9c30433563fbcaf0f6d1b2147e81e5dd
        version=6.7.4-1+stereo3d34
        series=(r1301-0001-stereotracking-menu-key-message.patch
                r1301-0002-stereotracking-computer-controller-works-the-menu.patch
                r1301-0003-stereotracking-the-person-s-switch-times-copies-seat-and-problems.patch
                r1301-0004-stereotracking-the-desktop-s-table-a-record-per-controller-a-bluetooth-pad-and-the-clock-limit.patch
                r1301-0005-stereotracking-one-clock-bound-said-an-ended-panel-session-stops-names-as-arguments.patch)
        ours=("${series[@]}")
        # krdp_controller_table links libSDL2 (Debian's sdl2-compat over SDL 3, the library plasma-desktop's Game
        # Controller page uses): its headers to build; libsdl2-2.0-0 comes as a Depends through ${shlibs:Depends}.
        control=('               libpam0g-dev,
|               libpam0g-dev,
               libsdl2-dev (>= 2.24),
')
        # LOCAL17 and LOCAL18 unchanged since +33 (the controller's name now reaches %s through the details' "args"); the
        # nine other languages carry the English sentence until they are translated
        catalogue_add=1
        catalogue_dir=catch-capability-lang-add-33
        catalogue_rules='--subject LOCAL16=LOCAL15|--subject LOCAL16=LOCAL15 --subject LOCAL17=LOCAL18'
        items=(
            'A phone that offers the menu keys on the pose channel (capability bit 1 with bit 0) is answered SELECT 3, and KRdp sends it MENU_KEY messages (type 7, as the flat-headset page pose-channel-menu-keys.md defines them); any other phone is answered as before, and no MENU_KEY is ever sent to it (row 1301).'
            'While such a session is live, the game controller connected to the computer works the phone'"'"'s on-screen menu: Start held with the pad'"'"'s up or down. The controller is not grabbed: the game still receives every button. One controller at a time; a controller that leaves with a key down cancels it (row 1301).'
            'Where Start, up and down are on a controller comes from the desktop'"'"'s controller table (SDL'"'"'s game controller database, the one the Game Controller page and games read), looked up by krdp_controller_table in KRdp'"'"'s libexec folder with a 10 s limit; SDL only answers from its database and never acts on the device. A controller the table does not know is read on the kernel'"'"'s codes (BTN_START with the pad keys or the hat); a table that cannot be read is told, never replaced (row 1301).'
            'The person'"'"'s switch: System Settings, Remote Desktop, Headset, "Work the headset'"'"'s menu from this computer'"'"'s controller", on by default; off, the phone'"'"'s offer is not chosen and no controller is opened; a change applies from the phone'"'"'s next connection and alone does not ask for the server'"'"'s restart (row 1301).'
            'A controller that cannot be read is told through the edition'"'"'s problems engine, one record per controller (LOCAL17 and LOCAL18; the nine other languages in English until translated), cleared when it is read or leaves, when the session ends with it gone, when a phone connects with the switch off and when the panel service starts (row 1301).'
            'A key change carries the kernel'"'"'s time of the change; a program'"'"'s copy of a pad (a uinput device, as Steam makes them) that presses within 1 s of a real pad is not followed and is said once per session; a Bluetooth pad (uhid) is a real pad; while another person'"'"'s session, or none, is in front on the seat the controllers are released, and read again when this session is (row 1301).'
            'Head tracking on a link whose round trip is 20 ms or more: a pose whose time is known within up to 50 ms is delivered with that uncertainty, where +32 stopped tracking above 10 ms; above 10 ms the journal says so once per session (STEREO_CLOCK) and nothing is told to the phone (row 1301, measured on two real phone links, 19 December 2026).'
            'The 50 ms is the one bound of the pose socket'"'"'s protocol, which both pose readers apply (Plasma Stereo VR Home and the OpenXR runtime'"'"'s RDP head target); +33 delivered times up to 100 ms, so between 50 and 100 ms KRdp said it tracked while both readers refused every pose. Above 50 ms the state is Unavailable with TimingUnavailable, and the journal says why once, with the figure, and once when the time is known within 50 ms again (row 1301, continuation 3).'
            'The end of the panel session reaches the phone as Stopped with no reason, and the pose readers are stopped the same way; before, every ordinary end was told as an error with PermissionDenied. A wrong peer or a revoked approval stays PermissionDenied (row 1301, continuation 3).'
            'A controller'"'"'s name reaches the problems engine inside the record'"'"'s details, never as a word of its command line, where a name beginning "--" was read as an option; bytes that are not UTF-8 become "?". A session'"'"'s first listing waits for running table lookups before it clears records, and a controller not read for a new reason has the old record cleared (row 1301, continuation 3).'
            'New build dependency libsdl2-dev; libsdl2-2.0-0 becomes a dependency through the helper. Controllers and seats are followed through libsystemd, already a dependency (row 1301).'
            'Menu keys by Daniel Campos Ramos on KRdp by Arjen Hiemstra, Aleix Pol Gonzalez and KDE contributors; the controller table is SDL'"'"'s (Sam Lantinga and SDL contributors), through sdl2-compat.'
        )
        ;;
    krdp:35)
        dsc="$base/krdp_6.7.4-1+stereo3d30.dsc"
        sha=d2bad501a08cda5188c7537fa2e88bde9c30433563fbcaf0f6d1b2147e81e5dd
        version=6.7.4-1+stereo3d35
        series=(r1301-0001-stereotracking-menu-key-message.patch
                r1301-0002-stereotracking-computer-controller-works-the-menu.patch
                r1301-0003-stereotracking-the-person-s-switch-times-copies-seat-and-problems.patch
                r1301-0004-stereotracking-the-desktop-s-table-a-record-per-controller-a-bluetooth-pad-and-the-clock-limit.patch
                r1301-0005-stereotracking-one-clock-bound-said-an-ended-panel-session-stops-names-as-arguments.patch
                r1301-0006-stereotracking-drop-a-pose-not-after-the-last-handed-over-figures-above-a-limit-cut.patch)
        ours=("${series[@]}")
        # krdp_controller_table links libSDL2 (Debian's sdl2-compat over SDL 3, the library plasma-desktop's Game
        # Controller page uses): its headers to build; libsdl2-2.0-0 comes as a Depends through ${shlibs:Depends}.
        control=('               libpam0g-dev,
|               libpam0g-dev,
               libsdl2-dev (>= 2.24),
')
        # LOCAL17 and LOCAL18 unchanged since +33 (the controller's name reaches %s through the details' "args" since +34);
        # the nine other languages carry the English sentence until they are translated
        catalogue_add=1
        catalogue_dir=catch-capability-lang-add-33
        catalogue_rules='--subject LOCAL16=LOCAL15|--subject LOCAL16=LOCAL15 --subject LOCAL17=LOCAL18'
        items=(
            'A phone that offers the menu keys on the pose channel (capability bit 1 with bit 0) is answered SELECT 3, and KRdp sends it MENU_KEY messages (type 7, as the flat-headset page pose-channel-menu-keys.md defines them); any other phone is answered as before, and no MENU_KEY is ever sent to it (row 1301).'
            'While such a session is live, the game controller connected to the computer works the phone'"'"'s on-screen menu: Start held with the pad'"'"'s up or down. The controller is not grabbed: the game still receives every button. One controller at a time; a controller that leaves with a key down cancels it (row 1301).'
            'Where Start, up and down are on a controller comes from the desktop'"'"'s controller table (SDL'"'"'s game controller database, the one the Game Controller page and games read), looked up by krdp_controller_table in KRdp'"'"'s libexec folder with a 10 s limit; SDL only answers from its database and never acts on the device. A controller the table does not know is read on the kernel'"'"'s codes (BTN_START with the pad keys or the hat); a table that cannot be read is told, never replaced (row 1301).'
            'The person'"'"'s switch: System Settings, Remote Desktop, Headset, "Work the headset'"'"'s menu from this computer'"'"'s controller", on by default; off, the phone'"'"'s offer is not chosen and no controller is opened; a change applies from the phone'"'"'s next connection and alone does not ask for the server'"'"'s restart (row 1301).'
            'A controller that cannot be read is told through the edition'"'"'s problems engine, one record per controller (LOCAL17 and LOCAL18; the nine other languages in English until translated), cleared when it is read or leaves, when the session ends with it gone, when a phone connects with the switch off and when the panel service starts (row 1301).'
            'A key change carries the kernel'"'"'s time of the change; a program'"'"'s copy of a pad (a uinput device, as Steam makes them) that presses within 1 s of a real pad is not followed and is said once per session; a Bluetooth pad (uhid) is a real pad; while another person'"'"'s session, or none, is in front on the seat the controllers are released, and read again when this session is (row 1301).'
            'Head tracking on a link whose round trip is 20 ms or more: a pose whose time is known within up to 50 ms is delivered with that uncertainty, where +32 stopped tracking above 10 ms; above 10 ms the journal says so once per session (STEREO_CLOCK) and nothing is told to the phone (row 1301, measured on two real phone links, 19 December 2026).'
            'The 50 ms is the one bound of the pose socket'"'"'s protocol, which both pose readers apply (Plasma Stereo VR Home and the OpenXR runtime'"'"'s RDP head target); +33 delivered times up to 100 ms, so between 50 and 100 ms KRdp said it tracked while both readers refused every pose. Above 50 ms the state is Unavailable with TimingUnavailable, and the journal says why once, with the figure, and once when the time is known within 50 ms again (row 1301, continuation 3).'
            'The end of the panel session reaches the phone as Stopped with no reason, and the pose readers are stopped the same way; before, every ordinary end was told as an error with PermissionDenied. A wrong peer or a revoked approval stays PermissionDenied (row 1301, continuation 3).'
            'A controller'"'"'s name reaches the problems engine inside the record'"'"'s details, never as a word of its command line, where a name beginning "--" was read as an option; bytes that are not UTF-8 become "?". A session'"'"'s first listing waits for running table lookups before it clears records, and a controller not read for a new reason has the old record cleared (row 1301, continuation 3).'
            'A pose whose time, mapped to this computer'"'"'s clock, is not after the last one handed over is dropped and counted: both pose readers take only a capture time after the last, and +34 handed over the poses mapped back when the phone'"'"'s clock estimate changed (7 of 7175 on a link jittered 2 to 40 ms each way). Tracking goes on and the phone is told nothing; the journal says the first drop of a session and, at its end, how many were dropped (STEREO_CLOCK) (row 1301, continuation 4).'
            'A journal line that says a time is above a limit gives as many decimals as it takes to be above it: 50.000001 ms was printed as 50.0 ms, more than the 50 ms (row 1301, continuation 4).'
            'New build dependency libsdl2-dev; libsdl2-2.0-0 becomes a dependency through the helper. Controllers and seats are followed through libsystemd, already a dependency (row 1301).'
            'Menu keys by Daniel Campos Ramos on KRdp by Arjen Hiemstra, Aleix Pol Gonzalez and KDE contributors; the controller table is SDL'"'"'s (Sam Lantinga and SDL contributors), through sdl2-compat.'
        )
        ;;
    krdp:36)
        dsc="$base/krdp_6.7.4-1+stereo3d35.dsc"
        sha=b9f3ad41d232e4724441bdf4d114df28ed843c65395c1192bbd9259eba1872d6
        version=6.7.4-1+stereo3d36
        series=(r1323-0001-po-six-texts-of-the-headset-in-nine-languages.patch)
        ours=("${series[@]}")
        control=()
        # LOCAL17 and LOCAL18, in English in the base's nine other languages, get their translations; debian/rules is unchanged
        catalogue_set_dir=catch-capability-lang-set-36
        items=(
            'The six texts that +stereo3d35 had in English only are in German, Spanish, French, Japanese, Korean, Polish, Brazilian Portuguese and both Chinese: the settings page'"'"'s group "Headset", its switch "Work the headset'"'"'s menu from this computer'"'"'s controller" and the switch'"'"'s explanation, the journal line of a secure headset connection that ended before it was set up, and the two texts of a controller that could not work the headset'"'"'s menu (LOCAL17 and LOCAL18). No code changed (row 1323).'
        )
        ;;
    krdp:37)
        dsc="$base/krdp_6.7.4-1+stereo3d36.dsc"
        sha=7c8a5071531014aa80af077f58e3a942c3549e39c67bb6383bbf4c3f137dc5ec
        version=6.7.4-1+stereo3d37
        series=(Describe-paired-panel-discovery.patch Test-late-clock-replies.patch Resume-after-late-clock-replies.patch)
        ours=("${series[@]}")
        control=()
        items=(
            'Pause head tracking on a late clock reply and measure the clock again in the same session before delivering fresh poses.'
            'Describe how panel discovery checks the KDE Connect pairing.'
        )
        ;;
    krdp:38 | krdp:39 | krdp:40 | krdp:41 | krdp:42)
        dsc="$base/krdp_6.7.4-1+stereo3d36.dsc"
        sha=7c8a5071531014aa80af077f58e3a942c3549e39c67bb6383bbf4c3f137dc5ec
        version=6.7.4-1+stereo3d$NEXT
        series=(Describe-paired-panel-discovery.patch Test-late-clock-replies.patch Resume-after-late-clock-replies.patch Describe-automatic-Direct-Wi-Fi-discovery.patch)
        ours=("${series[@]}")
        control=()
        items=(
            'Pause head tracking on a late clock reply and measure the clock again in the same session before delivering fresh poses.'
            'Describe how panel discovery checks the KDE Connect pairing.'
            'Explain that the computer finds the paired phone automatically after Direct Wi-Fi connects.'
        )
        ;;
    *) exit 2 ;;
esac
printf '%s  %s\n' "$sha" "$dsc" | sha256sum --strict --check
work=$(mktemp -d "${TMPDIR:-/tmp}/headset-stream-1034.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
# the order of the tested trees' commits (KRdp branch order1034-krdp-successor, KPipeWire order1034-frame-pacing)
if [[ $SOURCE == krdp && ( ${NEXT:-} == 39 || ${NEXT:-} == 40 || ${NEXT:-} == 41 || ${NEXT:-} == 42 ) ]]; then
    # The published source embeds older copies of the stream patches.
    # Preserve its series order when refreshing the comments from this recipe.
    while IFS= read -r patch; do
        if [[ -f "$here/krdp/$patch" ]]; then
            cp "$here/krdp/$patch" "$overlay/patches/"
        fi
    done < "$work/base/debian/patches/series"
    items+=('Refresh the headset stream patches with the current source comments.')
fi
if [[ $SOURCE == krdp && ( ${NEXT:-} == 40 || ${NEXT:-} == 41 || ${NEXT:-} == 42 ) ]]; then
    series+=(Translate-Direct-Wi-Fi-entry.patch)
    ours+=(Translate-Direct-Wi-Fi-entry.patch)
    items+=('Translate the Direct Wi-Fi launcher and window in nine languages, including Spanish.')
    for lang in de es fr ja ko pl pt_BR zh_CN zh_TW; do
        catalogue="direct-wifi-translations/$lang/krdp-direct-wifi.po"
        install -Dm644 "$here/krdp/$catalogue" "$overlay/$catalogue"
        printf 'debian/%s\n' "$catalogue" >> "$overlay/sparky-provenance-files"
    done
fi
if [[ $SOURCE == krdp && ( ${NEXT:-} == 41 || ${NEXT:-} == 42 ) ]]; then
    series+=(Review-Direct-Wi-Fi-text.patch)
    ours+=(Review-Direct-Wi-Fi-text.patch)
    items+=('Match Direct Wi-Fi names to the phone controls and clarify how to reconnect.')
fi
if [[ $SOURCE == krdp && ${NEXT:-} == 42 ]]; then
    series+=(Read-the-login-password-from-standard-input.patch)
    ours+=(Read-the-login-password-from-standard-input.patch)
    items+=('New option --password-stdin: a program that starts the server writes the password to its standard input, where no other user of the computer can read it. --password stays.')
fi
for patch in "${series[@]}"; do
    grep -qx "$patch" "$work/base/debian/patches/series" && { echo "the base already carries $patch" >&2; exit 1; }
    cp "$here/$SOURCE/$patch" "$overlay/patches/"
    printf '%s\n' "$patch" >> "$overlay/patches/series"
done
for patch in "${ours[@]}"; do
    printf 'debian/patches/%s\n' "$patch" >> "$overlay/sparky-provenance-files"
done
if (( ${#control[@]} )); then
    cp "$work/base/debian/control" "$overlay/control"
    for change in "${control[@]}"; do
        before=${change%%|*} after=${change#*|}
        python3 - "$overlay/control" "$before" "$after" <<'PY'
import sys
path, before, after = sys.argv[1:]
text = open(path).read()
if text.count(before) != 1:
    sys.exit(f'debian/control has not exactly one {before!r}')
open(path, 'w').write(text.replace(before, after))
PY
    done
fi
if [[ ${catalogue_add:-0} = 1 ]]; then
    mkdir -p "$overlay/catch-capability-lang"
    for lang in "$here/$SOURCE/${catalogue_dir:-catch-capability-lang-add}"/*; do
        cat "$work/base/debian/catch-capability-lang/${lang##*/}" "$lang" > "$overlay/catch-capability-lang/${lang##*/}"
    done
    cp "$work/base/debian/rules" "$overlay/rules"
    python3 - "$overlay/rules" "${catalogue_rules:---subject LOCAL1=LOCAL2|--subject LOCAL1=LOCAL2 --subject LOCAL3=LOCAL4,LOCAL5}" <<'PY'
import sys
path, change = sys.argv[1:]
before, after = (part + '\n' for part in change.split('|'))
text = open(path).read()
if text.count(before) != 1:
    sys.exit(f'debian/rules has not exactly one catalogue line ending in {before!r}')
open(path, 'w').write(text.replace(before, after))
PY
fi
if [[ -n ${catalogue_set_dir:-} ]]; then
    # each LOCALn= line of the folder's files takes the place of the base's line of that name, which must be there once
    mkdir -p "$overlay/catch-capability-lang"
    for lang in "$here/$SOURCE/$catalogue_set_dir"/*; do
        python3 - "$work/base/debian/catch-capability-lang/${lang##*/}" "$lang" "$overlay/catch-capability-lang/${lang##*/}" <<'PY'
import sys
base, new, out = sys.argv[1:]
lines = open(base, encoding='utf-8').read().splitlines(keepends=True)
for line in open(new, encoding='utf-8'):
    key = line.partition('=')[0] + '='
    at = [i for i, old in enumerate(lines) if old.startswith(key)]
    if len(at) != 1 or not key.startswith('LOCAL') or not line.endswith('\n'):
        sys.exit(f'{base}: {key} is there {len(at)} times')
    lines[at[0]] = line
open(out, 'w', encoding='utf-8').write(''.join(lines))
PY
    done
fi
for entry in "${symbols[@]+"${symbols[@]}"}"; do
    package=${entry%%|*} line=${entry#*|}
    [[ -f $overlay/$package.symbols ]] || cp "$work/base/debian/$package.symbols" "$overlay/$package.symbols"
    grep -qxF -- "$line" "$overlay/$package.symbols" && { echo "$package.symbols already has $line" >&2; exit 1; }
    printf '%s\n' "$line" >> "$overlay/$package.symbols"
done
for entry in "${install[@]+"${install[@]}"}"; do
    package=${entry%%|*} line=${entry#*|}
    [[ -f $overlay/$package.install ]] || cp "$work/base/debian/$package.install" "$overlay/$package.install"
    grep -qxF -- "$line" "$overlay/$package.install" && { echo "$package.install already has $line" >&2; exit 1; }
    printf '%s\n' "$line" >> "$overlay/$package.install"
done
item_args=()
for item in "${items[@]}"; do item_args+=(--item "$item"); done
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next "$version" "${item_args[@]}" \
    --overlay "$overlay" --source-date-epoch "${SOURCE_DATE_EPOCH:?Build clock is required}" \
    --work "$work" "$dsc" "$out"
for archive in "$base/${SOURCE}"_6.7.4.orig.tar.xz "$base/${SOURCE}"_6.7.4.orig.tar.xz.asc; do
    if [[ -f $archive && ! -f $out/${archive##*/} ]]; then
        cp "$archive" "$out/"
    fi
done
