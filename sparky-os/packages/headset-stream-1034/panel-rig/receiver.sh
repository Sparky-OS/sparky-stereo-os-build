#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
export HOME=/tmp
cd /out
# Adapt only a disposable copy of the Linux test receiver. The service supplied a pin,
# LAN and AVC420 model the Android grant, and Debian lacks the VideoToolbox permission hooks.
test ! -e /tmp/test
cp -r /ios /tmp/test
cd /tmp/test
sed -i 's/certificatePin(slurp(a\["certificate"\]))/slurp(a["certificate"])/' Tests/Rig/RigSession.cpp
sed -i '/^    for(auto key:{FreeRDP_NetworkAutoDetect/c\    setBool(FreeRDP_NetworkAutoDetect,TRUE);setBool(FreeRDP_SupportHeartbeatPdu,TRUE);if(!freerdp_set_connection_type(s,CONNECTION_TYPE_LAN))throw std::runtime_error("LAN policy");' Session/RdpSession.cpp
sed -i 's/FreeRDP_GfxH264,FreeRDP_GfxAVC444,FreeRDP_SoftwareGdi/FreeRDP_GfxH264,FreeRDP_SoftwareGdi/;s/FreeRDP_IgnoreCertificate,FreeRDP_AutoAcceptCertificate/FreeRDP_GfxAVC444,FreeRDP_GfxAVC444v2,FreeRDP_IgnoreCertificate,FreeRDP_AutoAcceptCertificate/' Session/RdpSession.cpp
sed -i '/static BOOL softwarePermission(/,/^    }/d;/gdi->h264SoftwarePermission/d' Session/RdpSession.cpp
grep -Fq '"certificateFingerprint",slurp(a["certificate"])' Tests/Rig/RigSession.cpp
grep -Fq CONNECTION_TYPE_LAN Session/RdpSession.cpp
grep -Fq FreeRDP_GfxAVC444v2,FreeRDP_IgnoreCertificate Session/RdpSession.cpp
g++ -O2 Tests/Rig/fixture/Fixture.cpp -o /out/rig-picture $(pkg-config --libs --cflags Qt6OpenGL Qt6Gui)
g++ -O2 -std=c++17 -DFH_HEVC_SOFTWARE_FOR_TESTS Tests/Rig/RigSession.cpp Session/*.cpp Pairing/Pairing.cpp $(pkg-config --cflags --libs freerdp-client3 freerdp3 winpr3 libavcodec libavutil libswscale openssl) -pthread -o /out/rig-session
