"""Milestone 10 step 1: Command > Use labels and /U - formulas typed with labels (JAN_SALES),
as in SynCalc's manual p. 90 (the SALES / COST / PROFIT example)."""
import os, sys, re, shutil
import vbxesim
from drive import Sheet
import syncalc

xex, lab, outdir = sys.argv[1:4]
disk = os.path.join(outdir, 'disk')
shutil.rmtree(disk, ignore_errors=True)
os.makedirs(disk)
vbxesim.DISK_DIR = disk
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])
COMMAND, GLOBAL = 3, 4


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


def status():
    return s.row(23)[1:43].strip()


def rec(c, r):
    ia = 0x10000 + r * 256 + c * 2
    p = m.vram[ia] | m.vram[ia + 1] << 8
    if not p:
        return None
    a = 0x20000 + p * 16
    return bytes(m.vram[a:a + 10 + (m.vram[a + 3] & 0x7F)])


def addr(a):
    mm = re.fullmatch(r'([A-Z]+)(\d+)', a)
    return syncalc.col_index(mm.group(1)), int(mm.group(2)) - 1


def val(a):
    b = rec(*addr(a))
    if b is None:
        return None
    if b[2] & 0x20:
        return 'E'
    return float(syncalc.bcd_to_decimal(b[4:10]))


def text(a):
    c, r = addr(a)
    b = rec(c, r)
    if b is None:
        return None
    if b[0] & 0xC0 == 0x40:
        return b[10:].decode('latin1')
    return syncalc.detokenize(b[10:], r, c)


def go(a):
    c, r = addr(a)
    m.ram[L['CUR_C']], m.ram[L['CUR_R']] = c, r
    m.ram[L['SEL_ON']] = 0
    s.press('up', 'down') if r else s.press('down', 'up')
    m.ram[L['CUR_C']], m.ram[L['CUR_R']] = c, r


def put(a, t):
    go(a)
    s.type(t)
    s.key(0x0C)


def expert(t):
    m.ram[0x2FC] = s.code['/']
    while m.ram[0x2FC] != 0xFF:
        vbxesim.step(m, cpu)
    for _ in range(200000):
        vbxesim.step(m, cpu)
    for ch in t:
        dkey(s.code[ch])
    m.ram[0x2FC] = 0x0C
    run_to_loop()


# the manual's example
for a, t in [('A2', 'SALES'), ('A3', 'COST'), ('A4', 'PROFIT'), ('B1', 'JAN'), ('C1', 'FEB'),
             ('B2', '4687'), ('C2', '8765'), ('B3', '3276'), ('C3', '4367')]:
    put(a, t)

# before Use labels, a label reference is a syntax error
go('B4')
s.type('+JAN_SALES')
s.key(0x0C)
s.check(s.v('EDITING') and 'Syntax error' in status(), f'no labels yet: {status()!r}')
s.key(0x1C)                                       # Esc

go('D5')
cmd(COMMAND, 'U', *answer('A1'), 0x0C)
s.check((s.v('LBL_ON'), s.v('LBL_C'), s.v('LBL_R')) == (1, 0, 0), 'Command > Use labels A1')
s.check(status().startswith('Labels: Column A, Row 1'), f'status: {status()!r}')

put('B4', '+JAN_SALES-JAN_COST')
s.check(val('B4') == 1411 and text('B4') == 'B2-B3', f'B4 = JAN_SALES-JAN_COST: {val("B4")} {text("B4")!r}')
go('C4')
s.key(0x3C)                                       # Caps: small letters
s.type('+FEB_SALES-FEB_COST')
s.check('feb_sales' in s.row(1), f'typed in small letters: {s.row(1)[:30]!r}')
s.key(0x3C)
s.key(0x0C)
s.check(val('C4') == 4398 and text('C4') == 'B2-B3'.replace('B', 'C'), f'small letters: {val("C4")} {text("C4")!r}')
put('D4', '@SUM(JAN_PROFIT:FEB_PROFIT)*2')
s.check(val('D4') == 2 * (1411 + 4398) and text('D4') == '@SUM(B4:C4)*2', f'a range: {val("D4")} {text("D4")!r}')
put('D2', '+[FEB_SALES]+1')
s.check(val('D2') == 8766 and text('D2') == '[C2]+1', f'absolute: {val("D2")} {text("D2")!r}')

# Return on a cell shows addresses, as SynCalc does
go('B4')
s.key(0x0C)
s.check('B2-B3' in s.row(1), f'editing shows addresses: {s.row(1)[:40]!r}')
s.key(0x1C)

# a label that is not there: a message, still editing, the entry as typed
go('B6')
s.type('+MAR_SALES')
s.key(0x0C)
s.check(s.v('EDITING') and 'Label not found' in status() and 'MAR_SALES' in s.row(1),
        f'unknown label: {status()!r} {s.row(1)[:30]!r}')
s.key(0x1C)
s.check(rec(*addr('B6')) is None, 'nothing stored')

# a label entry is still a label
put('B7', 'JAN_SALES')
s.check(text('B7') == 'JAN_SALES', 'a label is not touched')

# labels with spaces round them, and a digit in them
put('E1', ' Q1 ')
put('E3', '+Q1_SALES*2')
s.check(val('E3') == 0 and text('E3') == 'E2*2', f'Q1_SALES (label " Q1 "): {text("E3")!r}')

# /U: another label cell; an empty answer turns labels off
put('G10', 'X')
put('H9', 'Y')
put('H10', '5')
expert('U G9')
s.check((s.v('LBL_ON'), s.v('LBL_C'), s.v('LBL_R')) == (1, 6, 8), f'/U G9: {s.v("LBL_C")},{s.v("LBL_R")}')
put('H12', '+Y_X+1')
s.check(val('H12') == 6 and text('H12') == 'H10+1', f'+Y_X+1 with labels at G9: {text("H12")!r}')
cmd(COMMAND, 'U', 0x76, 0x0C)
s.check(s.v('LBL_ON') == 0 and 'Labels off' in status(), f'empty answer: {status()!r}')

# Global > Erase sheet turns them off too
cmd(COMMAND, 'U', *answer('A1'), 0x0C)
s.check(s.v('LBL_ON') == 1, 'on again')
cmd(GLOBAL, 'E', 'Y')
s.check(s.v('LBL_ON') == 0, 'Erase sheet: labels off')
s.render(f'{outdir}/m10a.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
