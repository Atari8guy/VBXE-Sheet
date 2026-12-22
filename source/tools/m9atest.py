"""Milestone 9 step 1: capitalised choices in the dialogs, and "Working..." while a loaded sheet is put
together (as SynCalc). (The printer setting is in m8ctest.)"""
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


def open_dialog(index, *keys):
    m.ram[L['LAST_MENU']] = index
    m.hw[0xD01F] = 0x03
    run_to_loop()
    m.hw[0xD01F] = 0x07
    run_to_loop()
    for k in keys:
        dkey(s.code[k])
    for _ in range(300000):
        vbxesim.step(m, cpu)


def dialog_text():
    return ' '.join(s.row(r)[13:68].strip() for r in range(9, 13)).strip()


for menu, keys, want in [(2, 'J', 'L Left   C Centre   R Right'), (2, 'S', '- Minus   ( Parentheses   D DR/CR'),
                         (3, 'T', 'V Columns  H Rows  B Both  C Cancel'), (3, 'S', 'A Ascending   D Descending'),
                         (5, 'L', 'R By columns (as SynCalc)  C By rows'), (3, 'P', 'W The worksheet (as on screen)  C The contents')]:
    open_dialog(menu, *keys)
    t = dialog_text()
    s.check(want in t, f'menu {menu} {keys}: {t!r}')
    m.ram[0x2FC] = 0x1C
    run_to_loop()

# Loading: "Loading ..." then "Working..." then "Loaded ..."
m.ram[L['LAST_MENU']] = 0
m.hw[0xD01F] = 0x03
run_to_loop()
m.hw[0xD01F] = 0x07
run_to_loop()
dkey(s.code['L'])
dkey(0x76)
dtype('DREF')
dkey(0x0C)
seen = []
m.ram[0x2FC] = 0x0C
vbxesim.step(m, cpu)
n = 0
while cpu.pc != s.LOOP:
    vbxesim.step(m, cpu)
    n += 1
    if n % 2000 == 0:
        t = s.row(23)[1:20].split(' D1')[0].strip()
        if t and (not seen or seen[-1] != t):
            seen.append(t)
final = s.row(23)[1:43].strip()
s.check('Loading' in seen and 'Working...' in seen and seen.index('Working...') > seen.index('Loading')
        and final.startswith('Loaded D1:DREF.SC'), f'status while loading: {seen}, then {final!r}')
print('ALL PASS' if s.ok else 'SOME FAILED')
