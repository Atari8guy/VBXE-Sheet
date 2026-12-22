"""Milestone 4 test: mouse decoding, pointer, menus by keyboard and mouse, selection."""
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
m, cpu, _ = vbxesim.run(xex, LOOP, max_steps=6_000_000)
assert cpu.pc == LOOP
ok = True


def check(cond, what):
    global ok
    print(('PASS ' if cond else 'FAIL ') + what)
    ok &= bool(cond)


def v(lbl):
    return m.ram[L[lbl]]


def iterate(n=1):
    """Run n passes of the main loop."""
    for _ in range(n):
        step(m, cpu)
        k = 0
        while cpu.pc != LOOP:
            step(m, cpu)
            k += 1
            assert k < 3_000_000, f'stuck at {cpu.pc:04X}'


def key(code):
    m.ram[0x2FC] = code
    iterate()
    while m.ram[0x2FC] != 0xFF:
        iterate()


def option():
    m.hw[0xD01F] = 0x03
    iterate()
    m.hw[0xD01F] = 0x07
    iterate()


def move_to(x, y):
    """Feed mouse counts as the interrupt would, until the pointer is at (x, y)."""
    for _ in range(200):
        dx = (x - v('MX')) * 4
        dy = (y - v('MY')) * 6
        if dx == 0 and dy == 0:
            return
        m.ram[L['MDX']] = max(-100, min(100, dx)) & 0xFF
        m.ram[L['MDY']] = max(-100, min(100, dy)) & 0xFF
        iterate()


def click(x, y, release_at=None):
    move_to(x, y)
    m.hw[0xD011] = 0
    iterate()
    if release_at:
        move_to(*release_at)
    m.hw[0xD011] = 1
    iterate()


def row(r):
    o = ''
    for c in range(80):
        ch = m.vram[0x1000 + r * 160 + c * 2] & 0x7F
        a = ch + 0x20 if ch < 0x40 else (ch - 0x40 if ch < 0x60 else ch)
        o += chr(a) if 32 <= a < 127 else '#'
    return o


def attr(x, y):
    return m.vram[0x1000 + y * 160 + x * 2 + 1]


# --- 1. quadrature decoding in the interrupt handler ----------------------
def irq(porta):
    m.hw[0xD300] = porta
    sp = cpu.sp
    for b in (0x06, 0x00, 0x30, 0x55):      # return $0600, P, then A as the OS pushes
        m.ram[0x100 + cpu.sp] = b
        cpu.sp = (cpu.sp - 1) & 0xFF
    pc = cpu.pc
    cpu.pc = L['MOUSE_IRQ']
    while cpu.pc != 0x0600:
        step(m, cpu)
    cpu.pc = pc
    assert cpu.sp == sp


saved = (m.ram[L['MDX']], m.ram[L['MDY']], m.ram[L['MOX']], m.ram[L['MOY']])
m.ram[L['MDX']] = m.ram[L['MDY']] = 0
m.ram[L['MOX']] = m.ram[L['MOY']] = 0
seq = [0b00, 0b01, 0b11, 0b10] * 3              # X lines: 12 steps one way
for s_ in seq[1:] + [0b00]:
    irq(0x0F | s_ << 4)
dx = m.ram[L['MDX']]
for s_ in [0b10, 0b11, 0b01, 0b00] * 2:          # 8 steps back
    irq(0x0F | s_ << 4)
dx2 = m.ram[L['MDX']]
for s_ in [0b01, 0b11, 0b10, 0b00]:              # Y lines (bits 2-3): 4 steps
    irq(0x0F | (s_ << 6))
s8 = lambda b: b - 256 if b > 127 else b
print(f'quadrature: X {s8(dx)} then {s8(dx2)}, Y {s8(m.ram[L["MDY"]])}')
check(dx == 256 - 12 and dx2 == 256 - 4 and m.ram[L['MDY']] == 256 - 4,
      'port 2 lines decoded, both axes reversed: X -12 then -4, Y -4')
