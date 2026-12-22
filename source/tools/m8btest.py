"""Milestone 8 step 2: Data > Save DIF, Load DIF (overlay, + - * /), Save text, and the / commands,
against files SynCalc 1985 wrote from the same sheet (tools/ref/SC_*)."""
import os, sys, shutil
import vbxesim
from drive import Sheet
import syncalc

xex, lab, outdir = sys.argv[1:4]
REF = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'ref')
disk = os.path.join(outdir, 'disk')
shutil.rmtree(disk, ignore_errors=True)
os.makedirs(disk)
vbxesim.DISK_DIR = disk
shutil.copy(os.path.join(REF, 'DREF.SC'), disk)
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])
DATA = 5
GLOBAL = 4


def run_to_loop(limit=150_000_000):
    vbxesim.step(m, cpu)
    n = 0
    while cpu.pc != s.LOOP:
        vbxesim.step(m, cpu)
        n += 1
        assert n < limit, f'stuck at {cpu.pc:04X}'
    return n


def status():
    return s.row(23)[1:43].strip()


def cmd(index, *keys):
    m.ram[L['LAST_MENU']] = index
    m.hw[0xD01F] = 0x03
    run_to_loop()
    m.hw[0xD01F] = 0x07
    run_to_loop()
    for k in keys[:-1]:
        dkey(k if isinstance(k, int) else s.code[k])
    k = keys[-1]
    m.ram[0x2FC] = k if isinstance(k, int) else s.code[k]
    run_to_loop()


def answer(text):
    return [0x76] + list(text)


def rec(c, r):
    ia = 0x10000 + r * 256 + c * 2
    p = m.vram[ia] | m.vram[ia + 1] << 8
    if not p:
        return None
    a = 0x20000 + p * 16
    return bytes(m.vram[a:a + 10 + (m.vram[a + 3] & 0x7F)])


def val(a):
    import re
    mm = re.fullmatch(r'([A-Z]+)(\d+)', a)
    c, r = syncalc.col_index(mm.group(1)), int(mm.group(2)) - 1
    b = rec(c, r)
    if b is None or b[0] & 0xC0 == 0:
        return None
    if b[0] & 0xC0 == 0x40:
        return b[10:].decode('latin1')
    if b[2] & 0x20:
        return 'E'
    return float(syncalc.bcd_to_decimal(b[4:10]))


def disk_file(name):
    return open(os.path.join(disk, name), 'rb').read()


def dif(groups, vectors):
    """A DIF file as SynCalc writes it."""
    out = [b'TABLE', b'0,1', b'""', b'VECTORS', b'0,%d' % vectors, b'""', b'TUPLES', b'0,%d' % len(groups),
           b'""', b'DATA', b'0,0', b'""']
    for g in groups:
        out += [b'-1,0', b'BOT']
        for it in g:
            if isinstance(it, str):
                out += [b'1,0', b'"' + it.encode() + b'"']
            else:
                out += [b'0,' + it, b'V']
    out += [b'-1,0', b'EOD']
    return b'\x9b'.join(out) + b'\x9b'


def items(b):
    """DIF bytes -> groups of items (labels as str, numbers as their text)."""
    L_ = b.split(b'\x9b')
    i = L_.index(b'DATA') + 3
    groups, g = [], None
    while i < len(L_) - 1:
        a, t = L_[i], L_[i + 1]
        i += 2
        if a == b'-1,0':
            if g is not None:
                groups.append(g)
            g = []
            if t == b'EOD':
                break
        elif a.startswith(b'0,'):
            g.append(a[2:])
        else:
            g.append(t.strip(b'"').decode())
    return groups


load('D1:DREF.SC')
s.check(val('B4') == 10000000009.5 or abs(val('B4') - 1e10) < 100, f'DREF loaded: B4 {val("B4")}')

# --- Save DIF: rows and columns, as SynCalc (with the values SynCalc writes after a DIF load)
cmd(DATA, 'S', 'R', *answer('A1:C4'), 0x0C, *answer('DR'), 0x0C)
ref = open(os.path.join(REF, 'SC_DADD.DIF'), 'rb').read()   # same cells, values in place
got = disk_file('DR.DIF')
s.check(got == ref, f'Save DIF R A1:C4 = SynCalc\'s file byte for byte\n{got!r}\n{ref!r}')
cols = items(ref)
rows = [list(x) for x in zip(*cols)]
cmd(DATA, 'S', 'C', *answer('A1:C4'), 0x0C, *answer('DC'), 0x0C)
exp = dif(rows, 3)
s.check(disk_file('DC.DIF') == exp and 'Saved the data as D1:DC.DIF' in status(),
        f'Save DIF C: one row per group, as SynCalc\'s DC.DIF: {status()!r}')
ref_c = open(os.path.join(REF, 'SC_DC.DIF'), 'rb').read()
s.check(ref_c.split(b'DATA')[0] == exp.split(b'DATA')[0], 'header as SynCalc\'s (VECTORS 3, TUPLES 4)')

