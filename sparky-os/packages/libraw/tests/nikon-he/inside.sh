#!/bin/bash
# Sparky Stereo OS, libraw (queue row 642): the container side of run.sh. /old Debian's debs, /new the edition's, /files the
# raw files, /out the results (rows.tsv and one log and TIFF per file and build).
set -u
grep -q '^Max core file size *1 ' /proc/self/limits || { echo "start the container with --ulimit core=1" >&2; exit 2; }
tiff_size() { # the width and height of a TIFF's first picture, or none
	[ -s "$1" ] || { echo none; return; }
	python3 - "$1" <<'PY'
import struct, sys
d = open(sys.argv[1], 'rb').read()
e = '<' if d[:2] == b'II' else '>'
off = struct.unpack(e + 'I', d[4:8])[0]
n = struct.unpack(e + 'H', d[off:off + 2])[0]
dims = {}
for k in range(n):
    tag, typ, cnt = struct.unpack(e + 'HHI', d[off + 2 + 12 * k:off + 10 + 12 * k])
    raw = d[off + 10 + 12 * k:off + 14 + 12 * k]
    val = struct.unpack(e + ('H' if typ == 3 else 'I'), raw[:2] if typ == 3 else raw)[0]
    if tag in (256, 257):
        dims[tag] = val
print(f"{dims.get(256)}x{dims.get(257)}")
PY
}
row() { # row LABEL
	for f in /files/*; do
		name=$(basename "$f")
		t0=$(date +%s%N)
		dcraw_emu -h -T -4 -Z "/out/$1-$name.tiff" "$f" > "/out/$1-$name.log" 2>&1
		rc=$?
		ms=$(( ($(date +%s%N) - t0) / 1000000 ))
		ident=$(raw-identify "$f" 2>&1 | head -1)
		printf '%s\t%s\t%s\t%s\t%s.%03d\t%s\n' "$1" "$name" "$rc" "$(tiff_size "/out/$1-$name.tiff")" $((ms / 1000)) $((ms % 1000)) "$ident" | tee -a /out/rows.tsv
	done
}
: > /out/rows.tsv
dpkg -i /old/libraw25_*.deb /old/libraw-bin_*.deb > /out/install-debian.log 2>&1 || { echo "Debian's libraw-bin did not install" >&2; exit 3; }
echo "== $(dpkg-query -W -f '${Package} ${Version}' libraw-bin)"
row debian
dpkg -i /new/libraw27_*.deb /new/libraw-bin_*.deb > /out/install-edition.log 2>&1 || { echo "the edition's libraw-bin did not install" >&2; exit 3; }
echo "== $(dpkg-query -W -f '${Package} ${Version}' libraw-bin)"
row edition
chown -R "$(stat -c %u:%g /out)" /out
