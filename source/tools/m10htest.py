"""Added for Version 1.0 (AtariAge requests): Data > Save CSV, and Options > Mouse in port 1 (kept in the
settings file). Usage: m10htest.py xex lab outdir"""
import os, sys, shutil
import vbxesim
from drive import Sheet

xex, lab, outdir = sys.argv[1:4]
disk = os.path.join(outdir, 'disk')
shutil.rmtree(disk, ignore_errors=True)
os.makedirs(disk)
vbxesim.DISK_DIR = disk
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
prelude = open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0] \
    .split("s = Sheet(xex, lab)")[1].split('def status')[0]
exec(prelude)
DATA, OPTIONS = 5, 6


def run_to_loop2(limit=80_000_000):
    vbxesim.step(m, cpu)
    n = 0
    while cpu.pc != s.LOOP:
        vbxesim.step(m, cpu)
        n += 1
        assert n < limit, f'stuck at {cpu.pc:04X}'


def wait(n=400000):
    for _ in range(n):
        vbxesim.step(m, cpu)


def open_menu(index):
    m.ram[L['LAST_MENU']] = index
    m.hw[0xD01F] = 0x03
    run_to_loop2()
    m.hw[0xD01F] = 0x07
    run_to_loop2()


def cmd(index, *keys):
    open_menu(index)
    for k in keys[:-1]:
        dkey(k if isinstance(k, int) else s.code[k])
    k = keys[-1]
    m.ram[0x2FC] = k if isinstance(k, int) else s.code[k]
    run_to_loop2()


def status():
    return s.row(23)[1:43].strip()


def put(a, text):
    m.ram[0x2FC] = s.code['/']
    while m.ram[0x2FC] != 0xFF:
        vbxesim.step(m, cpu)
    wait(200000)
    for ch in 'G' + a:
        dkey(s.code[ch])
    m.ram[0x2FC] = 0x0C
    run_to_loop2()
    s.type(text)
    s.key(0x0C)


# ---------------------------------------------------------------- CSV
for a, t in [('A1', 'ITEM'), ('B1', 'QTY'), ('C1', 'PRICE'), ('D1', 'NOTE'),
             ('A2', 'APPLES'), ('B2', '12'), ('C2', '.5'), ('D2', 'SAY "HI", OK'),
             ('A3', 'PEARS'), ('B3', '3'), ('C3', '1234567.891'),
             ('A4', 'TOTAL'), ('B4', '@SUM(B2:B3)'), ('C4', '+B2*C2+B3*C3'), ('D4', '1/0'),
             ('A5', 'BIG'), ('B5', '1E20'), ('C5', '-.001'), ('D5', '2/3')]:
    put(a, t)
open_menu(DATA)
s.check('Save CSV...' in ''.join(s.row(r) for r in range(1, 8)), 'Data menu lists Save CSV...')
dkey(s.code['C'])
wait()
s.check('Save which cells as CSV?' in ''.join(s.row(r) for r in range(8, 14)), 'Save CSV asks the range')
dkey(0x76)
for ch in 'A1:D5':
    dkey(s.code[ch])
dkey(0x0C)
wait()
s.check('Save the CSV as:' in s.row(4), f'the file box: {s.row(4)[10:40]!r}')
dkey(0x76)
for ch in 'FRUIT':
    dkey(s.code[ch])
m.ram[0x2FC] = 0x0C
run_to_loop2()
path = os.path.join(disk, 'FRUIT.CSV')
s.check(os.path.exists(path) and 'Saved CSV as D1:FRUIT.CSV' in status(), f'saved: {status()!r}')
got = open(path, 'rb').read() if os.path.exists(path) else b''
want = (b'"ITEM","QTY","PRICE","NOTE"\r\n'
        b'"APPLES",12,.5,"SAY ""HI"", OK"\r\n'          # (.5: the OS's text, read fine everywhere)
        b'"PEARS",3,1234567.89,\r\n'                      # (as stored: ten digits from the 01)
        b'"TOTAL",15,3703709.67,#VALUE!\r\n'
        b'"BIG",1E+20,-1.0E-03,.6666666666\r\n')
s.check(got == want, f'the file:\n{got.decode("latin1")}\nwanted:\n{want.decode("latin1")}')
import csv, io
rows = list(csv.reader(io.StringIO(got.decode('latin1'))))
s.check(rows[1][3] == 'SAY "HI", OK' and float(rows[3][2]) == 3703709.67 and len(rows) == 5 and all(len(r) == 4 for r in rows),
        f'a CSV reader reads it back: {rows}')
def csv_box(rng):
    open_menu(DATA)
    dkey(s.code['C'])
    wait()
    dkey(0x76)
    for ch in rng:
        dkey(s.code[ch])
    dkey(0x0C)
    wait()


# one blank cell: an empty line
csv_box('B6')
dkey(0x76)
for ch in 'ONE':
    dkey(s.code[ch])
m.ram[0x2FC] = 0x0C
run_to_loop2()
s.check(open(os.path.join(disk, 'ONE.CSV'), 'rb').read() == b'\r\n', 'a blank cell: an empty line')
# Save CSV over a file asks; the file box lists only .CSV files
open(os.path.join(disk, 'NOTES.TXT'), 'w').write('x')
csv_box('A1')
names = ''.join(s.row(r) for r in range(6, 17))
s.check('FRUIT.CSV' in names and 'ONE.CSV' in names and 'NOTES' not in names, f'only .CSV files listed: {names.split()}')
dkey(0x76)
for ch in 'FRUIT':
    dkey(s.code[ch])
