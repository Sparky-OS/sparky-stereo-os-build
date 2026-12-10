#!/bin/bash
# Row 681: "Mount this folder..." in one language, as a person meets it: Dolphin started in the person's session with
# LANGUAGE set; on the Samba server's shares a right-click on "public" (the menu captured) and the action (the dialog with
# its two routes captured); then on a fish folder the action again (its notice captured). Captures land in OUT as
# menu-LOCALE.png, dialog-LOCALE.png and fish-LOCALE.png.
#   lang-row.sh LOCALE OUT     (en_US, pl_PL, pt_BR, fr_FR, de_DE, es_ES, ja_JP, ko_KR, zh_CN, zh_TW)
set -u
K=$(cd "$(dirname "$0")" && pwd); : "${SCRATCH:?}"
Q="python3 -I $K/qmp.py $SCRATCH/q/qmp.sock"
l=${1:?locale}; out=${2:?out}; lang=${l%%_*}; case $l in pt_BR|zh_CN|zh_TW) lang=$l ;; esac
mkdir -p "$out"
{
	printf 'l=%q lang=%q\n' "$l" "$lang"
	cat <<'CMD'
. /kit/guest/lib.sh
for p in $(pgrep -u person -x dolphin); do kill "$p"; done; sleep 1
P rm -f /home/person/.local/share/dolphin/dolphinstaterc /home/person/.config/dolphinrc
S --setenv=LANGUAGE="$lang" --setenv=LANG="$l.UTF-8" --setenv=LC_ALL="$l.UTF-8" dolphin smb://fileserver/
CMD
} | "$K/gcmd.sh" "lang-$l" 30 >/dev/null
sleep 7
# the action is the entry between the last two separators above the menu's bottom border (Delete | action | Properties),
# found on the capture: rows inside the menu where most pixels are the separators' grey
action_y() { # CAPTURE X0 X1
	python3 -I - "$1" "$2" "$3" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('RGB')
x0, x1 = int(sys.argv[2]), int(sys.argv[3])
seps = []
for y in range(240, 780):
    row = [im.getpixel((x, y)) for x in range(x0, x1, 5)]
    grey = sum(1 for p in row if 190 <= p[0] <= 210 and abs(p[0] - p[1]) < 6 and abs(p[1] - p[2]) < 6)
    if grey > len(row) * 0.8:
        if not seps or y - seps[-1] > 3:
            seps.append(y)
print((seps[-3] + seps[-2]) // 2 if len(seps) >= 3 else 0)
PY
}
crop() { # CAPTURE OUT X0 Y0 X1 Y1
	python3 -I - "$@" <<'PY'
import sys
from PIL import Image
a = sys.argv
Image.open(a[1]).convert('RGB').crop((int(a[3]), int(a[4]), int(a[5]), int(a[6]))).save(a[2])
PY
}
$Q rclick 566 245; sleep 1.5
$Q shot "/q/lang-menu-$l.png"
y=$(action_y "$SCRATCH/q/lang-menu-$l.png" 576 806)
crop "$SCRATCH/q/lang-menu-$l.png" "$out/menu-$l.png" 500 200 1000 680
if [ "${y:-0}" -gt 0 ]; then
	$Q click 666 "$y"; sleep 2.5
	$Q shot "/q/lang-dialog-$l.png"
	crop "$SCRATCH/q/lang-dialog-$l.png" "$out/dialog-$l.png" 280 150 1000 640
	$Q keys esc; sleep 1
fi
# a fish folder: the same action says why it cannot be mounted
$Q keys ctrl l; $Q type fish://fileserver/srv; $Q keys ret; sleep 4
$Q rclick 778 245; sleep 1.5
$Q shot "/q/lang-fishmenu-$l.png"
fy=$(action_y "$SCRATCH/q/lang-fishmenu-$l.png" 790 1020)
if [ "${fy:-0}" -gt 0 ]; then
	$Q click 870 "$fy"; sleep 2.5
	$Q shot "/q/lang-fish-$l.png"
	crop "$SCRATCH/q/lang-fish-$l.png" "$out/fish-$l.png" 250 200 1030 600
	$Q keys ret
fi
echo "$l menu y=$y fish y=$fy"
