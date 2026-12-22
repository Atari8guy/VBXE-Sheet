"""Clicking on the entry line places the edit cursor; typing inserts there."""
import sys
import vbxesim
from drive import Sheet

xex, lab, outdir = sys.argv[1:4]
s = Sheet(xex, lab)
L, m, cpu = s.L, s.m, s.cpu
m.ram[L['LAST_DIR']] = 0
v = lambda k: m.ram[L[k]]
EDIT_X = 8


def iterate():
    vbxesim.step(m, cpu)
    while cpu.pc != s.LOOP:
        vbxesim.step(m, cpu)


def move_to(x, y):
    for _ in range(200):
        dx, dy = (x - v('MX')) * 4, (y - v('MY')) * 6
        if dx == 0 and dy == 0:
            return
        m.ram[L['MDX']] = max(-100, min(100, dx)) & 0xFF
        m.ram[L['MDY']] = max(-100, min(100, dy)) & 0xFF
        iterate()


def click(x, y, drag_to=None):
    move_to(x, y)
    m.hw[0xD011] = 0                              # button down (TRIG1)
    iterate()
    if drag_to:
        move_to(*drag_to)
    m.hw[0xD011] = 1
    iterate()


def entry():
    move_to(40, 12)                               # pointer out of the way before reading
    return s.row(1)[EDIT_X:68].rstrip()


s.enter('+A2+A3')                                 # A1, editing done
s.press('up')
m.ram[L['LAST_DIR']] = 0
click(EDIT_X + 3, 1)                              # not editing: starts editing, cursor before '+A3'
s.check(v('EDITING') == 1 and v('EPOS') == 3, f'click on the entry line opens the cell, cursor at 3 (epos {v("EPOS")})')
s.type('*2')
s.check(entry() == '+A2*2+A3', f'typing inserts at the cursor: {entry()!r}')
click(EDIT_X + 1, 1)                              # before 'A2'
s.press('bs')                                     # deletes the '+', text closes up
s.check(entry() == 'A2*2+A3' and v('EPOS') == 0, f'Backspace there deletes left of it: {entry()!r}')
s.type('(')
click(EDIT_X + 60, 1)                             # far right of the text: the end
s.check(v('EPOS') == v('ELEN'), f'click past the end: cursor after the last character ({v("EPOS")}/{v("ELEN")})')
s.type(')')
click(EDIT_X + 1, 1, drag_to=(EDIT_X + 5, 1))     # drag along the line
s.check(v('EPOS') == 5, f'dragging moves the cursor with the pointer (epos {v("EPOS")})')
click(3, 1)                                       # on the "A1:" part
s.check(v('EPOS') == 0, 'click left of the text: cursor at its start')
s.key(0x0C)
s.press('up')
s.check(v('EDITING') == 0 and entry() == '(A2*2+A3)', f'Return stores it: {entry()!r}')
s.render(f'{outdir}/m5_click.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
