"""Milestone 7 step 1: Format menu, Global Format/Unformat/Width, Command Width,
Go to, protection, formats kept for new entries, and a save/load round trip."""
import os, sys
import vbxesim
from drive import Sheet
import syncalc

xex, lab, outdir = sys.argv[1:4]
disk = os.path.join(outdir, 'disk'); os.makedirs(disk, exist_ok=True)
vbxesim.DISK_DIR = disk
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])
FORMAT, COMMAND, GLOBAL = 2, 3, 4


def nav(*keys):
    s.press(*keys)
    m.ram[L['LAST_DIR']] = 0


def cell(c, r):
    """What the screen shows in cell (c, r), from the column widths in memory."""
    x = 4
    left = s.v('LEFT_C')
    for cc in range(left, c):
        x += m.ram[L['COLW'] + cc]
    w = m.ram[L['COLW'] + c]
    return s.row(3 + r - s.v('TOP_R'))[x:x + w]


def cmd(index, *keys):
    """Open menu index, then keys; the last one runs the command to its end."""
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


def ask(index, letter, text):
    cmd(index, letter, 0x76, *list(text), 0x0C)


def select(c1, r1, c2, r2):
    m.ram[L['SEL_ON']] = 1
    m.ram[L['SEL_C']], m.ram[L['SEL_R']] = c1, r1
    m.ram[L['CUR_C']], m.ram[L['CUR_R']] = c2, r2


def status():
    return s.row(23)[1:43].strip()


m.ram[L['LAST_DIR']] = 0
for x in ('1234.5', '-1234.5'):
    s.enter(x)
nav('home', 'right')
s.enter('5')
select(0, 0, 0, 1)                                # A1:A2
cmd(FORMAT, 'D')
s.check(cell(0, 0).strip() == '$1234.50' and cell(0, 1).strip() == '-$1234.50',
        f'Format > Dollars on A1:A2: {cell(0, 0)!r} {cell(0, 1)!r}')
cmd(FORMAT, 'C')
s.check(cell(0, 0) == '$1,234.50' and cell(0, 1) == ' ' + '>' * 8,
        f'Format > Commas: A1 {cell(0, 0)!r}, A2 -$1,234.50 is 10 wide: {cell(0, 1)!r}')
cmd(FORMAT, 'S', '(')
s.check(cell(0, 0) == ' ' + '>' * 8 and cell(0, 1) == ' ' + '>' * 8,
        f'Format > Sign ( : "$1,234.50 " and "($1,234.50)" are too wide: {cell(0, 0)!r} {cell(0, 1)!r}')
ask(FORMAT, 'P', '0')
s.check(cell(0, 0) == '  $1,235 ' and cell(0, 1) == ' ($1,235)', f'Format > Precision 0: {cell(0, 0)!r} {cell(0, 1)!r}')
cmd(FORMAT, 'J', 'L')
s.check(cell(0, 0) == '$1,235   ', f'Format > Justify L: {cell(0, 0)!r}')

cmd(GLOBAL, 'F', '$')
s.check(cell(1, 0).strip() == '$5.00' and cell(0, 0) == '$1,235   ',
        f'Global > Format $: B1 {cell(1, 0)!r}, A1 keeps its own {cell(0, 0)!r}')
nav('home', 'right', 'down')
s.enter('7')
s.check(cell(1, 1).strip() == '$7.00', f'a new entry takes the global format: B2 {cell(1, 1)!r}')
nav('home')
s.enter('99')
s.check(cell(0, 0) == '$99      ', f'a new entry keeps the cell\'s own format: A1 {cell(0, 0)!r}')
cmd(GLOBAL, 'U', '$')
s.check(cell(1, 0).strip() == '5.00' and cell(0, 0) == '$99      ', f'Global > Unformat $: B1 {cell(1, 0)!r}, A1 {cell(0, 0)!r}')

nav('home', 'down', 'down')                       # A3: percent
s.enter('.25')
nav('up')
cmd(FORMAT, 'R')
s.check(cell(0, 2).strip() == '25.00%', f'Format > Percent: A3 {cell(0, 2)!r}')
cmd(FORMAT, 'D')
s.check(cell(0, 2).strip() == '$0.25', f'then Dollars replaces Percent: A3 {cell(0, 2)!r}')
cmd(FORMAT, 'R')
s.check(cell(0, 2).strip() == '25.00%', f'and Percent replaces Dollars: A3 {cell(0, 2)!r}')
nav('home', 'down', 'down', 'down')
s.enter('1234.5')
nav('up')
cmd(FORMAT, 'N', 'S')
s.check(cell(0, 3).strip() == '1.2+03', f'Format > Number S (precision 2): A4 {cell(0, 3)!r}')
nav('home', 'down', 'down', 'down', 'down')
s.enter('1')
nav('up')
ask(FORMAT, 'M', '3')
s.check(cell(0, 4) == '   1.00   ', f'Format > Margin 3: A5 {cell(0, 4)!r}') if False else \
    s.check(cell(0, 4) == '  1.00   ', f'Format > Margin 3: A5 {cell(0, 4)!r}')

nav('home', 'down')                               # A2: protect the entry
cmd(FORMAT, 'T', 'O')
s.type('5'); s.key(0x0C)
s.check('protected' in status() and cell(0, 1).strip() == '($1,235)', f'A2 protected: {status()!r}, still {cell(0, 1)!r}')
nav('home', 'down')
cmd(FORMAT, 'U', 'O')
s.enter('5')
s.check(cell(0, 1).strip() == '$5', f'Unformat O, then A2 = 5: {cell(0, 1)!r}')

nav('home')
ask(COMMAND, 'W', '12')
s.check(m.ram[L['COLW']] == 12 and m.ram[L['COLOWN']] & 1, f'Command > Width 12 on A: width {m.ram[L["COLW"]]}')
ask(GLOBAL, 'W', '5')
s.check(m.ram[L['COLW']] == 12 and m.ram[L['COLW'] + 1] == 5 and m.ram[L['COLW'] + 40] == 5 and s.v('GWID') == 5,
        f'Global > Width 5: A stays 12, B {m.ram[L["COLW"] + 1]}, AO {m.ram[L["COLW"] + 40]}')
ask(COMMAND, 'W', '40')
s.check('Out of range' in status(), f'width 40: {status()!r}')

ask(COMMAND, 'G', 'C10')
s.check((s.v('CUR_C'), s.v('CUR_R')) == (2, 9), f'Command > Go to C10: cursor {(s.v("CUR_C"), s.v("CUR_R"))}')
ask(COMMAND, 'G', 'Q9Q')
s.check('Not a cell' in status(), f'Go to Q9Q: {status()!r}')

# formats and widths survive saving and loading
save('FMTS')
sh = syncalc.Sheet(open(os.path.join(disk, 'FMTS.SC'), 'rb').read())
a1 = sh.cells[(0, 0)]
s.check(a1[1] & 0x34 == 0x34 and a1[2] & 0xC0 == 0x40 and (a1[0] >> 2) & 15 == 0,
        f'saved A1 format bytes {a1[:4]} ($ , individually formatted, left, precision 0)')
s.check(sh.widths[0] == 12 and sh.widths[1] == 5 and sh.global_width == 5 and sh.width_set[0] & 1,
        f'saved widths A {sh.widths[0]}, B {sh.widths[1]}, global {sh.global_width}')
erase()
load('D1:FMTS.SC')
s.check(cell(0, 0) == '$99' + ' ' * 9 and m.ram[L['COLW']] == 12, f'loaded again: A1 {cell(0, 0)!r}')
s.render(f'{outdir}/m7b.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
