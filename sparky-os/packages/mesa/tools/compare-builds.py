#!/usr/bin/env python3
"""compare-builds.py OLD_DIR NEW_DIR OUT [OLD_TEXT NEW_TEXT]: every file of every package of two builds of one source, by content, in a container.
A package is known by its name and its architecture, so one folder may hold both architectures; two packages of one name and
architecture in one folder are refused.
NEW_TEXT, the part of the version that changed (2+stereo3d2 after 2+stereo3d1), is read as OLD_TEXT; the two have one length. A file is
  equal       the same bytes, or the same after that
  id          an ELF file whose allocated sections are equal but for the build id (and the debug link that names it)
  headers     an ELF file whose sections are all equal, name by name, and whose bytes differ outside them: its ELF header, its
              program or section headers, or the space between the sections. No code or data differs; the reason says which
  names       an ELF file that differs only in what the version inside a symbol's name decides: the order of the dynamic symbols
              (sorted by a hash of the versioned name), their hashes and the slots that go with it. Its symbols and versions are
              the same sets, its hash table finds each of them, each relocation outside the slots has the same place, type, name
              and addend, and each line of code is the same once a slot is read as what its relocation puts there
  NOT PROVED  as names, but for lines of code this program cannot decide: they are listed in OUT.not-proved with the reason.
              32-bit code reaches a slot through a register; which register holds the table's address is followed from the
              instruction that computes it along every direct jump. A register that comes from memory, from a caller or from
              two ways that disagree is lost, and a line that is the same only if it is (or is not) the table is not proved
  meta        control's version, sizes and the sum of the build record (compared with that package's own record; its other fields
              are compared with the other build's), md5sums, the changelog, the build's record of the sums
  sizes only  a debug symbol package: named by build id, so its files are counted and their sizes added, and not compared
  DIFFERS     anything else, with the ELF sections that differ
Exit 0 when every file is equal, id, names or meta (sizes only is said and not judged), 1 when one DIFFERS, 3 when none differs
and one is headers or NOT PROVED: a program header can make a stack executable, so a person reads what the reason names. It needs binutils and dpkg-deb, and unpacks into TMPDIR.
Created by Daniel Ramos (Capitain Jack) 2026/12/26. Copyright 2026 under the GNU GPL3 License."""
import collections, hashlib, os, re, struct, subprocess, sys, tempfile
from pathlib import Path
if not os.path.exists('/.dockerenv'):
    sys.exit('refused: runs only inside its container')
old, new, out = map(Path, sys.argv[1:4])
OV, NV = (a.encode() for a in (sys.argv[4:6] or ('2+stereo3d1', '2+stereo3d2')))
if len(OV) != len(NV):
    sys.exit('compare-builds: the two version texts have to be of one length')
def unpack(d, deb):
    t = Path(tempfile.mkdtemp(dir=d)); subprocess.run(['dpkg-deb', '-R', str(deb), str(t)], check=True); return t
def cmd(*a):
    return subprocess.run(a, capture_output=True, text=True, check=True, env={'LC_ALL': 'C', 'PATH': os.environ['PATH']}).stdout.replace(NV.decode(), OV.decode())
def sections(p, as_is=False):
    """name -> (address, size, bytes), the new version's text read as the old one's unless as_is"""
    b, s = p.read_bytes(), collections.OrderedDict()
    for m in re.finditer(r'^\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-f]+)\s+([0-9a-f]+)\s+([0-9a-f]+)', cmd('readelf', '-SW', str(p)), re.M):
        n, ty, addr, off, size = m[1], m[2], *(int(m[i], 16) for i in (3, 4, 5))
        c = b'' if ty == 'NOBITS' else b[off:off + size]
        s[n] = (addr, size, c if as_is else c.replace(NV, OV))
    return s
def outside(p, q):
    """what differs between two ELF files whose sections are equal"""
    a, b = p.read_bytes(), q.read_bytes(); w = 8 if a[4] == 2 else 4
    head = 64 if w == 8 else 52
    def tables(x):
        phoff, shoff = struct.unpack_from('<QQ' if w == 8 else '<II', x, 32 if w == 8 else 28)
        phsize, phn, shsize, shn = struct.unpack_from('<4H', x, 54 if w == 8 else 42)
        return x[:head], x[phoff:phoff + phsize * phn], x[shoff:shoff + shsize * shn]
    said = [n for n, x, y in zip(('ELF header', 'program headers', 'section headers'), tables(a), tables(b)) if x != y]
    return ', '.join(said) or 'the space between the sections'
