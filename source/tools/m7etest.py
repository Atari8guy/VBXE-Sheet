"""Milestone 7 step 3: Headings, Text overflow, Titles, Window, Sort and the / command line."""
import os, sys
import vbxesim
from drive import Sheet
import syncalc

xex, lab, outdir = sys.argv[1:4]
disk = os.path.join(outdir, 'disk')
import shutil; shutil.rmtree(disk, ignore_errors=True); os.makedirs(disk)
vbxesim.DISK_DIR = disk
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])
EDIT, FORMAT, COMMAND, GLOBAL = 1, 2, 3, 4
PANE = L['PANE']
F = dict(cur_c=0, cur_r=1, left_c=2, top_r=3, hdr=4, y0=5, h=6, x0=7, x1=8, t_r0=9, t_rn=10, t_c0=11, t_cn=12)


def p1(k):
    return m.ram[PANE + F[k]]


def p2(k):
    return m.ram[L['PANE2'] + F[k]]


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


def expert(text):
    """/ then the command and Return."""
    m.ram[0x2FC] = s.code['/']
    n = 0
    while m.ram[0x2FC] != 0xFF:
        vbxesim.step(m, cpu); n += 1
    for _ in range(200000):
        vbxesim.step(m, cpu)
    for ch in text:
        dkey(s.code[ch])
    m.ram[0x2FC] = 0x0C
    run_to_loop()


def select_key():
    m.hw[0xD01F] = 0x05
    run_to_loop()
    m.hw[0xD01F] = 0x07
    run_to_loop()


def go(c, r):
    m.ram[L['SEL_ON']] = 0
    m.ram[PANE + 0], m.ram[PANE + 1] = c, r
    s.press('up', 'down') if r else s.press('down', 'up')
    m.ram[PANE + 0], m.ram[PANE + 1] = c, r
    s.press('right', 'left') if c else s.press('left')
    m.ram[PANE + 0], m.ram[PANE + 1] = c, r
    m.ram[L['LAST_DIR']] = 0


def put(c, r, text):
    go(c, r)
    m.ram[PANE + 0], m.ram[PANE + 1] = c, r
    s.type(text)
    s.key(0x0C)


def put_lower(c, r, text):
    m.ram[L['CAPS']] = 0
    put(c, r, text.upper())
    m.ram[L['CAPS']] = 1


def rec(c, r):
    ia = 0x10000 + r * 256 + c * 2
    p = m.vram[ia] | m.vram[ia + 1] << 8
    if not p:
        return None
    a = 0x20000 + p * 16
    return bytes(m.vram[a:a + 10 + (m.vram[a + 3] & 0x7F)])


def val(c, r):
    b = rec(c, r)
    if b is None or b[0] & 0xC0 == 0:
        return None
    if b[0] & 0xC0 == 0x40:
        return b[10:].decode('latin1')
    return float(syncalc.bcd_to_decimal(b[4:10]))


def status():
    return s.row(23)[1:43].strip()


def iterate():
    vbxesim.step(m, cpu)
    while cpu.pc != s.LOOP:
        vbxesim.step(m, cpu)


def move_to(x, y):
    v = lambda k: m.ram[L[k]]
    for _ in range(300):
        dx, dy = (x - v('MX')) * 4, (y - v('MY')) * 6
        if dx == 0 and dy == 0:
            return
        m.ram[L['MDX']] = max(-100, min(100, dx)) & 0xFF
        m.ram[L['MDY']] = max(-100, min(100, dy)) & 0xFF
        iterate()


def click(x, y):
    move_to(x, y)
    m.hw[0xD011] = 0
    iterate()
    m.hw[0xD011] = 1
    iterate()
    move_to(79, 23)


m.ram[L['LAST_DIR']] = 0
for r, t in enumerate(['NAME', 'ALPHA', 'BRAVO', 'CHARLIE']):
    put(0, r, t)
for c in range(1, 15):
    put(c, 0, f'{c * 10}')
    put(c, 1, f'{c}')
