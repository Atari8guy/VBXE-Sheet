"""Milestone 8 step 1: the file picker, Delete and Rename, and Quit asking only with unsaved changes."""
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
FILE = 0


def run_to_loop(limit=80_000_000):
    vbxesim.step(m, cpu)
    n = 0
    while cpu.pc != s.LOOP:
        vbxesim.step(m, cpu)
        n += 1
        assert n < limit, f'stuck at {cpu.pc:04X}'
    return n


def status():
    return s.row(23)[1:43].strip()


def open_menu(index, letter):
    m.ram[L['LAST_MENU']] = index
    m.hw[0xD01F] = 0x03
    run_to_loop()
    m.hw[0xD01F] = 0x07
    run_to_loop()
    dkey(s.code[letter])
    for _ in range(300000):                       # the box is drawn
        vbxesim.step(m, cpu)


def finish(code):
    m.ram[0x2FC] = code
    run_to_loop()


def iterate():
    vbxesim.step(m, cpu)
    for _ in range(400000):
        vbxesim.step(m, cpu)
        if m.ram[L['M_DOWN']] == 0 and cpu.pc == s.LOOP:
            break


def move_to(x, y):
    v = lambda k: m.ram[L[k]]
    for _ in range(300):
        dx, dy = (x - v('MX')) * 4, (y - v('MY')) * 6
        if dx == 0 and dy == 0:
            return
        m.ram[L['MDX']] = max(-100, min(100, dx)) & 0xFF
        m.ram[L['MDY']] = max(-100, min(100, dy)) & 0xFF
        for _ in range(60000):
            vbxesim.step(m, cpu)


def click(x, y):
    move_to(x, y)
    m.hw[0xD011] = 0
    for _ in range(100000):
        vbxesim.step(m, cpu)
    m.hw[0xD011] = 1
    for _ in range(100000):
        vbxesim.step(m, cpu)


def wait(n=400000):
    for _ in range(n):
        vbxesim.step(m, cpu)


def dk(code):
    dkey(code)
    wait()


def listed():
    move_to(79, 23)
    out = []
    for r in range(6, 17):
        row = s.row(r)
        for c in range(4):
            t = row[10 + 15 * c:22 + 15 * c].strip()
            if t:
                out.append((c * 11 + r - 6, t))
    return [t for _, t in sorted(out)]


# files on the disk
s.enter('1')
save('ONE')
s.enter('2')
save('TWO')
for nm in ['THREE.SC', 'NOTES.TXT']:
    shutil.copy(os.path.join(disk, 'ONE.SC'), os.path.join(disk, nm))
s.check(m.ram[L['DIRTY']] == 0, 'saved: nothing unsaved')

# Load: the list, Ctrl+arrows, Return
open_menu(FILE, 'L')
names = listed()
s.check(names == ['ONE.SC', 'THREE.SC', 'TWO.SC'], f'Load lists the .SC files: {names}')
s.check('Files in D1:' in s.row(5) and 'Load which' in s.row(4), f'heading: {s.row(5)[10:30]!r}')
s.render(f'{outdir}/m8a_pick.png')
dkey(0x8F)                                        # Ctrl+down: the first file
dk(0x8F)                                          # and the next
s.check('D1:THREE.SC' in s.row(18), f'Ctrl+down twice: Name line {s.row(18)[10:40]!r}')
dkey(0x0C)                                        # take it: then "at which cell?"
finish(0x0C)
s.check('Loaded D1:THREE.SC' in status(), f'loaded the chosen file: {status()!r}')

# a click chooses, a second click takes it
s.press('home')
erase()
open_menu(FILE, 'L')
click(12, 8)                                      # third row of the first column: TWO.SC
wait()
s.check('D1:TWO.SC' in s.row(18), f'a click chooses: {s.row(18)[10:40]!r}')
click(12, 8)
finish(0x0C)
s.check('Loaded D1:TWO.SC' in status() and m.ram[L['DIRTY']] == 0, f'a second click takes it: {status()!r}, clean')

# Save over a file: asked first
s.enter('5')
s.check(m.ram[L['DIRTY']] == 1, 'an entry makes the sheet unsaved')
open_menu(FILE, 'S')
dkey(0x76)
dtype('ONE')
dk(0x0C)
s.check('Replace this file?' in ''.join(s.row(r) for r in range(8, 15)), 'Save over ONE.SC asks first')
finish(0x23)                                      # N
s.check(m.ram[L['DIRTY']] == 1, 'N: not saved')
open_menu(FILE, 'S')
dkey(0x76)
dtype('ONE')
dkey(0x0C)
finish(0x2B)                                      # Y
s.check('Saved D1:ONE.SC' in status() and m.ram[L['DIRTY']] == 0, f'Y: saved: {status()!r}')