IDS = {'.note.gnu.build-id', '.gnu_debuglink', '.gnu_debugaltlink'}
SLOTS = {'.gnu.hash', '.dynsym', '.gnu.version', '.gnu.version_r', '.gnu.version_d', '.rela.dyn', '.rela.plt', '.rel.dyn', '.rel.plt', '.plt.got', '.got', '.text'}
META = re.compile(r'^DEBIAN/(control|md5sums)$|changelog\.Debian\.gz$|^usr/share/dpkg-stereo/lc/')
R32 = ('eax', 'ebx', 'ecx', 'edx', 'esi', 'edi', 'ebp')
PART = {x: r for r, xs in {'eax': 'al ah ax', 'ebx': 'bl bh bx', 'ecx': 'cl ch cx', 'edx': 'dl dh dx', 'esi': 'si', 'edi': 'di', 'ebp': 'bp'}.items() for x in xs.split()}
# instructions that write their first operand with something computed, never with the address of the table
WRITES = re.compile(r'(add|sub|adc|sbb|and|or|xor|imul|shl|shr|sar|sal|rol|ror|rcl|rcr|shld|shrd|neg|not|inc|dec|lea|movzx|movsx|set\w+|bsf|bsr|tzcnt|lzcnt|popcnt|bswap|movd|movmskp[sd]|pmovmskb|pextr[bwd]|cvt\w+2si|andn|bextr|bls\w+|rorx|sarx|shlx|shrx|pdep|pext|crc32|bt[crs])$')
READS = re.compile(r'(cmp|test|push|bt|nop|prefetch\w*|clflush\w*|f\w+|j\w+|call|ret|leave|endbr32|ud2|hlt|int3|pause|cld|std|sahf|[lms]fence|ldmxcsr|stmxcsr|bnd|lock|v?u?com\w+)$')
IMPLIED = {'mul': 'eax edx', 'div': 'eax edx', 'idiv': 'eax edx', 'cdq': 'edx', 'cwde': 'eax', 'cbw': 'eax', 'cwd': 'edx', 'lahf': 'eax',
           'cpuid': 'eax ebx ecx edx', 'xgetbv': 'eax edx', 'rdtsc': 'eax edx', 'rdtscp': 'eax ecx edx', 'fnstsw': 'eax', 'rdrand': 'eax'}
