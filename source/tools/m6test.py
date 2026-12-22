"""Milestone 6: load every SynCalc file through File > Load, save it through
File > Save, and compare the saved file with the original byte for byte.
Also: NOT rewritten out on save, loading at another cell, Erase sheet."""
import glob
import os
import shutil
import sys
import time
import vbxesim
from drive import Sheet
import syncalc
import build

xex, lab, outdir = sys.argv[1:4]
files = sys.argv[4:]
disk = os.path.join(outdir, 'disk')
shutil.rmtree(disk, ignore_errors=True)
os.makedirs(disk)
vbxesim.DISK_DIR = disk

s = Sheet(xex, lab)
L, m, cpu = s.L, s.m, s.cpu
v = lambda k: m.ram[L[k]]


def run_to_loop(limit=3_000_000_000):
    vbxesim.step(m, cpu)
    n = 0
    while cpu.pc != s.LOOP:
        vbxesim.step(m, cpu)
        n += 1
        assert n < limit, f'stuck at {cpu.pc:04X}'
    return n


def dkey(code):
    """A key for a dialog (which reads keys in its own loop)."""
    m.ram[0x2FC] = code
    n = 0
    while m.ram[0x2FC] != 0xFF:
        vbxesim.step(m, cpu)
        n += 1
        assert n < 5_000_000, f'key not taken, at {cpu.pc:04X}'
    for _ in range(30000):
        vbxesim.step(m, cpu)
        if cpu.pc == s.LOOP:
            break


def dtype(text):
    for ch in text:
        dkey(s.code[ch])


def menu(index, letter):
    m.ram[L['LAST_MENU']] = index
    m.hw[0xD01F] = 0x03
    run_to_loop()
    m.hw[0xD01F] = 0x07
    run_to_loop()
    dkey(s.code[letter])


def load(name, at='A1'):
    menu(0, 'L')
    dkey(0x76)                                    # Shift+Clear the name line
    dtype(name)
    dkey(0x0C)
    dkey(0x76)
    dtype(at)
    m.ram[0x2FC] = 0x0C                           # Return: load (back to the loop when done)
    return run_to_loop()


def save(name):
    import os as _o                               # (no "Replace this file?" box in these tests)
    _p = _o.path.join(vbxesim.DISK_DIR or '.', name.split(':')[-1].upper() + ('' if '.' in name else '.SC'))
    if _o.path.exists(_p):
        _o.remove(_p)
    menu(0, 'S')
    dkey(0x76)
    dtype(name)
    m.ram[0x2FC] = 0x0C
    return run_to_loop()


def erase():
    menu(4, 'E')
    m.ram[0x2FC] = 0x2B                           # Y
    run_to_loop()


def status():
    return s.row(23)[1:43].strip()


def diff_cells(a, b):
    """Describe how two .SC images differ, by cell."""
    try:
        sa, sb = syncalc.Sheet(a), syncalc.Sheet(b)
    except Exception as e:
        return f'cannot decode: {e}'
    out = []
    if a[:0x9A] != b[:0x9A]:
        hd = [i for i in range(0x9A) if a[i] != b[i]]
        out.append(f'header bytes {hd[:8]}')
    for k in sa.cells:
        if sa.cells[k] != sb.cells.get(k):
            out.append(f'{syncalc.addr(*k)}: {sa.cells[k][:4]} {bytes(sa.cells[k][4])[:20]!r} -> '
                       f'{(sb.cells.get(k) or [None] * 5)[:4]} {bytes((sb.cells.get(k) or [0] * 5)[4])[:20]!r}')
    return '; '.join(out[:4]) + (f' (+{len(out) - 4} more)' if len(out) > 4 else '')


# --- every file: load, save, compare --------------------------------------
# Files whose saved E flags are known to differ, for reasons found in SynCalc 1985:
KNOWN = {'ENCRT.SC': 'SynCalc gives E for nested @IF and expression arguments; VBXE Sheet works them out',
         'MORTGAGE.SC': "the template's E flags are stale: SynCalc itself shows E in B22-B32 after loading"}


def only_e_flags(a, b):
    sa, sb = syncalc.Sheet(a), syncalc.Sheet(b)
    if a[:0x9A] != b[:0x9A] or set(sa.cells) != set(sb.cells):
        return False
    for k in sa.cells:
        x, y = sa.cells[k], sb.cells[k]
        if (x[0], x[1], x[2] & 0xDF, x[3], bytes(x[4])) != (y[0], y[1], y[2] & 0xDF, y[3], bytes(y[4])):
            return False
    return True


