#!/bin/bash
# test-compare-builds.sh [TOOL] [OUT]: what compare-builds.py says of small libraries, each a pair of builds, in 64 and 32 bits: the same;
# two function pointers exchanged in a table; two calls exchanged; one variable read in place of another; a library whose imports
# carry the version in their names (names); the same with one instruction made to read the slot beside its own; 32-bit code that
# reads through a register nobody can follow (NOT PROVED); a program header changed and nothing else (headers); both
# architectures in one folder, one of them changed. Needs gcc and python3: nothing links the C library. Runs only in a
# container. Exit 0 when each pair gets its expected exit status and class.
# Created by Daniel Ramos (Capitain Jack) 2026/12/29. Copyright 2026 under the GNU GPL3 License.
[ -e /.dockerenv ] || { echo "refused: runs only inside its container" >&2; exit 9; }
set -u; tool=${1:-$(dirname "$(readlink -f "$0")")/compare-builds.py} out=${2:-$(mktemp -d)}; mkdir -p "$out"; cd "$(mktemp -d)"
FLAGS='-O2 -shared -fPIC -nostdlib -Wl,--hash-style=gnu,--build-id=sha1'
pack() { # DIR ARCH FILE VERSION
  mkdir -p t/DEBIAN t/usr/lib "$1"; cp "$3" t/usr/lib/libt.so
  printf 'Package: libt\nVersion: %s\nArchitecture: %s\nMaintainer: none\nDescription: t\n' "$4" "$2" > t/DEBIAN/control
  dpkg-deb -b t "$1/libt_$4_$2.deb" > /dev/null; rm -r t; }
judge() { # NAME EXPECTED-EXIT CLASS ARCH OLD.so NEW.so: the library has to be of that class
  pack "o/$1" "$4" "$5" 1-2+stereo3d1; pack "n/$1" "$4" "$6" 1-2+stereo3d2; verdict "$1" "$2" "$3"; }
verdict() { # NAME EXPECTED-EXIT CLASS
  local rc r=ok found; python3 -I "$tool" "o/$1" "n/$1" "$out/$1.txt" > "$out/$1.out" 2>&1; rc=$?
  found=$(grep -P '\tusr/lib/libt.so' "$out/$1.out" | cut -c1-260 | head -2 | tr '\n\t' '; ')
  # an equal file has no line of its own
  if [ "$3" = equal ]; then [ -z "$found" ]; else grep -qP "\t$3\tusr/lib/libt.so" "$out/$1.out"; fi && [ $rc = "$2" ] || { r=WRONG; bad=1; }
  echo "$r $1: exit $rc and ${found:-equal}, expected $2 and $3"; grep ^ALL "$out/$1.out"; }
pair() { # NAME EXPECTED-EXIT CLASS ARCH CFLAGS OLD.c NEW.c
  cp "$6" t.c && gcc $FLAGS -s $5 -o old.so t.c && cp "$7" t.c && gcc $FLAGS -s $5 -o new.so t.c || { echo "FAIL $1: does not compile"; bad=1; return; }
  judge "$1" "$2" "$3" "$4" old.so new.so; }
bad=0
cat > a.c <<'C'
int alpha(int x) { return x * 3 + 1; }
int bravo(int x) { return x * 5 + 2; }
extern int say(int); extern int shout(int);
int (*const table[4])(int) = {alpha, bravo, alpha, alpha};
int go(int i, int x) { return table[i & 3](x) + say(x); }
int more(int x) { return shout(x) * 2; }
C
sed 's/{alpha, bravo, alpha, alpha}/{bravo, alpha, alpha, alpha}/' a.c > swapped.c
sed 's/say(x)/tmp(x)/;s/shout(x)/say(x)/;s/tmp(x)/shout(x)/' a.c > other-call.c
# one variable read in place of another, both through the table: the only difference is which slot the code names
cat > v.c <<'C'
extern int one, two; int one = 1, two = 2;
int first(void) { return one; }
int both(void) { return one * 7 + two; }
C
sed 's/int first(void) { return one; }/int first(void) { return two; }/' v.c > w.c
for m in '' -m32; do a=amd64; [ -n "$m" ] && a=i386
  pair same$m 0 equal $a "$m" a.c a.c; pair swapped$m 1 DIFFERS $a "$m" a.c swapped.c
  pair other-call$m 1 DIFFERS $a "$m" a.c other-call.c; pair other-variable$m 1 DIFFERS $a "$m" v.c w.c
done