# another drive, and no files
open_menu(FILE, 'L')
dkey(0x76)
dtype('D2:')
dk(0x0C)
s.check('Files in D2:' in s.row(5), f'D2: and Return lists drive 2: {s.row(5)[10:30]!r}')
finish(0x1C)

# Ctrl+D and Ctrl+R in the box (the list is read again, the box stays)
open_menu(FILE, 'L')
dkey(0x8F)
dk(0x8F)                                          # THREE.SC
dk(0xBA)                                          # Ctrl+D
s.check('Delete this file?' in ''.join(s.row(r) for r in range(8, 15)), 'Ctrl+D asks first')
dk(0x2B)                                          # Y
s.check(not os.path.exists(os.path.join(disk, 'THREE.SC')) and listed() == ['ONE.SC', 'TWO.SC'],
        f'Ctrl+D deleted THREE.SC, the list is read again: {listed()}')
dkey(0x8F)                                        # ONE.SC
dk(0xA8)                                          # Ctrl+R
dkey(0x76)
dtype('FOUR')
dk(0x0C)
s.check(os.path.exists(os.path.join(disk, 'FOUR.SC')) and listed() == ['FOUR.SC', 'TWO.SC'],
        f'Ctrl+R renamed ONE.SC to FOUR.SC: {listed()}')
attrs = [m.vram[0x1000 + 19 * 160 + c * 2 + 1] for c in range(10, 24)]
s.check(attrs[0] == L['ATTR_ERROR'] and attrs[12] == L['ATTR_ERROR'] and attrs[13] != L['ATTR_ERROR'],
        f'" Ctrl+arrows " in white on red: {[hex(a) for a in attrs]}')
s.render(f'{outdir}/m8a_pick.png')
finish(0x1C)
shutil.copy(os.path.join(disk, 'TWO.SC'), os.path.join(disk, 'ONE.SC'))

# folders: MyDOS lines (:NAME), in and out
os.makedirs(os.path.join(disk, 'GAMES', 'OLD'))
shutil.copy(os.path.join(disk, 'TWO.SC'), os.path.join(disk, 'GAMES', 'DEEP.SC'))
shutil.copy(os.path.join(disk, 'TWO.SC'), os.path.join(disk, 'GAMES', 'OLD', 'OLDER.SC'))
open(os.path.join(disk, 'GAMES', 'README.TXT'), 'w').write('x')
open_menu(FILE, 'L')
s.check(listed() == ['FOUR.SC', 'GAMES>', 'ONE.SC', 'TWO.SC'], f'a folder is listed (MyDOS), no "up" at the top: {listed()}')
dkey(0x8F)
dk(0x8F)
dk(0x0C)                                          # GAMES>: Return goes in
s.check('Files in D1:GAMES>' in s.row(5) and listed() == ['< up', 'DEEP.SC', 'OLD>'],
        f'in GAMES: {s.row(5)[10:40]!r} {listed()}')
dkey(0x8F)
dkey(0x8F)
dk(0x8F)
dk(0x0C)                                          # OLD>
s.check('Files in D1:GAMES>OLD>' in s.row(5) and listed() == ['< up', 'OLDER.SC'], f'in OLD: {listed()}')
dkey(0x8F)
dk(0x8F)
dk(0x0C)                                          # OLDER.SC
finish(0x0C)
s.check('Loaded D1:GAMES>OLD>OLDER.SC' in status(), f'loaded from two folders down: {status()!r}')
open_menu(FILE, 'L')
s.check('Files in D1:GAMES>OLD>' in s.row(5), f'the box opens where it was: {s.row(5)[10:40]!r}')
dk(0x8F)
dk(0x0C)                                          # < up
s.check('Files in D1:GAMES> ' in s.row(5), f'< up: {s.row(5)[10:40]!r}')
click(12, 6)                                      # < up, by clicking twice
click(12, 6)
wait()
s.check('Files in D1: ' in s.row(5) and listed() == ['FOUR.SC', 'GAMES>', 'ONE.SC', 'TWO.SC'], f'up again, by mouse: {listed()}')
finish(0x1C)