same = 0
for path in files:
    name = os.path.basename(path).upper()
    shutil.copy(path, os.path.join(disk, name))
    t0 = time.time()
    n_load = load('D1:' + name)
    msg = status()
    n_save = save('D1:OUT')
    msg2 = status()
    a = open(path, 'rb').read()
    b = open(os.path.join(disk, 'OUT.SC'), 'rb').read() if os.path.exists(os.path.join(disk, 'OUT.SC')) else b''
    ok = a == b
    if not ok and name in KNOWN and b and only_e_flags(a, b):
        print(f'KNOWN {name}: only E flags differ - {KNOWN[name]}')
        ok = True
    same += ok
    print(f"{'SAME' if ok else 'DIFF'} {name:13s} {len(a):6d} bytes  load {n_load / 1e6:5.1f}M instr  "
          f"save {n_save / 1e6:5.1f}M  [{msg}] [{msg2}]  {time.time() - t0:.0f}s")
    if not ok:
        print('     ', diff_cells(a, b) if b else 'nothing saved')
    erase()
    os.remove(os.path.join(disk, 'OUT.SC')) if os.path.exists(os.path.join(disk, 'OUT.SC')) else None
s.check(same == len(files), f'{same} of {len(files)} files saved back byte for byte (or only E flags differ, for a known reason)')

# --- NOT is rewritten out on save -------------------------------------------
erase()
m.ram[L['LAST_DIR']] = 0
nots = ['@IF NOT A2>5 THEN 1 ELSE 0', '@IF NOT (A2>5 OR A3<1) THEN 1 ELSE 0',
        '@IF NOT (A2=3 AND A3>2000) THEN 1 ELSE 0', '@IF A2=3 AND NOT A3>2000 THEN 1 ELSE 0',
        '@IF NOT NOT A2=3 THEN 1 ELSE 0', '@IF NOT (A2<>3) OR A2>9 THEN 1 ELSE 0',
        '@IF A1>0 AND NOT (A2=3 AND A3>9) THEN 1 ELSE 0',
        '@IF NOT ((A2+A3)*2<A4 AND (A2<1 OR A2>2)) THEN @IF NOT A2=3 THEN 7 ELSE 8 ELSE 9']
s.press('home', 'right')
m.ram[L['LAST_DIR']] = 0
for f in nots:
    s.enter(f)
s.press('home')
m.ram[L['LAST_DIR']] = 0
for x in ('1', '3', '1234.5', '3703.5'):
    s.enter(x)
before = [m.vram[0x20000 + (m.vram[0x10000 + r * 256 + 2] | m.vram[0x10001 + r * 256 + 2] << 8) * 16 + 4:][:6]
          for r in range(len(nots))]
save('NOTS')
sc = syncalc.Sheet(open(os.path.join(disk, 'NOTS.SC'), 'rb').read())
for r, f in enumerate(nots):
    text = sc.content(r, 1)[1]
    want = syncalc.detokenize(syncalc.tokenize(build.remove_not(f), r, 1), r, 1)
    s.check('NOT' not in text, f'B{r + 1}: saved as {text}' + ('' if text == want else f'   (Python writes {want})'))
erase()
load('D1:NOTS.SC')
for r in range(len(nots)):
    p = m.vram[0x10000 + r * 256 + 2] | m.vram[0x10001 + r * 256 + 2] << 8
    got = m.vram[0x20000 + p * 16 + 4:][:6]
    s.check(got == before[r], f'B{r + 1}: same value after saving without NOT and loading again')

# --- loading at another cell: [absolute] references move with it ------------
erase()
m.ram[L['LAST_DIR']] = 0
for x in ('5', '+[A1]*2', '+A1*3'):
    s.enter(x)
save('ABS')
erase()
load('D1:ABS.SC', 'C5')
def text_at(c, r):
    s.press('home')
    for _ in range(r):
        s.press('down')
    for _ in range(c):
        s.press('right')
    return s.row(1)[8:40].strip()
s.check(text_at(2, 5) == '[C5]*2' and text_at(2, 6) == '+C5*3',
        f'loaded at C5: C6 = {text_at(2, 5)}, C7 = {text_at(2, 6)}')
s.check(s.cell_text(2, 5).strip() == '10.00', f'C6 shows {s.cell_text(2, 5).strip()}')

# --- errors -------------------------------------------------------------------
load('D1:NOSUCH')
s.check('File not found' in status(), f'missing file: {status()}')
open(os.path.join(disk, 'JUNK.SC'), 'wb').write(b'\x05\xff' + bytes(10))
load('D1:JUNK')
s.check('Not a SynCalc file' in status() or 'ends too soon' in status(), f'junk file: {status()}')
s.render(f'{outdir}/m6.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