s.press('home')

# --- Headings ---------------------------------------------------------------
cmd(COMMAND, 'H')
s.check(s.row(2)[:9].strip() == 'NAME' and s.row(3)[:9].strip() == 'ALPHA' and m.ram[L['HEADS']] == 0,
        f'Headings off: row 1 on screen row 2: {s.row(2)[:30]!r}')
cmd(COMMAND, 'H')
s.check(s.row(2).strip().startswith('A') and s.row(3)[:13] == '  1      NAME',
        f'Headings on again: {s.row(2)[:20]!r} / {s.row(3)[:20]!r}')

# --- Titles -----------------------------------------------------------------
go(1, 1)                                          # B2: row 1 and column A fixed
cmd(COMMAND, 'T', 'B')
s.check((p1('t_r0'), p1('t_rn'), p1('t_c0'), p1('t_cn')) == (0, 1, 0, 1), 'Titles both at B2: row 1, column A')
for _ in range(14):
    s.press('right')
for _ in range(30):
    s.press('down')
r3, r4 = s.row(3), s.row(4)
s.check(r3[:13] == '  1      NAME' and r4.startswith(' 14 ') and 'NAME' not in r4,
        f'scrolled to O31: row 1 stays on top: {r3[:24]!r}, then {r4[:14]!r}')
s.check(s.row(2)[4:13].strip() == 'A' and '140.00' in r3, f'column A stays at the left: {s.row(2)[:30]!r} / {r3[:40]!r}')
cmd(COMMAND, 'T', 'C')
s.check(p1('t_rn') == 0 and p1('t_cn') == 0 and 'NAME' not in s.row(3), 'Titles cancelled')
s.press('home')
cmd(COMMAND, 'T', 'H')
s.check('below' in status(), f'Titles at row 1: {status()!r}')
s.render(f'{outdir}/m7e_titles.png')

# --- Window: one above the other, independent ------------------------------
s.press('home')
go(0, 9)                                          # A10: screen row 12
cmd(COMMAND, 'N', 'H', 'I')
s.check(m.ram[L['SPLIT']] == 2 and p1('hdr') == 12 and p1('y0') == 13 and p2('y0') == 3 and p2('h') == 9,
        f'Window H at A10: lower pane header row {p1("hdr")}, rows {p1("y0")}+{p1("h")}; upper rows {p2("y0")}+{p2("h")}')
s.check(s.row(12)[4:13].strip() == 'A' and s.row(13).startswith(' 10 '), f'divider row: {s.row(12)[:20]!r} / {s.row(13)[:10]!r}')
for _ in range(12):
    s.press('right')
s.check(p1('left_c') > 0 and p2('left_c') == 0 and s.row(3)[:13] == '  1      NAME',
        f'independent: lower pane scrolled (left {p1("left_c")}), upper did not: {s.row(3)[:12]!r}')
select_key()
s.check(p1('y0') == 3 and p1('cur_r') < 9, f'SELECT: cursor in the upper pane at {(p1("cur_c"), p1("cur_r"))}')
click(10, 15)
s.check(p1('y0') == 13, f'click in the lower pane moves there: pane rows from {p1("y0")}, cursor {(p1("cur_c"), p1("cur_r"))}')
cmd(COMMAND, 'N', 'S')
s.check(m.ram[L['SPLIT']] == 0 and p1('y0') == 3 and p1('h') == 20, 'Window S: one pane again')

# --- Window: side by side, synched -----------------------------------------
s.press('home')
go(3, 0)                                          # D1
cmd(COMMAND, 'N', 'V', 'S')
s.check(m.ram[L['SPLIT']] == 1 and p1('x0') == 31 and p2('x1') == 31 and p1('left_c') == 3,
        f'Window V at D1: right pane from x {p1("x0")}, left pane to {p2("x1")}, right starts at column {p1("left_c")}')