# a library that names its symbols after the package version, as Debian names Mesa's libgallium, and one that uses it
fs='amber birch cedar dogwood elder fig grape hazel iris jade'
for f in $fs; do echo "int $f(int x) { return x + ${#f}; }"; done > dep.c
{ for f in $fs; do echo "extern int $f(int);"; done
  echo 'int sum(int x) { return 0'; for f in $fs; do echo "+ $f(x)"; done; echo '; }'; } > sum.c
{ cat sum.c; echo 'typedef int (*fn)(int); fn pick(int i) { switch (i) {'; i=0; for f in $fs; do echo "case $((i++)): return $f;"; done; echo 'default: return 0; } }'
} > user.c
# (in 32 bits the cases of pick()'s switch are reached by no direct jump, so only sum.c is proved there)
# loads through a register that comes from memory: the same bytes in both builds, and slots of the table only if a caller passed it
{ cat user.c; echo '__asm__(".globl lost\n.type lost,@function\nlost:\nmovl 4(%esp),%edx\n"'
  for i in $(seq 1 14); do echo "\"movl -$((i * 4))(%edx),%eax\\n\""; done; echo '"ret\n");'; } > lost.c
versioned() { # OUT VERSION CFLAGS USER.c
  gcc $FLAGS -fno-plt $3 -Wl,-soname,"libdep-$2.so" -Wl,--default-symver -o libdep.so dep.c && gcc $FLAGS -fno-plt -s $3 -o "$1" "$4" ./libdep.so; }
cat > plant.py <<'P'
# plant.py IN OUT: the first instruction that uses a slot of the table uses the one beside it
import re, struct, subprocess, sys
p = sys.argv[1]; b = bytearray(open(p, 'rb').read()); w = 8 if b[4] == 2 else 4
run = lambda *a: subprocess.run(a, capture_output=True, text=True).stdout
s = {m[1]: [int(x, 16) for x in m.groups()[1:]]
     for m in re.finditer(r'\]\s+(\S+)\s+\S+\s+([0-9a-f]+)\s+([0-9a-f]+)\s+([0-9a-f]+)', run('readelf', '-SW', p))}
va, off, _ = s['.text']; got, _, size = s['.got']; base = s['.got.plt'][0] if '.got.plt' in s else got
for l in run('objdump', '-d', '-w', '-M', 'intel', p).splitlines():
    m = re.match(r'^\s*([0-9a-f]+):\t((?:[0-9a-f]{2} )+)\s*\w+\s+.*PTR \[(?:rip\+|e[a-z]{2}([+-]))0x([0-9a-f]+)\]', l)
    if not m: continue
    v, code, d = int(m[1], 16), bytes.fromhex(m[2]), int(m[4], 16) * (-1 if m[3] == '-' else 1)
    at = base + d if w == 4 else v + len(code) + d
    if len(code) >= 6 and got <= at < got + size - w and struct.unpack_from('<i', code, len(code) - 4)[0] == d:
        struct.pack_into('<i', b, v - va + off + len(code) - 4, d + w)
        open(sys.argv[2], 'wb').write(b); sys.exit(0)
sys.exit(1)
P
for m in '' -m32; do a=amd64 u=user.c; [ -n "$m" ] && a=i386 u=sum.c
  versioned old.so 1-2+stereo3d1 "$m" $u && versioned new.so 1-2+stereo3d2 "$m" $u || { echo "FAIL names$m: does not compile"; bad=1; continue; }
  judge "names$m" 0 names $a old.so new.so
  python3 -I plant.py new.so planted.so || { echo "FAIL planted$m: no use of a slot found"; bad=1; continue; }
  judge "planted$m" 1 DIFFERS $a old.so planted.so
done
versioned old.so 1-2+stereo3d1 -m32 lost.c && versioned new.so 1-2+stereo3d2 -m32 lost.c && judge lost-m32 3 'NOT PROVED' i386 old.so new.so || { echo "FAIL lost-m32: does not compile"; bad=1; }

gcc $FLAGS -s -o old.so a.c; cp old.so new.so
cat > stack.py <<'P'
# stack.py FILE: a 64-bit file's PT_GNU_STACK header asks for an executable stack; no section changes
import struct, sys
b = bytearray(open(sys.argv[1], 'rb').read()); at, n = struct.unpack_from('<Q', b, 32)[0], struct.unpack_from('<H', b, 56)[0]
i = next(i for i in range(n) if struct.unpack_from('<I', b, at + 56 * i)[0] == 0x6474e551)
struct.pack_into('<I', b, at + 56 * i + 4, 7); open(sys.argv[1], 'wb').write(b)
P
python3 -I stack.py new.so; judge headers 3 headers amd64 old.so new.so

# both architectures in one folder: the amd64 package is the same in both builds, the i386 one is not
gcc $FLAGS -s -m32 -o old32.so a.c; gcc $FLAGS -s -m32 -o new32.so swapped.c
pack o/twins amd64 old.so 1-2+stereo3d1; pack n/twins amd64 old.so 1-2+stereo3d2
judge twins 1 DIFFERS i386 old32.so new32.so
[ "$(grep -cP '^libt:(amd64|i386)\tTOTAL' "$out/twins.out")" = 2 ] || { echo "WRONG twins: not both architectures are named"; bad=1; }
exit $bad
