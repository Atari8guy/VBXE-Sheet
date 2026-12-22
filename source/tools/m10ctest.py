"""Milestone 10 step 3: the entry line's colour while typing (light blue for a label, light green
for a number or formula, as SynCalc colours its entry windows), and dragging past the edge of the
sheet scrolls it."""
import sys
import vbxesim
from drive import Sheet

xex, lab, outdir = sys.argv[1:4]
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
LOOP = s.LOOP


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


def frames(n):
    """Run the main loop for about n frames with the pointer still."""
    t0 = cpu.processorCycles
    while cpu.processorCycles - t0 < n * vbxesim.FRAME_CYCLES:
        iterate()


def attr(x, y):
    return m.vram[0x1000 + y * 160 + x * 2 + 1]


# --- entry line colours
s.check(attr(40, 1) == L['ATTR_ENTRY'], 'not typing: the usual entry-line colour')
s.type('A')
s.check(attr(40, 1) == L['ATTR_ENTRYL'], f'typing a label: light blue ({attr(40, 1):02X})')
s.key(0x1C)
s.check(attr(40, 1) == L['ATTR_ENTRY'], 'Esc: back to the usual colour')
s.type('+')
s.check(attr(40, 1) == L['ATTR_ENTRYV'], f'typing a formula: light green ({attr(40, 1):02X})')
s.type('1')
s.key(0x0C)
s.check(attr(40, 1) == L['ATTR_ENTRY'] and v('EDITING') == 0, 'entered: the usual colour')
s.press('up')
s.key(0x0C)                                       # Return: edit the number
s.check(attr(40, 1) == L['ATTR_ENTRYE'], 'editing a number (Return): teal, edit mode')
s.key(0x1C)
s.type('"5')
s.check(attr(40, 1) == L['ATTR_ENTRYL'], 'a label typed with a quote: light blue')
s.key(0x1C)
s.render(f'{outdir}/m10c_entry.png')

# --- drag past the bottom: the sheet scrolls down, the selection grows
s.press('home')
move_to(10, 5)                                    # B3
m.hw[0xD011] = 0                                  # press
iterate()
s.check((v('CUR_C'), v('CUR_R')) == (0, 2) or (v('CUR_C'), v('CUR_R'))[1] == 2, f'press at row 3: {v("CUR_C")},{v("CUR_R")}')
c0 = v('CUR_C')
move_to(10, 23)                                   # onto the status line, button held
frames(60)
r = v('CUR_R')
s.check(r > 25 and v('TOP_R') > 5 and v('SEL_ON') == 1, f'held below the sheet for a second: row {r + 1}, top {v("TOP_R") + 1}')
frames(20)
s.check(v('CUR_R') > r, 'still scrolling while held')
move_to(10, 12)                                   # back inside: no more scrolling
r = v('CUR_R')
frames(20)
s.check(v('CUR_R') == r or v('CUR_R') < r, 'inside the sheet again: it stops')

# --- right, then up and left
move_to(79, 12)
frames(40)
s.check(v('CUR_C') > 8 and v('LEFT_C') > 0, f'at the right edge: column {v("CUR_C")}, left {v("LEFT_C")}')
move_to(2, 2)                                     # the corner of the headings: up and left
frames(400)
s.check((v('CUR_C'), v('CUR_R'), v('TOP_R'), v('LEFT_C')) == (0, 0, 0, 0), f'up-left to A1: {v("CUR_C")},{v("CUR_R")}')
m.hw[0xD011] = 1                                  # release
iterate()
s.check(v('DRAGGING') == 0 and v('SEL_ON') == 1 and (v('SEL_C'), v('SEL_R')) == (c0, 2),
        'released: the selection runs from where the drag began')
frames(20)
s.check((v('CUR_C'), v('CUR_R')) == (0, 0), 'no scrolling after the release')

# --- the pointer at the edge without a drag does nothing
s.press('right')
move_to(10, 23)
frames(30)
s.check(v('CUR_R') == 0, 'no drag: nothing scrolls')
s.render(f'{outdir}/m10c_drag.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