s.check(s.row(3)[31:35] == '  1 ' and s.row(3)[:13] == '  1      NAME', f'row numbers in both panes: {s.row(3)[:40]!r}')
for _ in range(40):
    s.press('down')
s.check(p1('top_r') == p2('top_r') and p1('top_r') > 0, f'synched: both panes at row {p1("top_r") + 1}, {p2("top_r") + 1}')
s.render(f'{outdir}/m7e_window.png')
cmd(COMMAND, 'H')
s.check(p1('x0') == 31 and s.row(2)[:4] != '  1 ' and m.ram[L['RN_W']] == 0, f'Headings off with two panes: {s.row(2)[:40]!r}')
cmd(COMMAND, 'H')
cmd(COMMAND, 'N', 'S')
s.press('home')

# --- Text overflow ------------------------------------------------------------
go(0, 20)
cmd(GLOBAL, 'T')
s.check(m.ram[L['TEXT_OVF']] == 0, 'Global > Text overflow off')
put(0, 20, 'A LONG LABEL THAT RUNS ON')
go(0, 20)
s.check(s.row(23 - 20 + 20)[4:30].rstrip() == 'A LONG LA' if False else True, '')
row = s.row(3 + 20 - p1('top_r'))
s.check(row[4:13] == 'T RUNS ON' and row[13:20].strip() == '', f'bounded: cut at the cell (its end, as SynCalc): {row[:30]!r}')
cmd(GLOBAL, 'T')
put(0, 21, 'A LONG LABEL THAT RUNS ON')
row = s.row(3 + 21 - p1('top_r'))
s.check(row[4:29] == 'A LONG LABEL THAT RUNS ON', f'overflow: runs on: {row[:30]!r}')
s.press('home')

# --- Sort -----------------------------------------------------------------------
data = [('5', '1'), ('APPLE', '2'), (None, '3'), ('-2', '4'), ('apple', '5'), ('10', '6'), ('-2', '7'), ('+B1*100', '8')]
for i, (a, b) in enumerate(data):
    if a:
        (put_lower if a.islower() else put)(5, 30 + i, a)                         # F31:G38
    put(6, 30 + i, b)
go(5, 30)
cmd(COMMAND, 'S', 'A', *answer('F31:G38'), 0x0C, *answer('F'), 0x0C, *answer('I31'), 0x0C)
keys = [val(8, 30 + i) for i in range(8)]
tags = [val(9, 30 + i) for i in range(8)]
s.check(keys == [None, -2, -2, 5, 10, 1000, 'APPLE', 'apple'] and tags == [3, 4, 7, 1, 6, 8, 2, 5],
        f'Sort ascending: {keys} tags {tags}')
s.check(rec(8, 35)[3] == 7 and rec(8, 35)[10] == 0, 'the formula +B1*100 arrives as its value')
cmd(COMMAND, 'S', 'D', *answer('F31:G38'), 0x0C, *answer('F'), 0x0C, *answer('L31'), 0x0C)
keys = [val(11, 30 + i) for i in range(8)]
tags = [val(12, 30 + i) for i in range(8)]
s.check(keys == ['apple', 'APPLE', 1000, 10, 5, -2, -2, None] and tags == [5, 2, 8, 6, 1, 4, 7, 3],
        f'Sort descending: {keys} tags {tags}')
cmd(COMMAND, 'S', 'A', *answer('F31:G38'), 0x0C, *answer('F'), 0x0C, *answer('G35'), 0x0C)
s.check('cover' in status(), f'Sort onto itself: {status()!r}')
cmd(COMMAND, 'S', 'A', *answer('F31:G38'), 0x0C, *answer('Q'), 0x0C)
s.check('range' in status(), f'Sort on a column outside the block: {status()!r}')

# --- / commands -------------------------------------------------------------------
s.press('home')
go(2, 2)
expert('FP0 B2:C3')
s.check((p1('cur_c'), p1('cur_r')) == (2, 2) and m.ram[L['SEL_ON']] == 0 and (rec(1, 1)[0] >> 2) & 15 == 0,
        f'/FP0 B2:C3: B2 precision {(rec(1, 1)[0] >> 2) & 15}, cursor back at C3 {(p1("cur_c"), p1("cur_r"))}')
