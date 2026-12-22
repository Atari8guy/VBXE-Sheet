"""Milestone 3 test: typing labels and numbers, editing, erasing, and a store stress test."""
import sys
import vbxesim
from vbxesim import step

xex, lab, outdir = sys.argv[1:4]
L = {}
for line in open(lab):
    p = line.split()
    if len(p) == 3:
        L[p[2]] = int(p[1], 16)
LOOP = L['MAIN.LOOP']

m, cpu, steps = vbxesim.run(xex, LOOP, max_steps=6_000_000, shflok=0x40)
assert cpu.pc == LOOP, f'did not reach main loop ({cpu.pc:04X})'
print('start-up instructions (incl. clearing the 64K index):', steps)

# keycode tables from the program itself
KT_LO = [m.ram[L['KT_LO'] + i] for i in range(64)]
KT_SH = [m.ram[L['KT_SH'] + i] for i in range(64)]
CODE = {}
for k in range(64):
    if KT_SH[k] != 0xFF:
        CODE.setdefault(chr(KT_SH[k]), k | 0x40)
    if KT_LO[k] != 0xFF:
        c = chr(KT_LO[k])
        CODE[c.upper() if c.isalpha() else c] = k   # caps lock is on at start
NAMED = {'ret': 0x0C, 'esc': 0x1C, 'up': 0x8E, 'down': 0x8F, 'left': 0x86, 'right': 0x87,
         'bs': 0x34, 'sdel': 0x74, 'home': 0x76}


def key(code):
    m.ram[0x2FC] = code
    step(m, cpu)
    n = 0
    while not (cpu.pc == LOOP and m.ram[0x2FC] == 0xFF and n > 0):
        step(m, cpu)
        n += 1
        assert n < 3_000_000, f'stuck at {cpu.pc:04X}'


def type_(text):
    for ch in text:
        key(CODE[ch])


def press(*names):
    for nme in names:
        key(NAMED[nme])


def rd(lbl, n=1):
    a = L[lbl]
    return m.ram[a] if n == 1 else m.ram[a] | m.ram[a + 1] << 8


def screen_row(r):
    """Text of screen row r, from VRAM (internal codes -> ASCII)."""
    out = ''
    for c in range(80):
        ch = m.vram[0x1000 + r * 160 + c * 2] & 0x7F
        a = ch + 0x20 if ch < 0x40 else (ch - 0x40 if ch < 0x60 else ch)
        out += chr(a) if 32 <= a < 127 else '?'
    return out


def snap(name, note):
    vbxesim.render(m, f'{outdir}/{name}.png')
    print(f'--- {name}: {note}  (Free {rd("FREE_K", 2)}K)')


snap('m3_0', 'start')
type_('SALES'); press('ret')
type_('COST'); press('ret')
press('up', 'up', 'right')                                   # B1, direction now right
press('down'); press('up')                                   # direction: up... reset to down below
press('down'); press('up')
# enter a column of numbers going down
for v in ['1234.5', '-17.25', '.5', '1E+21', '0', '123.456', '-0.001', '99.995']:
    type_(v)
    press('ret')
    if v == '1234.5':
        press('up', 'down')                                  # make 'down' the last direction
press('home')
for _ in range(9):
    press('down')                                            # A10
type_('THIS IS A LONG LABEL THAT OVERFLOWS INTO EMPTY CELLS'); press('ret')
type_('"123'); press('ret')                                  # quoted: label "123"
type_('+A1'); press('ret')                                   # a formula (milestone 5): stored
msg = screen_row(23)[1:43].strip()
snap('m3_1', 'after typing')
for r in range(3, 16):
    print(screen_row(r))
print('status message for +A1:', repr(msg))

# edit B1: Return opens it, append 0, store
press('home', 'right')
press('ret')
edit_line = screen_row(1)
type_('0'); press('ret')
press('home', 'down')                                       # A2 -> erase
press('sdel')
snap('m3_2', 'edited B1, erased A2')
print('entry line while editing B1:', repr(edit_line.rstrip()))
for r in range(3, 6):
    print(screen_row(r))

# --- store stress test: call cell_put / cell_erase directly ---------------
def call(lbl):
    sp0 = cpu.sp
    cpu.sp = (cpu.sp - 2) & 0xFF
    m.ram[0x100 + ((cpu.sp + 1) & 0xFF)] = 0xFF
    m.ram[0x100 + ((cpu.sp + 2) & 0xFF)] = 0x05             # returns to $0600
    cpu.pc = L[lbl]
    n = 0
    while cpu.pc != 0x0600:
        step(m, cpu)
        n += 1
        assert n < 2_000_000
    cpu.sp = sp0
    return cpu.p & 1                                         # carry


free0 = rd('FREE_PARAS', 2)
cb = L['CELLBUF']
stored = []
for r in range(255):
    for c in range(128):
        m.ram[cb:cb + 4] = bytes([0x48, 0, 0, 127])          # biggest label: 9 paragraphs
        m.ram[cb + 10:cb + 10 + 127] = bytes((r * 7 + c + i) % 26 + 65 for i in range(127))
        m.ram[L['ST_C']], m.ram[L['ST_R']] = c, r
        if call('CELL_PUT'):
            break
        stored.append((c, r))
    else:
        continue
    break
full_free = rd('FREE_PARAS', 2)
print(f'stress: stored {len(stored)} max-size cells until full; free paragraphs {free0} -> {full_free}')
# check a sample read back correctly
bad = 0
for (c, r) in stored[::97]:
    m.ram[L['ST_C']], m.ram[L['ST_R']] = c, r
    call('CELL_GET')
    want = bytes((r * 7 + c + i) % 26 + 65 for i in range(127))
    bad += bytes(m.ram[cb + 10:cb + 137]) != want
print(f'stress: {len(stored[::97])} sampled cells read back, {bad} wrong')
for (c, r) in stored:
    m.ram[L['ST_C']], m.ram[L['ST_R']] = c, r
    call('CELL_ERASE')
after = rd('FREE_PARAS', 2)
print(f'stress: erased all; free paragraphs {after} (lost to bank-end padding: {free0 - after})')
n2 = 0
for (c, r) in stored:
    m.ram[cb:cb + 4] = bytes([0x48, 0, 0, 127])
    m.ram[L['ST_C']], m.ram[L['ST_R']] = c, r
    if call('CELL_PUT'):
        break
    n2 += 1
print(f'stress: refilled {n2} cells from the free lists (expected {len(stored)})')
