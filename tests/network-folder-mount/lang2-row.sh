#!/bin/bash
# Row 681, continuation 2: the two new sentences in one language, on screen. The session's own language is set in the
# person's user manager (the launcher runs there) and Dolphin's; then (1) "Mount this folder…" on the NFS export with
# the helper's records' folder full: the administrator's password typed, the dialog says the mount was undone; (2) a
# file saved into Samba's read-only open share: the notification says it is not sent. Captures in OUT.
# The records' folder must already be the full 4 KiB tmpfs (record-row.sh's way); lang2-row.sh does not make it.
#   lang2-row.sh LOCALE OUT
set -u
K=$(cd "$(dirname "$0")" && pwd); : "${SCRATCH:?}"
Q="python3 -I $K/qmp.py ${RUN:-$SCRATCH}/q/qmp.sock"
l=${1:?locale}; out=${2:?out}; lang=${l%%_*}; case $l in pt_BR|zh_CN|zh_TW) lang=$l ;; esac
mkdir -p "$out"
{
	printf 'l=%q lang=%q\n' "$l" "$lang"
	cat <<'CMD'
. /kit/guest/lib.sh
systemctl --user -M person@ set-environment LANGUAGE="$lang" LANG="$l.UTF-8"
for p in $(pgrep -u person -x dolphin); do kill "$p"; done; sleep 1
P rm -f /home/person/.local/share/dolphin/dolphinstaterc
rmdir /home/person/Network/shared 2>/dev/null
S --setenv=LANGUAGE="$lang" --setenv=LANG="$l.UTF-8" --setenv=LC_ALL="$l.UTF-8" dolphin nfs://fileserver/srv/nfs
CMD
} | "$K/gcmd.sh" "lang2-$l" 30 >/dev/null
sleep 7
$Q rclick 460 245; sleep 1.5
$Q shot "/q/l2-menu-$l.png"
y=$(python3 -I - "${RUN:-$SCRATCH}/q/l2-menu-$l.png" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('RGB')
seps = []
for y in range(240, 780):
    row = [im.getpixel((x, y)) for x in range(470, 700, 5)]
    grey = sum(1 for p in row if 190 <= p[0] <= 210 and abs(p[0] - p[1]) < 6 and abs(p[1] - p[2]) < 6)
    if grey > len(row) * 0.8 and (not seps or y - seps[-1] > 3):
        seps.append(y)
print((seps[-3] + seps[-2]) // 2 if len(seps) >= 3 else 0)
PY
)
[ "${y:-0}" -gt 0 ] || { echo "$l: the action was not found"; exit 1; }
$Q click 560 "$y"; sleep 4
$Q keys ret; sleep 5
$Q typefile "$SCRATCH/secrets/person"; $Q keys ret; sleep 8
$Q shot "/q/l2-record-$l.png"
python3 -I - "${RUN:-$SCRATCH}/q/l2-record-$l.png" "$out/record-$l.png" <<'PY'
import sys
from PIL import Image
Image.open(sys.argv[1]).convert('RGB').crop((280, 150, 1000, 640)).save(sys.argv[2])
PY
$Q keys esc
"$K/gcmd.sh" "lang2-save-$l" 120 <<'CMD' >/dev/null
bash /kit/guest/kind-row.sh public smb://fileserver/public /home/person/Network/public /srv/samba/public
CMD
sleep 1
$Q shot "/q/l2-refused-$l.png"
python3 -I - "${RUN:-$SCRATCH}/q/l2-refused-$l.png" "$out/refused-$l.png" <<'PY'
import sys
from PIL import Image
Image.open(sys.argv[1]).convert('RGB').crop((900, 530, 1260, 705)).save(sys.argv[2])
PY
echo "$l done (menu y=$y)"