dkey(0x0C)
wait()
s.check('Replace this file?' in ''.join(s.row(r) for r in range(8, 15)), 'saving over FRUIT.CSV asks first')
m.ram[0x2FC] = s.code['N']
run_to_loop2()
s.check(open(path, 'rb').read() == want, 'N: the file is kept')
# a disk error is reported
csv_box('A1')
dkey(0x76)
for ch in 'D2:NO>X':
    dkey(s.code[ch])
m.ram[0x2FC] = 0x0C
run_to_loop2()
s.check('CSV not saved: disk error' in status() or 'error' in status().lower(), f'a missing folder: {status()!r}')

# ---------------------------------------------------------------- mouse port
sh = L['MOUSE_IRQ.SH']
btn = L['MOUSE_POLL.BTN']
s.check(list(m.ram[sh:sh + 4]) == [0x4A] * 4 and m.ram[btn + 1] == 0x11, 'port 2 at the start (LSRs, TRIG1)')
open_menu(OPTIONS)
drop = ''.join(s.row(r) for r in range(1, 8))
s.check('Mouse: Port 2' in drop and 'Printer codes: Epson' in drop and ' Off' not in drop,
        'Options shows Printer codes: Epson and Mouse: Port 2')
s.render(f'{outdir}/m10h_options.png')
m.ram[0x2FC] = s.code['M']
run_to_loop2()
s.check(m.ram[L['MOUSE_P1']] == 1 and list(m.ram[sh:sh + 4]) == [0xEA] * 4 and m.ram[btn + 1] == 0x10,
        f'Mouse in port 1: NOPs, TRIG0 ({[hex(b) for b in m.ram[sh:sh + 4]]}, {hex(m.ram[btn + 1])})')
open_menu(OPTIONS)
m.ram[0x2FC] = s.code['P']
run_to_loop2()
open_menu(OPTIONS)
drop = ''.join(s.row(r) for r in range(1, 8))
s.check('Mouse: Port 1' in drop and 'Printer codes: Atari' in drop, 'the menu now shows Mouse: Port 1, Printer codes: Atari')
s.render(f'{outdir}/m10h_options2.png')
m.ram[0x2FC] = s.code['P']                         # (printer back to Epson)
run_to_loop2()
open_menu(OPTIONS)
m.ram[0x2FC] = 0x1C
run_to_loop2()


def irq(porta):
    m.hw[0xD300] = porta
    sp = cpu.sp
    for b in (0x06, 0x00, 0x30, 0x55):
        m.ram[0x100 + cpu.sp] = b
        cpu.sp = (cpu.sp - 1) & 0xFF
    pc = cpu.pc
    cpu.pc = L['MOUSE_IRQ']
    while cpu.pc != 0x0600:
        vbxesim.step(m, cpu)
    cpu.pc = pc
    assert cpu.sp == sp


m.ram[L['MDX']] = m.ram[L['MDY']] = 0
m.ram[L['MOX']] = m.ram[L['MOY']] = 0
for q in [0b01, 0b11, 0b10, 0b00] * 2:             # X lines of port 1 (bits 0-1): 8 steps
    irq(0xF0 | q)
for q in [0b01, 0b11, 0b10, 0b00]:                 # port 2 lines moving: ignored now
    irq(0x0F | q << 4)
s.check(m.ram[L['MDX']] == 256 - 8 and m.ram[L['MDY']] == 0, f'port 1 lines decoded: X {m.ram[L["MDX"]] - 256}, port 2 ignored')
m.ram[L['MDX']] = 0
m.hw[0xD300] = 0xFF
m.hw[0xD010] = 0                                   # port 1 button
wait(100000)
s.check(m.ram[L['M_BTN']] == 1, 'the port 1 button (TRIG0) is read')
m.hw[0xD010] = 1
wait(100000)
m.hw[0xD011] = 0                                   # port 2 button: not
wait(100000)
s.check(m.ram[L['M_BTN']] == 0, 'the port 2 button is not')
m.hw[0xD011] = 1
wait(100000)

# saved in the settings, read back at start-up
cmd(OPTIONS, 'S')
cfg = os.path.join(disk, 'VBXESHT.CFG')
data = open(cfg, 'rb').read()
s.check(len(data) == 53 and data[:5] == b'VBXS\x02' and data[52] == 1, f'settings file: version 2, port byte 1 ({len(data)} bytes)')
s2 = Sheet(xex, lab)
s2.ok = s.ok
s, m, cpu, L = s2, s2.m, s2.cpu, s2.L
exec(prelude)
s.check(m.ram[L['MOUSE_P1']] == 1 and list(m.ram[sh:sh + 4]) == [0xEA] * 4 and m.ram[btn + 1] == 0x10,
        'start-up with the file: mouse in port 1')
cmd(OPTIONS, 'M')
s.check(m.ram[L['MOUSE_P1']] == 0 and list(m.ram[sh:sh + 4]) == [0x4A] * 4 and m.ram[btn + 1] == 0x11, 'Off again: port 2')
# a version 1 file (52 bytes, from earlier builds): still read, mouse in port 2
v1 = bytearray(data[:52])
v1[4] = 1
v1[5] = 0                                          # key click off, to see it was read
open(cfg, 'wb').write(bytes(v1))
s3 = Sheet(xex, lab)
s3.ok = s.ok
s, m, cpu, L = s3, s3.m, s3.cpu, s3.L
s.check(m.ram[L['CLICK_ON']] == 0 and m.ram[L['MOUSE_P1']] == 0 and list(m.ram[sh:sh + 4]) == [0x4A] * 4,
        'an earlier settings file is still read (click off), mouse in port 2')
print('ALL PASS' if s.ok else 'SOME FAILED')
