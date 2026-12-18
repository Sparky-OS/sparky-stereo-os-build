# Test a native headset lease with a moving picture

Run each case in a fresh disposable Linux container with only loopback, a private bus and a tmpfs on /tmp.
The test checks the installed KRdp discovery client and panel service together.
It uses the [Flat Headset rig](https://github.com/Sparky-OS/flat-headset/tree/58a666308458ece60bd0540616abe99e38f58eed/ios/Tests/Rig) as a Linux receiver.
It cannot verify an Android decoder or a physical link.

## Build the receiver

Mount this directory at /scripts and flat-headset/ios at /ios, both read only.
Mount an empty writable directory at /out.
Use the edition's rig image with a C++17 compiler, pkg-config, Qt 6 OpenGL, Debian FreeRDP 3.34.1, FFmpeg and OpenSSL development files.
Run `bash /scripts/receiver.sh` as an ordinary user.
Only the temporary copy takes a certificate pin directly, requests LAN and AVC420 and omits the Apple decoder permission hooks missing from Debian's headers.

## Run one case

Mount this directory at /scripts, the receiver output at /fixtures and flat-headset/ios/Tests/Rig at /rig, all read only.
The image needs KWin, KPipeWire, PipeWire, WirePlumber, KRdp, Python 3, OpenSSL, ip, setpriv, qdbus6, dbus-run-session and an account for UID 1000.
Copy kwin_wayland to /opt/kwin_wayland without file capabilities in the image.
Use `--network none --cap-add NET_ADMIN --tmpfs /tmp:rw,exec,mode=1777 --ulimit core=1` and a 60 second outer timeout.
The root setup gives the private loopback interface a documentation address for the direct description request.
It checks there is only lo and drops privileges and capabilities before the test.
Adjust the render group in ns.sh for the device.

Choose LINK=ssdp or LINK=usb.
Both use one named description URL without multicast.
Choose GPU=amd with the Renoir render node, GPU=both with that node and NVIDIA CDI, or GPU=nvidia with RTX 3060 CDI alone.
For AMD set FH_RIG_RENDER_NODE to the render node.
For both set __EGL_VENDOR_LIBRARY_FILENAMES to the Mesa EGL vendor JSON inside the image too.
Run the following command inside the container.

```sh
bash /scripts/ns.sh timeout --foreground -k 2 48 dbus-run-session -- bash /scripts/lease.sh
```

The panel generates two short lived certificates and a disposable KDE Connect trust entry.
It checks the computer certificate, sends a 2340 by 1080 split panel and accepts its NLA grant over TLS.
A pass needs the requested compositor and encoder, an AVC420 surface and matching frame numbers across the eyes through the six second session.
The debug logs stay on tmpfs and the script prints selected lines.
Set WRONG_PIN=1 to require certificate rejection before sign-in.
Set DELAY_MS=20 for a separate run with the rig's relay adding 20 ms in each direction to RDP.

## Reconnect a Fit replica

Set REPLICA_SOURCE=1170x1080 for the control, then REPLICA_SOURCE=1560x1440 for the regression test in a fresh container.
The test creates two synthetic output records before starting KWin and saves just their replication relationship.
Neither record supplies a saved mode.
The panel identity must come from the same certificate as the later grant.

The first desktop matches the requested 2340 by 1080 transmission bound.
The second is 3120 by 1440, which fits the same bound with a factor of three quarters.
Both sessions must keep the replica, start capture and show matching frame numbers in the two eyes.
If the test stops at the screencast check, compare the reported desktop size with the request and the Wayland failed event in the selected server log.

Use REPLICA_SOURCE=1920x1080 for a wider desktop.
Expect a 3840 by 1080 pair and a 2340 by 658 stream fitted on the 2340 by 1080 panel.
The rig draws a square on a light background and reads it back in each eye after AVC420 decoding.
Each half must be filled across its width with 211 black pixels above and below.
The 360 pixel square must measure within one pixel of 219.375 in both directions.
An eye only 713 pixels wide means the initial mirror scale was applied before the stream fit.
