#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Bounded emulator NAT fixture; discovers only this container's KRdp listeners."""
import subprocess,time,re,sys
duration=int(sys.argv[1]) if len(sys.argv)>1 else 120
assert 1 <= duration <= 1800
forwarded=set();end=time.monotonic()+duration
while time.monotonic()<end:
 for line in subprocess.check_output(['ss','-Hlntp'],text=True).splitlines():
  if '"krdpserver"' not in line:continue
  port=int(line.split()[3].rsplit(':',1)[1])
  if port in forwarded:continue
  subprocess.run(['/sdk/platform-tools/adb','-s','emulator-5580','reverse',f'tcp:{port}',f'tcp:{port}'],check=True)
  forwarded.add(port);print('Forwarded KRdp listener',port,flush=True)
 time.sleep(.02)
print('Fixture ended',flush=True)