# --- Save text: headings on and off, as SynCalc
cmd(DATA, 'T', *answer('A1:C4'), 0x0C, *answer('TX'), 0x0C)
got, ref = disk_file('TX.TXT'), open(os.path.join(REF, 'SC_TX.TXT'), 'rb').read()
s.check(got == ref, f'Save text with headings = SynCalc\'s file\n{got!r}\n{ref!r}')
m.ram[L['HEADS']] = 0
m.ram[L['RN_W']] = 0
cmd(DATA, 'T', *answer('A1:C4'), 0x0C, *answer('TXN'), 0x0C)
got, ref = disk_file('TXN.TXT'), open(os.path.join(REF, 'SC_TXN.TXT'), 'rb').read()
s.check(got == ref, f'Save text, headings off = SynCalc\'s file\n{got!r}\n{ref!r}')
m.ram[L['HEADS']] = 1
m.ram[L['RN_W']] = 4
cmd(DATA, 'T', *answer('A1:C6'), 0x0C, *answer('TXB'), 0x0C)
s.check(disk_file('TXB.TXT').split(b'\x9b')[5:7] == [b'  5', b'  6'], f'empty rows: just the number {disk_file("TXB.TXT")[-12:]!r}')
s.check(s.row(3)[4:7] == '   ' and 'NAME' in s.row(3), 'the sheet is drawn as before afterwards')

# --- Load DIF: overlay, order R and C
cmd(DATA, 'L', 'R', 'O', *answer('E10'), 0x0C, *answer('DR'), 0x0C)
s.check([val(x) for x in ('E10', 'E13', 'F10', 'F12', 'G10', 'G11', 'G12', 'G13')] ==
        ['NAME', 'LONG LABEL HERE', 12.5, 1e10, 25, None, 0.001, 0] and 'Loaded data from D1:DR.DIF' in status(),
        f'Load DIF R overlay at E10: the block as it was: {[val(x) for x in ("E10", "E13", "F10", "F12", "G10", "G11", "G12", "G13")]}, {status()!r}')
s.check(rec(5, 9)[3] == 7 and rec(5, 9)[10] == 0, 'numbers arrive as constants')
cmd(DATA, 'L', 'C', '0', *answer('E20'), 0x0C, *answer('DR'), 0x0C)
s.check([val(x) for x in ('E20', 'F20', 'H20', 'E21', 'F21', 'H21')] == ['NAME', 'X Y', 'LONG LABEL HERE', 12.5, -3, 1e10],
        f'Load DIF C (0 = overlay): each group across a row: {[val(x) for x in ("E20", "F20", "H20", "E21", "F21", "H21")]}')

# --- the operations: a 2 x 2 file by hand (R: groups are columns)
open(os.path.join(disk, 'OPS.DIF'), 'wb').write(dif([[b'10', 'LBL'], [b'4', '']], 2))


def setup():
    for a, t in (('J1', '5'), ('J2', 'X'), ('K2', '7')):
        go_cell(a)
        s.type(t)
        s.key(0x0C)
    go_cell('K1')
    s.key(0x74)                                   # Shift+Delete: K1 empty


def go_cell(a):
    import re
    mm = re.fullmatch(r'([A-Z]+)(\d+)', a)
    m.ram[L['SEL_ON']] = 0
    m.ram[L['PANE']], m.ram[L['PANE'] + 1] = syncalc.col_index(mm.group(1)), int(mm.group(2)) - 1
    s.press('up', 'down')
    m.ram[L['PANE']], m.ram[L['PANE'] + 1] = syncalc.col_index(mm.group(1)), int(mm.group(2)) - 1


for op, j1, k1 in (('+', 15, 4), ('-', -5, -4), ('*', 50, 0), ('/', 0.5, 0)):
    setup()
    cmd(DATA, 'L', 'R', op, *answer('J1'), 0x0C, *answer('OPS'), 0x0C)
    got = [val('J1'), val('J2'), val('K1'), val('K2')]
    s.check(got == [j1, 'LBL', k1, 7], f'Load DIF {op}: J1 5{op}10, J2 label replaced, K1 empty{op}4, K2 kept: {got}')

open(os.path.join(disk, 'ZERO.DIF'), 'wb').write(dif([[b'0']], 1))
cmd(DATA, 'L', 'R', '/', *answer('J1'), 0x0C, *answer('ZERO'), 0x0C)
s.check(val('J1') == 'E', f'Load DIF /: dividing by 0 gives E: J1 {val("J1")}')
cmd(GLOBAL, 'R')
s.check(val('J1') == 'E', f'and it stays E when recalculated: J1 {val("J1")}')

# --- / commands
expert_keys = lambda t: (m.ram.__setitem__(0x2FC, s.code['/']), None)


def expert(text):
    m.ram[0x2FC] = s.code['/']
    while m.ram[0x2FC] != 0xFF:
        vbxesim.step(m, cpu)
    for _ in range(200000):
        vbxesim.step(m, cpu)
    for ch in text:
        dkey(s.code[ch])
    m.ram[0x2FC] = 0x0C
    run_to_loop()


expert('LSDR A1:C4 D1:EX')
s.check(disk_file('EX.DIF') == disk_file('DR.DIF'), '/LSDR A1:C4 D1:EX')
expert('LST A1:C4 D1:EXT')
s.check(disk_file('EXT.TXT') == disk_file('TX.TXT'), '/LST A1:C4 D1:EXT')
expert('LLDR0 E30 D1:EX')
s.check(val('E30') == 'NAME' and val('F30') == 12.5, f'/LLDR0 E30 D1:EX: {val("E30")}, {val("F30")}')
expert('LDD D1:EX')
s.check(not os.path.exists(os.path.join(disk, 'EX.DIF')), '/LDD D1:EX deletes EX.DIF')
s.render(f'{outdir}/m8b.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
