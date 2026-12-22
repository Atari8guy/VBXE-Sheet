"""Milestone 7 step 2: Copy, Move, Insert and Delete through the Edit menu."""
import os, sys
import vbxesim
from drive import Sheet
import syncalc

xex, lab, outdir = sys.argv[1:4]
disk = os.path.join(outdir, 'disk'); os.makedirs(disk, exist_ok=True)
vbxesim.DISK_DIR = disk
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])
exec(open(os.path.join(os.path.dirname(__file__), 'm7btest.py')).read().split('def cmd(')[1].join(['def cmd(', ''])
     .split('def select(')[0]) if False else None
EDIT, COMMAND = 1, 3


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
    """Clear the line a dialog offers and type an answer (not Return)."""
    return [0x76] + list(text)


def rec(c, r):
    ia = 0x10000 + r * 256 + c * 2
    p = m.vram[ia] | m.vram[ia + 1] << 8
    if not p:
        return None
    a = 0x20000 + p * 16
    return bytes(m.vram[a:a + 10 + (m.vram[a + 3] & 0x7F)])


def addr(a):
    import re
    mm = re.fullmatch(r'([A-Z]+)(\d+)', a)
    return syncalc.col_index(mm.group(1)), int(mm.group(2)) - 1


def val(a):
    c, r = addr(a)
    b = rec(c, r)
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
    import re
    t = re.sub(r'\?REF\([^)]*\)', '???', syncalc.detokenize(b[10:], r, c))
    return t if t[0] in '0123456789.+-@([' else '+' + t   # as VBXE Sheet shows it


def put(a, t):
    c, r = addr(a)
    m.ram[L['CUR_C']], m.ram[L['CUR_R']] = c, r
    m.ram[L['SEL_ON']] = 0
    s.press('up', 'down') if r else s.press('down', 'up')
    m.ram[L['CUR_C']], m.ram[L['CUR_R']] = c, r
    s.type(t)
    s.key(0x0C)


def go(a):
    c, r = addr(a)
    m.ram[L['CUR_C']], m.ram[L['CUR_R']] = c, r
    m.ram[L['SEL_ON']] = 0


for i in range(1, 6):
    put(f'A{i}', str(i))
put('A7', '@SUM(A1:A5)')
put('B1', '+A1*10')
put('C1', '+[A1]*100')
put('F1', '+A2')
s.check(val('A7') == 15 and val('B1') == 10, f'set up: A7 {val("A7")}, B1 {val("B1")}')

# --- Copy -----------------------------------------------------------------
go('B1')
cmd(EDIT, 'C', 0x0C, *answer('B2:B5'), 0x0C)
s.check([val(f'B{i}') for i in range(1, 6)] == [10, 20, 30, 40, 50] and text('B5') == '+A5*10',
        f'Copy B1 to B2:B5: {[val(f"B{i}") for i in range(1, 6)]}, B5 = {text("B5")}')
go('C1')
cmd(EDIT, 'C', 0x0C, *answer('C2:C3'), 0x0C)
s.check(text('C3') == '[A1]*100' and val('C3') == 100, f'Copy keeps [absolute]: C3 = {text("C3")} = {val("C3")}')
go('A1')
cmd(EDIT, 'C', *answer('A1:B2'), 0x0C, *answer('D1'), 0x0C)
s.check(val('D1') == 1 and text('E2') == '+D2*10' and val('E2') == 20,
        f'Copy block A1:B2 to D1: D1 {val("D1")}, E2 {text("E2")} = {val("E2")}')

# --- Move -----------------------------------------------------------------
cmd(EDIT, 'M', *answer('D1:E2'), 0x0C, *answer('G10'), 0x0C)
s.check(val('G10') == 1 and text('H11') == '+G11*10' and val('H11') == 20 and rec(3, 0) is None and rec(4, 1) is None,
        f'Move D1:E2 to G10: G10 {val("G10")}, H11 {text("H11")} = {val("H11")}, D1 and E2 empty')
cmd(EDIT, 'M', *answer('G10:H11'), 0x0C, *answer('H10'), 0x0C)
s.check(val('H10') == 1 and val('I11') is not None and rec(6, 9) is None,
        f'Move overlapping (G10:H11 to H10): H10 {val("H10")}, I11 {text("I11")}, G10 empty')

# --- Insert and Delete rows ---------------------------------------------
go('A3')
cmd(EDIT, 'I', 'R', 0x0C)
s.check(text('A8') == '@SUM(A1:A6)' and val('A8') == 15 and rec(0, 2) is None and val('A4') == 3,
        f'Insert row 3: A8 = {text("A8")} = {val("A8")}, row 3 empty, A4 = {val("A4")}')
s.check(text('B4') == '+A4*10' and val('B4') == 30 and text('C4') == '[A1]*100',
        f'           B4 = {text("B4")} = {val("B4")}, C4 = {text("C4")}')
cmd(EDIT, 'D', 'R', *answer('3'), 0x0C)
s.check(text('A7') == '@SUM(A1:A5)' and val('A7') == 15, f'Delete row 3: A7 = {text("A7")} = {val("A7")}')
cmd(EDIT, 'D', 'R', *answer('2'), 0x0C)
s.check(text('A6') == '@SUM(A1:A4)' and val('A6') == 13, f'Delete row 2: A6 = {text("A6")} = {val("A6")}')
s.check(text('F1') == '+???' and val('F1') == 'E', f'           F1 (was +A2) = {text("F1")}, shows {val("F1")}')
s.press('home')
s.check(s.row(3)[4 + 9 * 5:4 + 9 * 6] == ' ' + '?' * 8, f'           F1 on screen: {s.row(3)[4 + 45:4 + 54]!r}')

# --- Insert and Delete columns ------------------------------------------
m.ram[L['COLW']] = 12
go('A1')
cmd(EDIT, 'I', 'C', 0x0C)
s.check(text('B6') == '@SUM(B1:B4)' and val('B6') == 13 and rec(0, 0) is None,
        f'Insert column A: B6 = {text("B6")} = {val("B6")}, column A empty')
s.check(m.ram[L['COLW']] == s.v('GWID') and m.ram[L['COLW'] + 1] == 12,
        f'           widths: A {m.ram[L["COLW"]]}, B {m.ram[L["COLW"] + 1]}')
s.check(text('C1') == '+B1*10' and val('C1') == 10 and text('D1') == '[B1]*100',
        f'           C1 = {text("C1")}, D1 = {text("D1")}')
cmd(EDIT, 'D', 'C', *answer('B'), 0x0C)
s.check(text('B1') == '+???*10' and val('B1') == 'E', f'Delete column B (the data): B1 = {text("B1")} ({val("B1")})')
cmd(EDIT, 'D', 'C', *answer('A'), 0x0C)
s.check(text('A1') == '+???*10' and m.ram[L['COLW']] == s.v('GWID'), f'Delete column A: A1 = {text("A1")}')

# --- bad answers ------------------------------------------------------------
cmd(EDIT, 'C', *answer('Q9Q'), 0x0C)
s.check('Not a cell' in s.row(23), f'Copy from Q9Q: {s.row(23)[1:40].strip()!r}')
s.render(f'{outdir}/m7c.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
