#!/bin/bash
# Row 1016: the hotspot settings in one language, as a person opens them: System Settings' network page started in the
# person's session with LANGUAGE set, the Configuration button, the dialog scrolled to the hotspot's rows; the capture
# is cropped to the dialog (the guest's hotspot password is the kit's public test string, so nothing secret is kept).
# usage: plasma-lang.sh LOCALE (en_US, pl_PL, pt_BR, fr_FR, de_DE, es_ES, ja_JP, ko_KR, zh_CN, zh_TW)
set -u
S=/var/lib/sparky-lanes/hotspot-links-the-phone-1016; L=/K3D/partners/queue/hotspot-links-the-phone-1016
Q="python3 -I $L/tools/qmp.py $S/plasma-q/qmp.sock"
l=${1:?locale}; lang=${l%%_*}; case $l in pt_BR|zh_CN|zh_TW) lang=$l ;; esac
$L/tools/gcmd.sh "lang-$l" 20 <<CMD >/dev/null
pkill -u person -x systemsettings; sleep 1
systemd-run --user -M person@ --collect --setenv=LANGUAGE=$lang --setenv=LANG=$l.UTF-8 --setenv=LC_ALL=$l.UTF-8 systemsettings kcm_networkmanagement
CMD
sleep 9
$Q click 472 625; sleep 4
$Q wheel 630 450 6; sleep 1
$Q shot "/q/lang-$l.png"
python3 -I - "$S/plasma-q/lang-$l.png" "$S/plasma-q/dialog-$l.png" <<'PY'
import sys
from PIL import Image
Image.open(sys.argv[1]).convert('RGB').crop((415, 165, 866, 592)).save(sys.argv[2])
PY
$Q keys esc; sleep 1
echo "dialog-$l.png"
