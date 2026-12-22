"""Milestone 10 step 4: SynCalc's cell point mode. A new number or formula starts in point mode
(green): Ctrl+arrows move the sheet cursor and put the cell's address in the entry; the Atari key
switches to edit mode (teal: Ctrl+arrows move along the line) and back. Return on a filled cell
starts in edit mode. A click on a cell while typing a formula points at it; a click on the entry
line goes to edit mode."""
import sys, re
import vbxesim
from drive import Sheet
import syncalc

xex, lab, outdir = sys.argv[1:4]
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
LOOP = s.LOOP
CUP, CDOWN, CLEFT, CRIGHT, ATARI = 0x8E, 0x8F, 0x86, 0x87, 0x27


def v(n):
    return m.ram[L[n]]


def iterate(n=1):
    for _ in range(n):
        vbxesim.step(m, cpu)
        k = 0
        while cpu.pc != LOOP:
            vbxesim.step(m, cpu)
            k += 1
            assert k < 3_000_000, f'stuck at {cpu.pc:04X}'


def move_to(x, y):
    for _ in range(200):
        dx = (x - v('MX')) * 4
        dy = (y - v('MY')) * 6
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


def attr():
    return m.vram[0x1000 + 1 * 160 + 60 * 2 + 1]


def entry():
    return s.row(1)[:60].rstrip()


def cur():
    return v('CUR_C'), v('CUR_R')


def rec(c, r):
    ia = 0x10000 + r * 256 + c * 2
    p = m.vram[ia] | m.vram[ia + 1] << 8
    if not p:
        return None
    a = 0x20000 + p * 16
    return bytes(m.vram[a:a + 10 + (m.vram[a + 3] & 0x7F)])


def go(c, r):
    m.ram[L['CUR_C']], m.ram[L['CUR_R']] = c, r
    s.press('up', 'down') if r else s.press('down', 'up')
    m.ram[L['CUR_C']], m.ram[L['CUR_R']] = c, r
    s.press('right', 'left') if c else s.press('right', 'left')


def status():
    return s.row(23)[1:8]


m.ram[L['LAST_DIR']] = 0
go(1, 1); s.type('200'); s.key(0x0C)              # B2
go(1, 2); s.type('120'); s.key(0x0C)              # B3

# --- the manual's example: + then point at B2, - then point at B3
go(1, 3)                                          # B4
s.type('+')
s.check(attr() == L['ATTR_ENTRYV'] and 'Point' in status(), f'a new formula: green, Point ({attr():02X} {status()!r})')
s.key(CUP); s.key(CUP)
s.check(cur() == (1, 1) and entry().startswith(' B4:') and '+B2' in entry(),
        f'Ctrl+up twice: the cursor on B2, the entry {entry()!r}')
s.key(CLEFT)
s.check(cur() == (0, 1) and '+A2' in entry() and 'B2' not in entry(), f'another move replaces it: {entry()!r}')
s.key(CRIGHT)
s.type('-')
s.check(cur() == (1, 3) and '+B2-' in entry(), f'typing - : the cursor back on B4 ({cur()}) {entry()!r}')
s.key(CUP)
s.check(cur() == (1, 2) and '+B2-B3' in entry(), f'Ctrl+up: B3 {entry()!r}')
s.key(0x0C)
b = rec(1, 3)
s.check(b is not None and syncalc.detokenize(b[10:], 3, 1) == 'B2-B3' and float(syncalc.bcd_to_decimal(b[4:10])) == 80,
        'Return: B4 = +B2-B3 = 80, stored in B4')
s.check(cur() == (0, 3) and v('EDITING') == 0, f'and the cursor moves on from B4 in the last direction, left ({cur()})')

# --- the Atari key: edit mode (teal), Ctrl+left moves along the line; and back
go(3, 0)
s.type('+12')
s.key(ATARI)
s.check(attr() == L['ATTR_ENTRYE'] and 'Value' in status(), f'Atari key: teal, Value ({attr():02X})')
p = v('EPOS')
s.key(CLEFT)
s.check(v('EPOS') == p - 1 and cur() == (3, 0), 'edit mode: Ctrl+left moves the edit cursor, not the sheet cursor')
s.key(CUP)
s.check(cur() == (3, 0) and '+12' in entry(), 'edit mode: Ctrl+up does nothing')
s.key(ATARI)
s.check(attr() == L['ATTR_ENTRYV'], 'Atari key again: green')
s.key(0x1C)
s.check(v('EDITING') == 0 and cur() == (3, 0), 'Esc')

# --- Return on a formula: edit mode; Esc after pointing puts the cursor back
go(1, 3)
s.key(0x0C)
s.check(attr() == L['ATTR_ENTRYE'] and '+B2-B3' in entry(), f'Return on B4: teal, {entry()!r}')
s.key(ATARI)
s.key(CDOWN)
s.check(cur() == (1, 4), 'switched to point mode: Ctrl+down points')
s.key(0x1C)
s.check(cur() == (1, 3) and v('EDITING') == 0 and rec(1, 3) == b, 'Esc: the cursor back on B4, B4 unchanged')

# --- labels: Ctrl+arrows still move along the line
go(0, 6)
s.type('AB')
s.key(CLEFT)
s.check(attr() == L['ATTR_ENTRYL'] and v('EPOS') == 1 and cur() == (0, 6), 'a label: light blue, Ctrl+left on the line')
s.key(ATARI)
s.check(attr() == L['ATTR_ENTRYL'], 'the Atari key does nothing in a label')
s.key(0x1C)

# --- the mouse: a click on a cell points at it, a click on the entry line goes to edit mode
go(2, 7)                                          # C8
s.type('@SUM(')
click(10, 4)                                      # A2 (column A starts at x 4, row 2 at y 4)
s.check('@SUM(A2' in entry() and cur() == (0, 1), f'click on A2: {entry()!r}')
s.type(':')
s.check(cur() == (2, 7), 'typing : puts the cursor back on C8')
click(15, 5)                                      # B3
s.type(')')
s.key(0x0C)
b = rec(2, 7)
s.check(b is not None and syncalc.detokenize(b[10:], 7, 2) == '@SUM(A2:B3)', f'C8 = @SUM(A2:B3): {b and syncalc.detokenize(b[10:], 7, 2)}')
go(2, 8)
s.type('+1')
click(20, 1)                                      # the entry line
s.check(attr() == L['ATTR_ENTRYE'] and v('EDITING') == 1, 'a click on the entry line: edit mode (teal)')
s.key(0x1C)
s.render(f'{outdir}/m10d.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