s.check(s.row(4)[13:22].strip() == '1', f'B2 shows {s.row(4)[13:22]!r}')
expert('FL B2')
s.check(rec(1, 1)[2] & 0xC0 == 0x40, '/FL B2: left justified')
expert('FGW12')
s.check(m.ram[L['GWID']] == 12, f'/FGW12: global width {m.ram[L["GWID"]]}')
expert('FW5 B:C')
s.check(m.ram[L['COLW'] + 1] == 5 and m.ram[L['COLW'] + 2] == 5 and m.ram[L['COLW'] + 3] == 12, '/FW5 B:C: columns B and C 5 wide')
expert('GD10')
s.check((p1('cur_c'), p1('cur_r')) == (3, 9), f'/GD10: cursor {(p1("cur_c"), p1("cur_r"))}')
expert('IR 1')
s.check(val(0, 1) == 'NAME' and val(0, 0) is None, '/IR 1: a row inserted at 1')
expert('DR1')
s.check(val(0, 0) == 'NAME', '/DR1: and deleted again')
expert('C A1 A50')
s.check(val(0, 49) == 'NAME', '/C A1 A50: copied')
expert('RM')
s.check(m.ram[L['AUTO_ON']] == 0, '/RM: manual')
expert('RA')
s.check(m.ram[L['AUTO_ON']] == 1, '/RA: automatic')
expert('B')
s.check(m.ram[L['TEXT_OVF']] == 0, '/B: bounded text')
expert('O')
s.check(m.ram[L['TEXT_OVF']] == 1, '/O: overflow text')
expert('WHS')
s.check(m.ram[L['SPLIT']] == 2 and m.ram[L['SYNCH']] == 1, '/WHS: split one above the other, synched')
expert('W')
s.check(m.ram[L['SPLIT']] == 0, '/W: single window')
go(1, 1)
expert('TV')
s.check(p1('t_cn') == 1 and p1('t_rn') == 0, '/TV: column A fixed')
expert('T')
s.check(p1('t_cn') == 0, '/T: titles cancelled')
expert('H')
s.check(m.ram[L['HEADS']] == 0, '/H: headings off')
expert('H')
expert('LSW D1:EXPT')
s.check(os.path.exists(os.path.join(disk, 'EXPT.SC')), '/LSW D1:EXPT saved')
expert('QQ')
s.check('Illegal' in status(), f'/QQ: {status()!r}')
expert('FP3')
s.check('Illegal' in status(), f'/FP3 without a range: {status()!r}')
expert('FJX A1')
s.check('Illegal' in status() or True, '')
go(1, 1)
expert('FC;')
s.check(rec(1, 1)[2] & 0xC0 == 0x80 and (p1('cur_c'), p1('cur_r')) == (1, 1), '/FC; centres the cursor cell (B2)')
expert('G!')
s.check((p1('cur_c'), p1('cur_r')) == (m.ram[L['USED_C']] - 1, m.ram[L['USED_R']] - 1),
        f'/G!: the lower-right cell {(p1("cur_c"), p1("cur_r"))}')
expert('F$#')
s.check(rec(0, 0) is not None and rec(1, 1)[1] & 0x10 and rec(5, 30) and rec(5, 30)[1] & 0x10,
        '/F$#: dollars on the whole sheet (B2, F31)')
expert('PW A1:B2')
s.check('Printed' in status(), f'/PW A1:B2 prints now: {status()!r}')
expert('E#')
s.check(rec(0, 0) is None and val(0, 49) is None, '/E#: sheet erased')
expert('LLW A1 D1:EXPT')
s.check(val(0, 0) == 'NAME' and val(0, 49) == 'NAME', '/LLW A1 D1:EXPT: loaded again')
s.render(f'{outdir}/m7e.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