m.ram[L['MDX']] = m.ram[L['MDY']] = 0
m.hw[0xD300] = 0xFF
iterate()

# --- 2. pointer -------------------------------------------------------------
check(v('PTR_VIS') == 0, 'no pointer until the mouse is used')
move_to(10, 5)
check((v('MX'), v('MY')) == (10, 5) and attr(10, 5) == 0x91 and m.vram[0x1000 + 5 * 160 + 20] == 0xFF,
      'pointer follows the mouse: cell 10,5 shows the arrow glyph in the arrow-on-cell colours')
glyph = bytes(m.vram[0x800 + 0xFF * 8:0x800 + 0x100 * 8])
check(glyph == bytes([0x80, 0xC0, 0xE0, 0xF0, 0xF8, 0xE0, 0xB0, 0x18]), 'arrow glyph built in the font (over a blank cell)')
move_to(30, 9)
check(attr(10, 5) == 0x81 and m.vram[0x1000 + 5 * 160 + 20] == 0x00 and attr(30, 9) == 0x91, 'old cell restored when the pointer moves')

# --- 3. menus from the keyboard ----------------------------------------------
option()
check(v('MENU_OPEN') == 0 and v('MENU_SEL') == 0, 'OPTION opens the File menu with the first item highlighted')
vbxesim.render(m, f'{outdir}/m4_file.png')
for _ in range(6):
    key(0x07)                                     # right x6 -> Options
check(v('MENU_OPEN') == 6, 'right arrow moves along the bar to Options')
vbxesim.render(m, f'{outdir}/m4_options.png')
c0 = v('CLICK_ON')
key(0x0C)
check(v('MENU_OPEN') == 0xFF and v('CLICK_ON') == 1 - c0, 'Return on Key click toggles it and closes the menu')
check(row(2)[4:20].split() == ['A', 'B'] and row(1).startswith(' A1:'), 'screen under the dropdown restored')
option(); key(0x06); key(0x06); key(0x1C)        # left, left (wraps), Esc
check(v('MENU_OPEN') == 0xFF, 'Esc closes the menu')
key(0x85)
check(v('CLICK_ON') == c0, 'Ctrl+K toggles key click back')

# --- 4. menus with the mouse -------------------------------------------------
click(39, 0)                                      # Data title (its items come later)
check(v('MENU_OPEN') == 5, 'click on Data opens it')
vbxesim.render(m, f'{outdir}/m4_format.png')
key(0x1C)
click(22, 0)                                      # Command
move_to(24, 9)                                    # an item (Use labels): its dialog
m.hw[0xD011] = 0
iterate()
m.hw[0xD011] = 1
for _ in range(400000):
    vbxesim.step(m, cpu)
check(v('MENU_OPEN') == 0xFF and any('Use the labels in the Column and Row' in row(r) for r in range(8, 13)), 'a click on an item runs it')
m.ram[0x2FC] = 0x1C                               # Esc: the dialog closes
iterate()
click(54, 0)                                      # Help
check(v('MENU_OPEN') == 7, 'click on Help opens it')
key(0x1C)
click(22, 0)                                      # Command
click(70, 15)                                     # on the sheet, away from the dropdown
check(v('MENU_OPEN') == 0xFF, 'clicking outside the menu closes it')
# --- 5. typing, then click and drag on the sheet -----------------------------
key(0x76); key(0x8F); key(0x8E)                  # home, down, up: last direction = up
key(0x8F); key(0x8E)
key(0x76); key(0x8F); key(0x8E)
m.ram[L['LAST_DIR']] = 0                          # enter going down
for code in (0x1F, 0x0C, 0x1E, 0x0C, 0x1A, 0x0C):  # 1 Ret 2 Ret 3 Ret down column A
    key(code)
