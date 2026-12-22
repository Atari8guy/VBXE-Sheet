"""Screenshots for the manual, from the simulator (the same screen the VBXE draws)."""
import os, sys, shutil
import vbxesim
from drive import Sheet

xex, lab, outdir = sys.argv[1:4]
os.makedirs(outdir, exist_ok=True)
disk = os.path.join(outdir, 'disk')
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


def rtl(limit=40_000_000):
    vbxesim.step(m, cpu)
    n = 0
    while cpu.pc != LOOP and n < limit:
        vbxesim.step(m, cpu)
        n += 1
    if n >= limit:
        print('  (stopped waiting)', flush=True)


def expert(text):
    print('  /' + text, flush=True)
    m.ram[0x2FC] = s.code['/']
    while m.ram[0x2FC] != 0xFF:
        vbxesim.step(m, cpu)
    settle(200000)
    for ch in text:
        dkey(s.code[ch])
    m.ram[0x2FC] = 0x0C
    rtl()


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



load('D1:BUDGET')
print('loaded', flush=True)
# --- split window with titles
expert('GB10')
expert('WHI')
expert('GB31')
shot('07_window')
print('07', flush=True)
expert('W')

# --- Help > Keys
open_menu(7)
dkey(s.code['K'])
settle(600000)
shot('08_keys')
m.ram[0x2FC] = 0x21
rtl()
print('08', flush=True)

# --- About
open_menu(7)
dkey(s.code['A'])
settle(600000)
shot('09_about')
m.ram[0x2FC] = 0x21
rtl()
print('09', flush=True)

# --- quit with changes
expert('GA13')
s.type('NOTES')
s.key(0x0C)
m.ram[0x2FC] = 0x1C
vbxesim.step(m, cpu)
settle(800000)
shot('10_quit')
print('done', sorted(os.listdir(outdir)), flush=True)
