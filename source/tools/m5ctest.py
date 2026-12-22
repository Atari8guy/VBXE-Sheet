"""Milestone 5 step 2: recalc order, manual recalc, START, Force, Help > Speed test."""
import math
import sys
import vbxesim
from drive import Sheet
import syncalc

xex, lab, outdir = sys.argv[1:4]
s = Sheet(xex, lab)
L, m, cpu = s.L, s.m, s.cpu


def nav(*keys):
    s.press(*keys)
    m.ram[L['LAST_DIR']] = 0


def iterate(n=1):
    for _ in range(n):
        vbxesim.step(m, cpu)
        k = 0
        while cpu.pc != s.LOOP:
            vbxesim.step(m, cpu)
            k += 1
            assert k < 200_000_000, f'stuck at {cpu.pc:04X}'


def console(value):
    """Hold a console key (CONSOL bits low) for one pass of the main loop."""
    m.hw[0xD01F] = value
    iterate()
    m.hw[0xD01F] = 0x07
    iterate()


def menu(moves, letter):
    m.ram[L['LAST_MENU']] = 0                     # the menus open where they were last used
    console(0x03)                                 # OPTION opens the menus
    for k in moves:
        s.press(k)
    s.key(s.code[letter], limit=2_000_000_000)


def rec(c, r):
    ia = 0x10000 + r * 256 + c * 2
    return 0x20000 + (m.vram[ia] | m.vram[ia + 1] << 8) * 16


def val(c, r):
    a = rec(c, r)
    if m.vram[a + 2] & 0x20:
        return 'E'
    return float(syncalc.bcd_to_decimal(bytes(m.vram[a + 4:a + 10])))


A, B, C = 0, 1, 2
nav('right')
s.enter('5')                                      # B1
nav('home', 'down')
s.enter('+B1*2')                                  # A2
nav('home', 'right', 'right')
s.enter('+A2')                                    # C1 refers to a later row
s.check(val(C, 0) == 10, f'C1 = +A2 = {val(C, 0)}')
nav('home', 'right')
s.enter('7')
s.check(val(A, 1) == 14 and val(C, 0) == 14, f'by columns, B1 = 7: A2 = {val(A, 1)}, C1 = {val(C, 0)}')
s.check('Order: Cols' in s.row(23), 'status line shows Order: Cols')

GLOBAL = ['right'] * 4
menu(GLOBAL, 'B')                                 # Global > By rows
s.check(s.v('BY_ROWS') == 1 and 'Order: Rows' in s.row(23), 'Global > By rows: on, status shows Order: Rows')
nav('home', 'right')
s.enter('9')
s.check(val(A, 1) == 18 and val(C, 0) == 14,
        f'by rows, B1 = 9: C1 (row 1) is worked out before A2, so C1 = {val(C, 0)} (old), A2 = {val(A, 1)}')
console(0x06)                                     # START
s.check(val(C, 0) == 18, f'START recalculates: C1 = {val(C, 0)}')

menu(GLOBAL, 'A')                                 # Global > Auto recalc off
s.check(s.v('AUTO_ON') == 0 and 'Recalc: Manual' in s.row(23), 'Global > Auto recalc: off, status shows Manual')
nav('home', 'right')
s.enter('1')
s.check(val(A, 1) == 18, f'manual: B1 = 1 does not recalculate (A2 = {val(A, 1)})')
menu(GLOBAL, 'R')                                 # Global > Recalc now
s.check(val(A, 1) == 2 and val(C, 0) == 18, f'Recalc now: A2 = {val(A, 1)}, C1 = {val(C, 0)} (rows order)')
menu(GLOBAL, 'R')
s.check(val(C, 0) == 2, f'Recalc now again: C1 = {val(C, 0)}')

m.vram[rec(A, 1) + 2] |= 0x08                     # protect A2's value (Format > Protect is milestone 7)
nav('home', 'right')
s.enter('3')
menu(GLOBAL, 'R')
s.check(val(A, 1) == 2, f'protected value: Recalc leaves A2 = {val(A, 1)}')
menu(GLOBAL, 'O')                                 # Global > Force recalc
s.check(val(A, 1) == 6, f'Force recalc: A2 = {val(A, 1)}')
menu(GLOBAL, 'B')
menu(GLOBAL, 'A')
s.check(s.v('BY_ROWS') == 0 and s.v('AUTO_ON') == 1 and 'Recalc: Auto  Order: Cols' in s.row(23),
        'both options back: Auto, Cols')

