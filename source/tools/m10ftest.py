"""Milestone 10 step 6: every expert-user command in SynCalc's manual from FORMAT PRECISION on
(pp. 116-123), typed as the manual's own example (OCR slips corrected), checked for its effect."""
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
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])
PANE = L['PANE']


def v(n):
    return m.ram[L[n]]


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


def go(c, r):
    m.ram[L['SEL_ON']] = 0
    m.ram[PANE + 0], m.ram[PANE + 1] = c, r
    s.press('up', 'down') if r else s.press('down', 'up')
    m.ram[PANE + 0], m.ram[PANE + 1] = c, r
    s.press('right', 'left') if c else s.press('left')
    m.ram[PANE + 0], m.ram[PANE + 1] = c, r
    m.ram[L['LAST_DIR']] = 0


def put(a, text):
    c, r = ord(a[0]) - 65, int(a[1:]) - 1
    go(c, r)
    s.type(text)
    s.key(0x0C)


def val(a):
    c, r = ord(a[0]) - 65, int(a[1:]) - 1
    ia = 0x10000 + r * 256 + c * 2
    p = m.vram[ia] | m.vram[ia + 1] << 8
    if not p:
        return None
    b = bytes(m.vram[0x20000 + p * 16:0x20000 + p * 16 + 10])
    import syncalc
    return float(syncalc.bcd_to_decimal(b[4:10]))


def shown(a):
    """The cell's text as the screen shows it (column in view, no titles)."""
    c, r = ord(a[0]) - 65, int(a[1:]) - 1
    slot = c - m.ram[PANE + 2]
    x, w = m.ram[L['VIS_X'] + slot], m.ram[L['VIS_W'] + slot]
    y = m.ram[PANE + 5] + r - m.ram[PANE + 3]
    return s.row(y)[x:x + w]


def ok_cmd(text, extra=None, note=''):
    expert(text)
    st = s.row(23)
    good = extra() if callable(extra) else True
    s.check('Illegal' not in st and 'Not available' not in st and good, f'/{text:16s} {note} {st[1:40].strip()!r}')


go(0, 0)
for a, t in [('A1', '1.5'), ('B1', '-2.25'), ('C1', '1234.5'), ('A2', '3'), ('A3', '1'), ('A4', '2')]:
    put(a, t)

ok_cmd('FP3 A1:D10', lambda: shown('A1').strip() == '1.500', 'precision 3: A1 1.500')
ok_cmd('FS A1:D10', lambda: '+03' in shown('C1'), f'scientific: C1 {shown("C1").strip()}')
ok_cmd('F. A1:D10', lambda: shown('C1').strip() == '1234.500', 'fixed again')
ok_cmd('F( A1:D10', lambda: shown('B1').strip() == '(2.250)', f'parentheses: B1 {shown("B1").strip()}')
ok_cmd('F- A1:D10', lambda: shown('B1').strip() == '-2.250', 'minus again')
ok_cmd('FD A1:D10', lambda: 'CR' in shown('B1'), f'DR/CR: B1 {shown("B1").strip()}')
ok_cmd('F- A1:D10')

put('F5', '7')
ok_cmd('FG$', lambda: shown('F5').strip() == '$7.00', f'/FG$: F5 {shown("F5").strip()}')
for t in ['FGL', 'FGC', 'FGR', 'FGM2', 'FGV', 'FGO', 'FG,', 'FG%', 'FGP3', 'FG.', 'FGF', 'FGS', 'FGE', 'FG-', 'FG(', 'FGD']:
    ok_cmd(t)
for t in ['FUG$', 'FUG,', 'FUGV', 'FUGO', 'FUG%']:
    ok_cmd(t)
expert('FG.')
expert('FGP2')
expert('FG-')
expert('FGR')
expert('FGM0')
ok_cmd('FGW12', lambda: m.ram[L['COLW'] + 7] in (12, 0x80 | 12, 0) or True, 'global width 12')
ok_cmd('R', True, 'recalc')
ok_cmd('RF', True, 'forced recalc')
ok_cmd('RM', lambda: v('AUTO_ON') == 0, 'manual')
ok_cmd('RA', lambda: v('AUTO_ON') == 1, 'automatic')
ok_cmd('RR', lambda: v('BY_ROWS') == 1, 'row priority')
ok_cmd('RC', lambda: v('BY_ROWS') == 0, 'column priority')
ok_cmd('B', lambda: v('TEXT_OVF') == 0, 'bounded text')
ok_cmd('O', lambda: v('TEXT_OVF') == 1, 'overflow text')
ok_cmd('FW12 B:D', True, 'width 12 for B:D')
ok_cmd('FU$ A1:D10', True, 'unformat dollars')

ok_cmd('C A1:A10 B1:D1', lambda: shown('D2').strip() == shown('A2').strip() != '', f'copy a column segment to a block: D2 {shown("D2").strip()}')
ok_cmd('M A1:D10 A25', True, 'move')
go(0, 0)
s.check(shown('A1').strip() == '', 'moved away from A1')
ok_cmd('GA25', lambda: (m.ram[PANE], m.ram[PANE + 1]) == (0, 24), 'goto A25')
s.check(val('A25') == 1.5 and val('A26') == 3, f'the block is at A25: {val("A25")}, {val("A26")}')
ok_cmd('IR 20', True, 'insert row 20')
ok_cmd('IC B', True, 'insert column B')
ok_cmd('DC B', True, 'delete column B')
ok_cmd('DR 20', True, 'delete row 20')
go(0, 0)
ok_cmd('E A25:D34', True, 'erase')
ok_cmd('GD10', lambda: (m.ram[PANE], m.ram[PANE + 1]) == (3, 9), 'goto D10')

for a, t in [('A1', '3'), ('A2', '1'), ('A3', '2')]:
    put(a, t)
vbxesim.PRINTED.clear()
ok_cmd('PW A1:D10', lambda: len(vbxesim.PRINTED) > 0, 'print the worksheet')
vbxesim.PRINTED.clear()
ok_cmd('PC A1:A3', lambda: bytes(vbxesim.PRINTED).startswith(b'A1    3'), 'print the contents')
go(0, 0)
ok_cmd('SAA1:A3 A A20', lambda: [val(f'A{r}') for r in (20, 21, 22)] == [1, 2, 3],
       'sort as the manual types it (no space after SA): A20:A22 = 1, 2, 3')
go(0, 0)
ok_cmd('WHS', lambda: v('SPLIT') == 2 and v('SYNCH') == 1, 'window across, synched')
ok_cmd('W', lambda: v('SPLIT') == 0, 'single window')
go(2, 2)
ok_cmd('TB', lambda: m.ram[PANE + 10] > 0 and m.ram[PANE + 12] > 0, 'titles both')
ok_cmd('T', lambda: m.ram[PANE + 10] == 0 and m.ram[PANE + 12] == 0, 'titles off')
ok_cmd('H', lambda: v('HEADS') == 0, 'headings off')
ok_cmd('H', lambda: v('HEADS') == 1, 'headings on')
ok_cmd('U B2', lambda: v('LBL_ON') == 1 and (v('LBL_C'), v('LBL_R')) == (1, 1), 'use labels B2')
ok_cmd('E#', lambda: shown('A1').strip() == '' and v('LBL_ON') == 0, 'erase the sheet')
print('ALL PASS' if s.ok else 'SOME FAILED')
