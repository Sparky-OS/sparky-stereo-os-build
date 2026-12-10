#!/bin/bash
# Row 681: "Mount this folder..." in one language, as a person meets it: Dolphin started in the person's session with
# LANGUAGE set, on the server's shares; a right-click on the share "docs" (the menu captured), the action (the dialog
# captured), then Escape. Crops land in OUT as menu-LOCALE.png and dialog-LOCALE.png.
#   lang-row.sh LOCALE OUT     (en_US, pl_PL, pt_BR, fr_FR, de_DE, es_ES, ja_JP, ko_KR, zh_CN, zh_TW)
set -u
K=$(cd "$(dirname "$0")" && pwd); : "${SCRATCH:?}"
Q="python3 -I $K/qmp.py $SCRATCH/q/qmp.sock"
l=${1:?locale}; out=${2:?out}; lang=${l%%_*}; case $l in pt_BR|zh_CN|zh_TW) lang=$l ;; esac
mkdir -p "$out"
"$K/gcmd.sh" "lang-$l" 30 <<CMD >/dev/null
. /kit/guest/lib.sh
for p in \$(pgrep -u person -x dolphin); do kill \$p; done; sleep 1
P rm -f /home/person/.local/share/dolphin/dolphinstaterc /home/person/.config/dolphinrc
S --setenv=LANGUAGE=$lang --setenv=LANG=$l.UTF-8 --setenv=LC_ALL=$l.UTF-8 dolphin smb://fileserver/
CMD
sleep 7
$Q rclick 460 250; sleep 1.5
$Q shot "/q/lang-menu-$l.png"
# the action is the entry just above "Properties"; its place is found on the capture by the script below
y=$(python3 -I - "$SCRATCH/q/lang-menu-$l.png" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('RGB')
# the menu's separator lines and its bottom border: rows inside the menu where most pixels are that grey; the action
# sits between the two separators above the bottom border (Delete | action | Properties)
x0, x1 = 470, 700
seps = []
for y in range(260, 760):
    row = [im.getpixel((x, y)) for x in range(x0, x1, 5)]
    grey = sum(1 for p in row if 190 <= p[0] <= 210 and abs(p[0] - p[1]) < 6 and abs(p[1] - p[2]) < 6)
    if grey > len(row) * 0.8:
        if not seps or y - seps[-1] > 3:
            seps.append(y)
print((seps[-3] + seps[-2]) // 2 if len(seps) >= 3 else 0)
PY
)
python3 -I - "$SCRATCH/q/lang-menu-$l.png" "$out/menu-$l.png" <<'PY'
import sys
from PIL import Image
Image.open(sys.argv[1]).convert('RGB').crop((400, 200, 900, 680)).save(sys.argv[2])
PY
if [ "${y:-0}" -gt 0 ]; then
	$Q click 560 "$y"; sleep 2.5
	$Q shot "/q/lang-dialog-$l.png"
	python3 -I - "$SCRATCH/q/lang-dialog-$l.png" "$out/dialog-$l.png" <<'PY'
import sys
from PIL import Image
Image.open(sys.argv[1]).convert('RGB').crop((300, 250, 980, 510)).save(sys.argv[2])
PY
	$Q keys esc
fi
echo "$l menu y=$y"