m.ram[L['LAST_MENU']] = 0
console(0x03)                                     # dropdown shows the states
for k in GLOBAL:
    s.press(k)
drop = '\n'.join(s.row(r) for r in range(2, 12))
s.check('Auto recalc On' in drop and 'By rows Off' in drop, 'Global menu shows Auto recalc On, By rows Off')
s.render(f'{outdir}/m5_global.png')
s.press('esc')

# --- Help > Speed test on an empty sheet ------------------------------------
first = s
t = Sheet(xex, lab)
s, m, cpu, L = t, t.m, t.cpu, t.L
menu(['left'], 'S')                               # Help is left of File
s.check('Speed test: ' in s.row(23) and 'frames =' in s.row(23), 'Speed test: ' + s.row(23).strip())
ok = True
for r in (0, 99, 149, 199):
    a = r + 1
    b = a * 2 + 1
    c = b / 3 - a
    d = math.sqrt(a)
    e = a + b + c + d
    f = e * 1.05
    g = f if a > 100 else -f
    h = g * g
    i = (a + b + c + d + e + f + g + h) / 8
    j = i - 1
    for col, want in enumerate((a, b, c, d, e, f, g, h, i, j)):
        got = val(col, r)
        if got == 'E' or not math.isclose(got, want, rel_tol=1e-7):
            ok = False
            print(f'   row {r + 1} col {col}: {got} want {want}')
s.check(ok, 'Speed test sheet: rows 1, 100, 150, 200 hold the right values')

# one more recalc (START) with the floating point calls counted
counts = {}
for addr, fn in list(vbxesim.HOOKS.items()):
    def wrap(m_, c_, fn=fn, addr=addr):
        counts[addr] = counts.get(addr, 0) + 1
        fn(m_, c_)
    vbxesim.HOOKS[addr] = wrap
c0 = cpu.processorCycles
console(0x06)
own = cpu.processorCycles - c0
NAMES = {0xDA66: 'FADD', 0xDA60: 'FSUB', 0xDADB: 'FMUL', 0xDB28: 'FDIV', 0xDD89: 'FLD0R', 0xDD98: 'FLD1R',
         0xDDA7: 'FST0R', 0xDDB6: 'FMOVE', 0xDA44: 'ZFR0', 0xD9AA: 'IFP', 0xD9D2: 'FPI', 0xDDC0: 'EXP',
         0xDDCC: 'EXP10', 0xDECD: 'LOG', 0xDED1: 'LOG10', 0xD800: 'AFP', 0xD8E6: 'FASC'}
# rough cycle costs of the Atari OS math pack routines (averages; they vary with the digits)
COST = {'FADD': 900, 'FSUB': 900, 'FMUL': 3800, 'FDIV': 6500, 'FLD0R': 80, 'FLD1R': 80, 'FST0R': 80,
        'FMOVE': 80, 'ZFR0': 60, 'IFP': 1400, 'FPI': 1500, 'EXP': 20000, 'EXP10': 18000, 'LOG': 25000,
        'LOG10': 27000, 'AFP': 2000, 'FASC': 2500}
fp = sum(COST[NAMES[a]] * n for a, n in counts.items())
print('   floating point calls in one recalc:', ', '.join(f'{NAMES[a]} {n}' for a, n in sorted(counts.items(), key=lambda x: -x[1])))
hz = 1.79e6 * 0.7                                 # about 30% of cycles go to ANTIC/refresh
print(f'   own code {own:,} cycles + OS floating point about {fp:,} cycles')
print(f'   estimate: {(own + fp) / hz:.1f} s on NTSC (the Speed test item measures the real time)')
s.render(f'{outdir}/m5_speed.png')
print('ALL PASS' if first.ok and t.ok else 'SOME FAILED')