# what a compiler fills the space before a loop or a function with: it changes nothing, and after a jump nothing reaches it
FILL = re.compile(r'(nop|xchg)\b|lea\s+(e[a-z]{2}),\[\2(\+eiz\*1)?(\+0x0)?\]$|int3$')
class File:
    """One ELF file read by name: symbols, relocations, the slots of its global offset table, and its code line by line."""
    def __init__(self, p):
        self.p, self.s, self.i386 = p, sections(p), p.read_bytes()[4] == 1
        self.word = 4 if self.i386 else 8
        a, n, self.got_bytes = self.s.get('.got', (0, 0, b''))
        self.got = range(a, a + n)
        q = self.s.get('.got.plt')
        self.base = q[0] if q else a   # what a register that names the table holds
        self.whole = range(a or (q[0] if q else 0), max(a + n, q[0] + q[1] if q else 0))
        self.symbols = sorted(re.sub(r'\(\d+\)', '', re.sub(r'^\s*\d+:', '', l)) for l in cmd('readelf', '-W', '--dyn-syms', str(p)).splitlines())
        # the libraries, version names and flags of the version sections, without offsets and indexes
        self.symbols += sorted(re.sub(r'^\s*(0x)?[0-9a-f]+:|\s(Version|Index|Cnt|Rev|parent \d+): ?\d*', ' ', l).strip()
                               for l in cmd('readelf', '-WV', str(p)).splitlines() if re.search(r'File: |Name: |Parent', l))
        self.slot, self.rel = {}, []
        for l in cmd('readelf', '-Wr', str(p)).splitlines():
            f = l.split()
            if len(f) < 3 or not re.fullmatch(r'[0-9a-f]{8,16}', f[0]) or not f[2].startswith('R_'):
                continue
            v = int(f[0], 16)
            if self.i386: what = f[4] if len(f) >= 5 else ''
            else: what = f'{f[4]}+{f[6]}' if len(f) >= 7 else f'={f[3]}' if len(f) >= 4 else ''
            at = v - self.got.start
            if self.i386 and v in self.got:   # these relocations carry no addend: it stands in the slot
                what += f'+{int.from_bytes(self.got_bytes[at:at + 4], "little"):x}'
            inside = v in self.whole
            if inside: self.slot[v] = f'{f[2]}:{what}'
            # a slot's own place follows the order of the symbols: the code that reads it is what has to agree
            self.rel.append((f[2], what, 'slot' if inside else f[0]))
        for v in range(self.got.start, self.got.stop, self.word):
            c = self.got_bytes[v - self.got.start:][:self.word]
            if v not in self.slot and any(c): self.rel.append(('no relocation', c.hex(), 'slot'))
        self.rel.sort()
    def finds_its_symbols(self):
        """whether .gnu.hash finds every symbol it is made for: buckets, chains and the filter before them"""
        s = sections(self.p, as_is=True)
        if '.gnu.hash' not in s: return True
        h, y, t = s['.gnu.hash'][2], s['.dynsym'][2], s['.dynstr'][2]
        buckets, first, words, shift = struct.unpack_from('<4I', h)
        size, bits = (16, 32) if self.i386 else (24, 64)
        n = len(y) // size
        bloom = struct.unpack_from(f'<{words}{"I" if self.i386 else "Q"}', h, 16)
        o = 16 + words * bits // 8
        bucket = struct.unpack_from(f'<{buckets}I', h, o); chain = struct.unpack_from(f'<{n - first}I', h, o + 4 * buckets)
        for i in range(first, n):
            a = struct.unpack_from('<I', y, i * size)[0]; g = 5381
            for c in t[a:t.index(b'\0', a)]: g = (g * 33 + c) & 0xffffffff
            f = bloom[g // bits % words]
            if not (f >> g % bits & 1 and f >> (g >> shift) % bits & 1): return False
            k = bucket[g % buckets]
            while 0 < k < i and not chain[k - first] & 1: k += 1
            if k != i or chain[i - first] | 1 != g | 1: return False
        return True
    def read_code(self):
        """self.lines: (text as it stands, text by name, what decides it); what decides it is None for a line whose name is
        certain, else (registers, reason) of a 32-bit line whose meaning hangs on those registers"""
        self.lines, stubs, pushed, plt, self.raw = [], [], [], False, []
        for l in cmd('objdump', '-d', '--no-show-raw-insn', '-M', 'intel', str(self.p)).splitlines()[3:]:
            if l.startswith('Disassembly of section'): plt = '.plt' in l; pushed.append([]); at = l
            was, hangs = l, None
            if self.i386:
                def name(m):
                    nonlocal hangs
                    a = self.base + int(m[2] + m[3], 16)
                    # only a stub reaches the slots of .got.plt; code that seems to has an ordinary pointer
                    if a not in self.slot or not plt and a not in self.got: return m[0]
                    if not plt: hangs = re.findall(r'\be(?:[abcd]x|[sd]i|bp|sp)\b', m[1])
                    more = '&' + self.slot.get(a + 4, '') if '\tlea ' in l else ''
                    return f'[{m[1]} {self.slot[a]}{more}]'
                l = re.sub(r'\[(e[a-z]{2}(?:\+e[a-z]{2}(?:\*\d)?)?|e[a-z]{2}\*\d)([+-])0x([0-9a-f]+)\]', name, l)
            else:
                m = re.search(r'\s*#\s*([0-9a-f]+)(\s<[^>]*>)?$', l)
                if m and (a := int(m[1], 16)) in self.whole:
                    more = '&' + self.slot.get(a + 8, '') if '\tlea ' in l else ''
                    if a in self.slot: l = re.sub(r'\[rip\+0x[0-9a-f]+\]', '[slot]', l[:m.start()]) + ' #' + self.slot[a] + more
                    elif not plt: hangs = ['an address inside the table that no relocation fills']
            l = re.sub(r'[0-9a-f]+ <(\S+@plt)>', r'<\1>', l)
            l = re.sub(r'<\S+@plt-0x10>:$', '<the first stub>:', l)
            l = re.sub(r'\s<(?!\S+@plt>$)[^>]*>', '', l) if not l.endswith('>:') else l   # objdump's nearest name of an address
            if plt:   # one stub per imported function, in the order of the slots: compared as a set, without its address
                if m := re.search(r'push\s+0x([0-9a-f]+)$', l): pushed[-1].append(int(m[1], 16))
                stubs.append(re.sub(r'^\s*[0-9a-f]+:', '', re.sub(r'(push\s+)0x[0-9a-f]+', r'\1N', l)))
            else: self.lines.append((was, l, hangs))
        # a stub pushes the number of its relocation: the n-th stub the n-th one, or the numbers mean something else
        step = 8 if self.i386 else 1
        self.stubs_in_order = all(p == list(range(0, len(p) * step, step)) for p in pushed)
        self.lines += [(s, s, None) for s in sorted(stubs)]
    def follow(self):
        """for each line of 32-bit code, what each register holds before it: 'table', 'other', a number or a reason it is lost"""
        code = {}   # address -> (index, mnemonic, operands)
        order = []
        for i, (was, _, _) in enumerate(self.lines):
            m = re.match(r'\s*([0-9a-f]+):\t(?:(?:notrack|bnd|lock|rep|repz|repnz|data16|cs|ds|es|gs|fs|ss) )*(\S+)\s*(.*)$', was)
            if m: a = int(m[1], 16); order.append(a); code[a] = (i, m[2], re.sub(r'\s*<[^>]*>$', '', m[3]), was)
        after = dict(zip(order, order[1:]))
        def target(o): return int(o, 16) if re.fullmatch(r'[0-9a-f]+', o) and int(o, 16) in code else None
        thunk, entry = {}, set()
        for a in order:
            _, op, o, _ = code[a]
            if op == 'mov' and (m := re.fullmatch(r'(e[a-z]{2}),DWORD PTR \[esp\]', o)) and code.get(after.get(a), (0, ''))[1] == 'ret': thunk[a] = m[1]
            if op == 'endbr32': entry.add(a)
        for a in order:
            if code[a][1] == 'call' and (t := target(code[a][2])) is not None: entry.add(t)
        for l in self.symbols:
            f = l.split()
            if len(f) > 6 and f[2] == 'FUNC' and re.fullmatch('[0-9a-f]+', f[0]): entry.add(int(f[0], 16))
        def step(a, st):
            _, op, o, was = code[a]; st = dict(st); d, _, src = o.partition(',')
            if op == 'call':
                t = target(o)
                if t in thunk: st[thunk[t]] = after.get(a); return st
                for r in ('eax', 'ecx', 'edx'): st[r] = 'what a call left in it'
                return st
            if re.search(r'\brep\w* ', was): st.update(ecx='other', esi='other', edi='other')
            for r in IMPLIED.get(op, '').split(): st[r] = 'other'
            if op in IMPLIED or READS.match(op) and op != 'leave': return st
            if op == 'leave': st['ebp'] = 'taken from the stack'; return st
            r = d if d in R32 else PART.get(d)
            if op in ('xchg', 'xadd', 'cmpxchg', 'cmpxchg8b'):
                for x in (r, src if src in R32 else PART.get(src), *(('eax', 'edx') if op.startswith('cmpx') else ())):
                    if x: st[x] = f'changed by {op}'
                return st
            if r is None: return st
            if op == 'pop': st[r] = 'taken from the stack'
            elif op == 'mov' and d in R32 and src in R32: st[r] = st[src]
            elif op == 'mov' and d in R32 and '[' in src: st[r] = 'loaded from memory'
            elif op == 'mov': st[r] = 'other'
            elif op == 'add' and isinstance(st[r], int) and (m := re.fullmatch(r'0x([0-9a-f]+)', src)):
                st[r] = 'table' if (st[r] + int(m[1], 16)) & 0xffffffff == self.base else 'other'
            elif op == 'add' and st[r] == NUMBER: st[r] = 'the sum of an address that depends on the way here'
            elif op.startswith('cmov'): st[r] = meet(st[r], st[src] if src in R32 else 'loaded from memory')
            elif op == 'lea' and (m := re.fullmatch(r'\[(e[a-z]{2})(\+eiz\*1)?(\+0x0)?\]', src)): st[r] = st.get(m[1], 'other')
            elif WRITES.match(op): st[r] = 'other'
            else: st[r] = f'changed by {op}'
            return st
        NUMBER = 'an address of code, or another value'   # not the table, but a sum with it may be
        def meet(x, y):
            if x == y: return x
            return NUMBER if all(isinstance(v, int) or v in ('other', NUMBER) for v in (x, y)) else 'two ways into this place disagree'
        self.number = NUMBER
        lost = dict.fromkeys(R32, 'as a caller left it, or reached by no direct jump')
        before, work = {}, []
        def go(a, st):
            if a is None: return
            if a in entry: st = lost
            if a not in before: before[a] = st; work.append(a)
            else:
                n = {r: meet(before[a][r], st[r]) for r in R32}
                if n != before[a]: before[a] = n; work.append(a)
        def run():
            while work:
                a = work.pop(); _, op, o, _ = code[a]; st = step(a, before[a])
                if op.startswith('j') and (t := target(o)) is not None: go(t, st)
                if op not in ('jmp', 'ret', 'ud2', 'hlt', 'iret'): go(after.get(a), st)
        for a in order:
            if a in entry: go(a, lost)
        run()
        for a in order:   # what no entry and no direct jump reaches: the cases of a switch, for one
            if a not in before and not FILL.match(re.sub(r'\s+', ' ', f'{code[a][1]} {code[a][2]}')): go(a, lost); run()
        return {code[a][0]: st for a, st in before.items()}
def compare(x, y):
    """(parts that differ, counts, lines not proved)"""
    a, b = File(x), File(y); bad, count, open_ = [], collections.Counter(), []
    if a.symbols != b.symbols: bad.append('symbols')
    if a.rel != b.rel: bad.append('relocations')
    if not a.finds_its_symbols() or not b.finds_its_symbols(): bad.append('hash table')
    count.update(symbols=len(a.symbols), relocations=len(a.rel))
    code = [n for n in {**a.s, **b.s} if n in ('.text', '.init', '.fini') or '.plt' in n]
    if a.slot == b.slot and all(a.s.get(n) == b.s.get(n) for n in code):
        count['bytes of code'] = sum(a.s[n][1] for n in code)   # the same bytes over the same slots
        return bad, count, open_
    a.read_code(); b.read_code()
    if len(a.lines) != len(b.lines) or not a.stubs_in_order or not b.stubs_in_order: return bad + ['code'], count, open_
    states, wrong = None, 0
    for i, ((ra, na, ha), (rb, nb, hb)) in enumerate(zip(a.lines, b.lines)):
        hangs = ha or hb or []
        # one register and the line the same both as it stands and by name: the same whatever the register holds
        if not hangs or a.i386 and len(hangs) == 1 and ra == rb and na == nb: same = na == nb
        elif not a.i386: same, why = None, hangs[0]
        else:
            if states is None: states = a.follow(), b.follow()
            held = [(r, s.get(i, {}).get(r, 'on the stack')) for s in states for r in hangs]
            if all(h in ('other', a.number) or isinstance(h, int) for _, h in held): same = ra == rb   # no slot at all
            elif len(hangs) == 1 and all(h == 'table' for _, h in held): same = na == nb
            elif ra != rb and na != nb: same = False
            else: same, why = None, 'a table read with an index' if 'table' in dict(held).values() and len(hangs) > 1 else \
                ' '.join(sorted({f'{r} {h}' for r, h in held if h not in ('table', 'other', a.number)}))
        if same is None: count['lines not proved'] += 1; open_.append((why, ra.strip(), rb.strip(), na.strip(), nb.strip()))
        elif same: count['lines the same' if ra == rb else 'lines the same by name'] += 1
        else: wrong += 1; print(x.name, 'code', repr(ra), repr(rb))
    return bad + (['code'] if wrong else []), count, open_
def fields(p):
    t = re.sub(r'\n\s+', ' ', p.read_text().replace(NV.decode(), OV.decode()))
    g = dict(l.split(': ', 1) if ': ' in l else (l, '') for l in t.splitlines() if l)
    record = p.parent.parent / 'usr/share/dpkg-stereo/lc' / g['Package'] / f'{g["Architecture"]}.json'
    if record.is_file() and g.get('Sparky-Lean-Code') == 'lc1 ' + hashlib.sha256(record.read_bytes()).hexdigest():
        g['Sparky-Lean-Code'] = 'lc1, the sum of its own record'
    return g
tot, sums, lines, unproved = collections.Counter(), collections.Counter(), [], []
def packages(folder):
    found = {}
    for f in sorted(folder.glob('*.deb')):
        name, _, arch = f.name[:-4].split('_')
        if (name, arch) in found: sys.exit(f'compare-builds: {folder} holds {name} for {arch} twice')
        found[name, arch] = f
    return found
debs, olds = packages(new), packages(old)
if not debs or not olds:
    sys.exit('compare-builds: a folder holds no package')
for n in map(':'.join, sorted(set(debs) ^ set(olds))):
    lines.append(f'PACKAGE ONLY IN ONE {n}'); tot['DIFFERS'] += 1
for key in sorted(set(debs) & set(olds)):
    n = ':'.join(key)
    with tempfile.TemporaryDirectory() as d:
        a, b = unpack(d, olds[key]), unpack(d, debs[key])
        fa = {str(p.relative_to(a)): p for p in a.rglob('*') if p.is_symlink() or p.is_file()}
        fb = {str(p.relative_to(b)).replace(NV.decode(), OV.decode()): p for p in b.rglob('*') if p.is_symlink() or p.is_file()}
        if key[0].endswith('-dbgsym'):
            sa, sb = (sum(p.stat().st_size for p in x.values() if not p.is_symlink()) for x in (fa, fb))
            lines.append(f'{n}\tsizes only\t{len(fa)} and {len(fb)} files, {sa} and {sb} bytes{"" if sa == sb else ": not the same size"}')
            tot['sizes only'] += len(fb); continue
        c = collections.Counter()
        for f in sorted(set(fa) | set(fb)):
            if f not in fa or f not in fb:
                lines.append(f'{n}\tDIFFERS\t{f}\tonly in the {"new" if f in fb else "old"} build'); c['DIFFERS'] += 1; continue
            x, y = fa[f], fb[f]
            if x.is_symlink() or y.is_symlink():
                same = x.is_symlink() and y.is_symlink() and os.readlink(x) == os.readlink(y).replace(NV.decode(), OV.decode())
                k, why = ('equal', '') if same else ('DIFFERS', 'link target')
            else:
                p, q = x.read_bytes(), y.read_bytes().replace(NV, OV)
                if p == q: k, why = 'equal', ''
                elif p[:4] == b'\x7fELF':
                    s, t = sections(x), sections(y)
                    df = [z for z in {**s, **t} if s.get(z) != t.get(z)]
                    alloc = [z for z in df if z not in IDS]
                    k, why = ('DIFFERS', ' '.join(alloc)) if alloc else ('id', ' '.join(df)) if df else ('headers', outside(x, y))
                    if alloc and set(alloc) <= SLOTS:
                        bad, count, open_ = compare(x, y)
                        said = ', '.join(f'{v} {w}' for w, v in count.items())
                        k, why = ('DIFFERS', f'by name too: {" ".join(bad)}; {said}') if bad else ('NOT PROVED' if open_ else 'names', f'{said}; {why}')
                        sums.update({w: v for w, v in count.items() if w.startswith('lines')})
                        unproved += [(n, f, *o) for o in open_]
                elif f == 'DEBIAN/control':
                    g, h = fields(x), fields(y)
                    bad = [w for w in {**g, **h} if g.get(w) != h.get(w) and w != 'Installed-Size']
                    k, why = ('DIFFERS', 'fields ' + ' '.join(bad)) if bad else ('meta', 'its fields are the same but for the version and the size')
                elif META.search(f): k, why = 'meta', ''
                else: k, why = 'DIFFERS', f'{len(p)} and {len(q)} bytes'
            c[k] += 1
            if k != 'equal': lines.append(f'{n}\t{k}\t{f}\t{why}')
        lines.append(f'{n}\tTOTAL\t' + ', '.join(f'{v} {k}' for k, v in sorted(c.items()))); tot += c
Path(f'{out}.not-proved').write_text(''.join('\t'.join(u) + '\n' for u in unproved))
for (n, f, why), v in sorted(collections.Counter(u[:3] for u in unproved).items()): lines.append(f'{n}\tNOT PROVED, {v} lines\t{f}\t{why}')
KINDS = ('equal', 'id', 'headers', 'names', 'meta', 'NOT PROVED', 'sizes only', 'DIFFERS')
lines.append('ALL\tfiles: ' + ', '.join(f'{tot[k]} {k}' for k in KINDS) + '; code read by name: ' +
             ', '.join(f'{sums[k]} {k}' for k in ('lines the same', 'lines the same by name', 'lines not proved')))
out.write_text('\n'.join(lines) + '\n'); print('\n'.join(lines))
sys.exit(1 if tot['DIFFERS'] else 3 if tot['NOT PROVED'] or tot['headers'] else 0)
