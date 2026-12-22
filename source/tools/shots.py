"""Screenshots for the manual, from the simulator (the same screen the VBXE draws)."""
import os, sys, shutil
import vbxesim
from drive import Sheet

xex, lab, outdir = sys.argv[1:4]
os.makedirs(outdir, exist_ok=True)
disk = os.path.join(outdir, 'disk')
shutil.rmtree(disk, ignore_errors=True)
os.makedirs(os.path.join(disk, 'OLD'))
vbxesim.DISK_DIR = disk
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])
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
            if k > 3_000_000:
                return


def settle(n=300000):
    for _ in range(n):
        vbxesim.step(m, cpu)


def expert(text):
    m.ram[0x2FC] = s.code['/']
    while m.ram[0x2FC] != 0xFF:
        vbxesim.step(m, cpu)
    settle(200000)
    for ch in text:
        dkey(s.code[ch])
    m.ram[0x2FC] = 0x0C
    run_to_loop()


def put(a, text):
    expert('G' + a)
    s.type(text)
    s.key(0x0C)


def open_menu(index):
    m.ram[L['LAST_MENU']] = index
    m.hw[0xD01F] = 0x03
    run_to_loop()
    m.hw[0xD01F] = 0x07
    settle()


def move_to(x, y):
    for _ in range(200):
        dx = (x - v('MX')) * 4
        dy = (y - v('MY')) * 6
        if dx == 0 and dy == 0:
            return
        m.ram[L['MDX']] = max(-100, min(100, dx)) & 0xFF
        m.ram[L['MDY']] = max(-100, min(100, dy)) & 0xFF
        iterate()


def shot(name):
    s.render(os.path.join(outdir, name + '.png'))


# --- the budget sheet
expert('FW16 A')
expert('FW11 B:F')
for a, t in [('A1', 'QUARTERLY BUDGET'), ('B3', 'JAN'), ('C3', 'FEB'), ('D3', 'MAR'), ('E3', 'Q1 TOTAL'),
             ('A4', 'SALES'), ('B4', '4687'), ('C4', '8765'), ('D4', '6120'),
             ('A5', 'COST'), ('B5', '3276'), ('C5', '4367'), ('D5', '3980'),
             ('A6', 'PROFIT'), ('B6', '+B4-B5'), ('C6', '+C4-C5'), ('D6', '+D4-D5'),
             ('A8', 'MARGIN'), ('B8', '+B6/B4'), ('C8', '+C6/C4'), ('D8', '+D6/D4'),
             ('E4', '@SUM(B4:D4)'), ('E5', '@SUM(B5:D5)'), ('E6', '@SUM(B6:D6)'), ('E8', '+E6/E4'),
             ('A10', 'AVERAGE SALE'), ('B10', '@AVG(B4:D4)'), ('A11', 'BEST MONTH'), ('B11', '@MAX(B6:D6)')]:
    put(a, t)
expert('FR B3:E3')
expert('F$ B4:E6')
expert('F, B4:E6')
expert('F% B8:E8')
expert('FP1 B8:E8')
expert('F$ B10:B11')
expert('F, B10:B11')
save('D1:BUDGET')
save('D1:SALES')
save('D1:Q4PLAN')
expert('GE6')
shot('01_main')

# --- a menu
open_menu(2)                                      # Format
move_to(30, 3)
settle()
shot('02_menu')
m.ram[0x2FC] = 0x1C
run_to_loop()

# --- a dialog
open_menu(2)
dkey(s.code['J'])
settle()
shot('03_dialog')
m.ram[0x2FC] = 0x1C
run_to_loop()

# --- the file box
open_menu(0)
dkey(s.code['L'])
settle(600000)
shot('04_filebox')
m.ram[0x2FC] = 0x1C
run_to_loop()
settle()

# --- pointing at cells: typing a formula in B12
expert('GB12')
s.type('@SUM(')
s.key(0x8E); s.key(0x8E); s.key(0x8E); s.key(0x8E)   # Ctrl+up x4: B8
s.key(0x8E); s.key(0x8E)                              # to B6
settle()
shot('05_pointing')
s.key(0x1C)

# --- labels: typing with Use labels
expert('U A3')
expert('GF4')
s.type('+FEB_SALES-JAN_SALES')
settle()
shot('06_labels')
s.key(0x1C)
expert('U')
m.ram[0x2FC] = 0x1C
run_to_loop()

# --- split window with titles
expert('GB4')
expert('TB')
expert('GB12')
expert('WHI')
expert('GB30')
shot('07_window')
expert('W')
expert('T')

# --- Help > Keys
open_menu(7)
dkey(s.code['K'])
settle(600000)
shot('08_keys')
m.ram[0x2FC] = 0x21
run_to_loop()

# --- About
open_menu(7)
dkey(s.code['A'])
settle(600000)
shot('09_about')
m.ram[0x2FC] = 0x21
run_to_loop()

# --- quit with changes
put('A13', 'NOTES')
m.ram[0x2FC] = 0x1C
vbxesim.step(m, cpu)
settle(800000)
shot('10_quit')
print('done', sorted(os.listdir(outdir)))