# SpartaDOS X: short form (DIR in inverse), < above where it started
m.ram[0x700] = ord('S')
vbxesim.DIR_STYLE = 'sdxs'
open_menu(FILE, 'L')
dkey(0x76)
dtype('D1:')
dk(0x0C)
s.check(listed() == ['< up', 'FOUR.SC', 'GAMES>', 'ONE.SC', 'TWO.SC'], f'SDX short form: {listed()}')
dkey(0x8F)
dk(0x0C)                                          # < up from the start: D1:<
s.check('Files in D1:< ' in s.row(5), f'SDX: up from the start gives D1:< : {s.row(5)[10:40]!r}')
finish(0x1C)
vbxesim.DIR_STYLE = 'sdx'
open_menu(FILE, 'L')
dkey(0x76)
dtype('D1:GAMES>')
dk(0x0C)
s.check(listed() == ['< up', 'DEEP.SC', 'OLD>'], f'SDX long form, a folder typed: {listed()}')
finish(0x1C)
vbxesim.DIR_STYLE = 'dos2'
m.ram[0x700] = 0

# / commands
def expert(text):
    m.ram[0x2FC] = s.code['/']
    while m.ram[0x2FC] != 0xFF:
        vbxesim.step(m, cpu)
    for _ in range(200000):
        vbxesim.step(m, cpu)
    for ch in text:
        dkey(s.code[ch])
    finish(0x0C)


expert('LRW D1:TWO FIVE')
s.check(os.path.exists(os.path.join(disk, 'FIVE.SC')), f'/LRW: {sorted(os.listdir(disk))}')
expert('LDW D1:FIVE')
s.check(not os.path.exists(os.path.join(disk, 'FIVE.SC')), f'/LDW: {sorted(os.listdir(disk))}')

# Quit always asks (Brett: Esc is easy to hit). Unsaved: Save / Quit / Cancel; saved: Yes / No
def box():
    return ''.join(s.row(r) for r in range(8, 15))


s.enter('7')
dk(0x1C)                                          # Esc on the sheet
t = box()
s.check('Quit to DOS?' in t and 'not saved' in t and ' Save ' in t and ' Quit ' in t and ' Cancel ' in t,
        'unsaved: Save / Quit / Cancel')
s.check(m.vram[0x1000 + 12 * 160 + 46 * 2 + 1] == L['ATTR_MENUSEL'], 'Cancel is highlighted to start with')
finish(0x0C)                                      # Return: Cancel
s.check(m.ram[L['QUIT_FLAG']] == 0 and 'Quit to DOS' not in box(), 'Return (Cancel): back to the sheet')
dk(0x1C)
finish(0x1C)                                      # Esc in the box: Cancel too
s.check(m.ram[L['QUIT_FLAG']] == 0, 'Esc in the box does not quit')
dk(0x1C)
dk(0x3E)                                          # S: save first (the picker), then quit
s.check('Save the sheet as:' in s.row(4), f'S: the Save box: {s.row(4)[10:40]!r}')
dkey(0x76)
dtype('LAST')
for _ in range(3):
    m.ram[0x2FC] = 0x0C if _ == 0 else 0xFF
    break
m.ram[0x2FC] = 0x0C
for _ in range(80_000_000):
    vbxesim.step(m, cpu)
    if m.ram[L['QUIT_FLAG']]:
        break
s.check(os.path.exists(os.path.join(disk, 'LAST.SC')) and m.ram[L['QUIT_FLAG']] == 1, 'S: saved LAST.SC, then quit')
m.ram[L['QUIT_FLAG']] = 0
dk(0x1C)                                          # saved now: Yes / No
t = box()
s.check('Quit to DOS?' in t and 'is saved' in t and 'Yes' in t and 'No' in t, 'saved: Quit? Yes / No, and says it is saved')
finish(0x23)                                      # N
s.check(m.ram[L['QUIT_FLAG']] == 0, 'N: stays')
s.enter('8')
dk(0x1C)
m.ram[0x2FC] = 0x2F                               # Q: quit without saving
for _ in range(2_000_000):
    vbxesim.step(m, cpu)
    if m.ram[L['QUIT_FLAG']]:
        break
s.check(m.ram[L['QUIT_FLAG']] == 1, 'Q: quits without saving')
print('ALL PASS' if s.ok else 'SOME FAILED')