click(5, 3)                                       # A1
check((v('CUR_C'), v('CUR_R')) == (0, 0), 'click on A1 moves the cursor there')
move_to(15, 3)
click(15, 4)                                      # B2
check((v('CUR_C'), v('CUR_R')) == (1, 1) and v('SEL_ON') == 0, 'click on B2 moves the cursor, no selection')
m.hw[0xD011] = 0                                  # press on A1 and drag to B3
move_to(5, 3)
iterate()
move_to(14, 5)
m.hw[0xD011] = 1
iterate()
print('A1..A3 before:', [row(r)[4:13].strip() for r in (3, 4, 5)])
check(v('SEL_ON') == 1 and (v('SEL_C'), v('SEL_R'), v('CUR_C'), v('CUR_R')) == (0, 0, 1, 2),
      'drag from A1 to B3 selects A1:B3')
check(attr(4, 4) == 0x8C and attr(13, 3) == 0x8C, 'selected cells shown in the range colour')
vbxesim.render(m, f'{outdir}/m4_range.png')
key(0x74)                                         # Shift+Delete
check(v('SEL_ON') == 0 and row(3)[4:13].strip() == '' and row(5)[4:13].strip() == '', 'Shift+Delete erases the range')
check(v('FREE_PARAS') | v('FREE_PARAS') == v('FREE_PARAS') and m.ram[L['FREE_PARAS']] | m.ram[L['FREE_PARAS']+1] << 8 == 0x5FFF, 'all memory free again after erasing')

# --- 6. arrow over text keeps the text visible around it ---------------------
key(0x76)
key(0x3F); key(0x0C)                              # 'A' in A1
move_to(10, 3)                                    # pointer on A1's last column, letter A at col 12? (right-justified -> col 12)
move_to(12, 3)
g = bytes(m.vram[0x800 + 0xFF * 8:0x800 + 0x100 * 8])
fa = bytes(m.vram[0x800 + 0x21 * 8:0x800 + 0x22 * 8])     # internal 'A'
want = bytes((fa[i] & [0x1F, 0x0F, 7, 3, 3, 3, 3, 3][i]) | [0x80, 0xC0, 0xE0, 0xF0, 0xF8, 0xE0, 0xB0, 0x18][i] for i in range(8))
check(g == want, 'arrow over a letter: letter kept, arrow and its gap drawn on top')

# --- 7. quit asks first --------------------------------------------------------
def run_steps(n):
    for _ in range(n):
        step(m, cpu)

def until_loop():
    step(m, cpu)
    k = 0
    while cpu.pc != LOOP:
        step(m, cpu); k += 1
        assert k < 3_000_000

m.ram[L['DIRTY']] = 0                             # (saved: the Yes / No box; m8atest has the other)
m.ram[0x2FC] = 0x1C; run_steps(300000)
check('Quit to DOS?' in row(9) and 'Yes' in row(12) and 'No' in row(12), 'Esc shows the Quit to DOS? box')
vbxesim.render(m, f'{outdir}/m4_quit.png')
m.ram[0x2FC] = 0x23; until_loop()                 # N
check(v('QUIT_FLAG') == 0 and 'Quit' not in row(9), 'N: back to the sheet, box gone')
m.ram[0x2FC] = 0x1C; run_steps(300000)
m.ram[0x2FC] = 0x0C; until_loop()                 # Return = No (default)
check(v('QUIT_FLAG') == 0, 'Return on the default (No) does not quit')
m.ram[0x2FC] = 0x1C; run_steps(300000)
m.ram[0x2FC] = 0x1C; until_loop()                 # Esc again = No
check(v('QUIT_FLAG') == 0, 'Esc in the box does not quit')
m.ram[0x2FC] = 0x1C; run_steps(300000)            # click No
m.ram[L['MX']], m.ram[L['MY']] = 44, 12
m.hw[0xD011] = 0; run_steps(100000); m.hw[0xD011] = 1; until_loop()
check(v('QUIT_FLAG') == 0, 'clicking No does not quit')
m.ram[0x2FC] = 0x1C; run_steps(300000)
m.ram[0x2FC] = 0x2B; until_loop()                 # Y
check(v('QUIT_FLAG') == 1, 'Y quits')
print('ALL PASS' if ok else 'SOME FAILED')
