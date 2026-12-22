"""Milestone 8 step 3: Command > Print (the worksheet as on screen, or the contents), /PW and /PC,
and printer codes typed into labels (Shift+Esc, Ctrl+letter)."""
import os, sys, shutil
import vbxesim
from drive import Sheet

xex, lab, outdir = sys.argv[1:4]
REF = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'ref')
disk = os.path.join(outdir, 'disk')
shutil.rmtree(disk, ignore_errors=True)
os.makedirs(disk)
vbxesim.DISK_DIR = disk
shutil.copy(os.path.join(REF, 'DREF.SC'), disk)
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])
COMMAND = 3


def run_to_loop(limit=150_000_000):
    vbxesim.step(m, cpu)
    n = 0
    while cpu.pc != s.LOOP:
        vbxesim.step(m, cpu)
        n += 1
        assert n < limit, f'stuck at {cpu.pc:04X}'
    return n


def status():
    return s.row(23)[1:43].strip()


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
    return [0x76] + list(text)


def printed(fn):
    vbxesim.PRINTED.clear()
    fn()
    return bytes(vbxesim.PRINTED)


def expert(text):
    m.ram[0x2FC] = s.code['/']
    while m.ram[0x2FC] != 0xFF:
        vbxesim.step(m, cpu)
    for _ in range(200000):
        vbxesim.step(m, cpu)
    for ch in text:
        dkey(s.code[ch])
    m.ram[0x2FC] = 0x0C
    run_to_loop()


load('D1:DREF.SC')
tx = open(os.path.join(REF, 'SC_TX.TXT'), 'rb').read()
txn = open(os.path.join(REF, 'SC_TXN.TXT'), 'rb').read()

got = printed(lambda: cmd(COMMAND, 'P', 'W', *answer('A1:C4'), 0x0C, 'N'))
s.check(got == tx and status() == 'Printed', f'Print W A1:C4 = SynCalc\'s worksheet text: {status()!r}\n{got!r}')
m.ram[L['HEADS']] = 0
m.ram[L['RN_W']] = 0
got = printed(lambda: cmd(COMMAND, 'P', 'W', *answer('A1:C4'), 0x0C, 'N'))
s.check(got == txn, f'Print W, headings off\n{got!r}')
m.ram[L['HEADS']] = 1
m.ram[L['RN_W']] = 4

got = printed(lambda: cmd(COMMAND, 'P', 'C', *answer('A1:C4'), 0x0C, 'N'))
want = b'\x9b'.join([b'A1    NAME', b'B1    12.5', b'C1    +B1*2', b'A2    X Y', b'B2    -3', b'B3    1E+10',
                     b'C3    1.0E-03', b'A4    LONG LABEL HERE', b'B4    @SUM(B1:B3)', b'C4    1/0']) + b'\x9b'
s.check(got == want, f'Print C A1:C4: one line per cell, as typed\n{got!r}\n{want!r}')

got = printed(lambda: cmd(COMMAND, 'P', 'W', *answer('A1:C4'), 0x0C, 'S'))
s.check(got == b'\x0f' + tx + b'\x12', f'Print size S, Epson: SI first, DC2 at the end: {got[:3]!r} .. {got[-3:]!r}')
cmd(6, 'P')                                       # Options > Atari printer codes
s.check(m.ram[L['PRN_ATARI']] == 1, 'Options > Atari printer codes: On')
got = printed(lambda: cmd(COMMAND, 'P', 'C', *answer('A1:A1'), 0x0C, 'S'))
s.check(got == b'\x1b\x14A1    NAME\x9b\x1b\x13', f'Print size S, Atari codes: Esc 20 .. Esc 19: {got!r}')
cmd(6, 'P')
s.check(m.ram[L['PRN_ATARI']] == 0, 'and Off again')

vbxesim.PRINTER_READY = False
cmd(COMMAND, 'P', 'W', *answer('A1:C4'), 0x0C, 'N')
s.check('Printer error 138' in status(), f'printer off: {status()!r}')
vbxesim.PRINTER_READY = True

got = printed(lambda: expert('PW A1:C4'))
s.check(got == tx, '/PW A1:C4')
got = printed(lambda: expert('PC A1:B1'))
s.check(got == b'A1    NAME\x9bB1    12.5\x9b', f'/PC A1:B1: {got!r}')
got = printed(lambda: expert('PW#'))
s.check(got == tx, f'/PW# (the whole sheet): {got[:40]!r}')

# printer codes in a label: Shift+Esc and Ctrl+letter
m.ram[L['PANE']], m.ram[L['PANE'] + 1] = 0, 5
s.press('up', 'down')
m.ram[L['PANE']], m.ram[L['PANE'] + 1] = 0, 5
s.type('Z')
s.key(0x5C)                                       # Shift+Esc
s.key(0x88)                                       # Ctrl+O
s.key(0x0C)
got = printed(lambda: cmd(COMMAND, 'P', 'C', *answer('A6'), 0x0C, 'N'))
s.check(got == b'A6    Z\x1b\x0f\x9b', f'Shift+Esc and Ctrl+O typed into a label: {got!r}')
got = printed(lambda: cmd(COMMAND, 'P', 'W', *answer('A6'), 0x0C, 'N'))
s.check(b'Z\x1b\x0f' in got, f'and they reach the printer in the worksheet: {got!r}')
s.render(f'{outdir}/m8c.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
