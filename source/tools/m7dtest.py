"""Dialog key letters are drawn red (key colour for their background)."""
import os, sys
import vbxesim
from drive import Sheet
xex, lab, outdir = sys.argv[1:4]
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])
KEY, KEYSEL, KEYBTN, MENU = 0x87, 0x8D, 0x8E, 0x83


def attrs(row, text):
    """(char, attribute) of each character of text where it appears on row."""
    line = s.row(row)
    x = line.index(text)
    return [(line[x + i], m.vram[0x1000 + row * 160 + (x + i) * 2 + 1]) for i in range(len(text))]


def open_dialog(menu_i, letter):
    m.ram[L['LAST_MENU']] = menu_i
    m.hw[0xD01F] = 0x03; run_to_loop(); m.hw[0xD01F] = 0x07; run_to_loop()
    dkey(s.code[letter])


open_dialog(2, 'J')                               # Format > Justify
a = attrs(10, 'L Left   C Centre   R Right')
keys = [a[i][1] for i in (0, 9, 20)]                # the key letters L, C, R
s.check(keys == [KEY] * 3 and a[1][1] == MENU and a[2][1] == MENU,
        f'Justify: L C R in the key colour, the rest plain {[(c, hex(t)) for c, t in a[:3]]}')
s.render(f'{outdir}/m7d_justify.png')
dkey(0x1C)
open_dialog(1, 'I')                               # Edit > Insert
a = attrs(10, 'R Row   or   C Column')
s.check(a[0][1] == KEY and a[13][1] == KEY and a[2][1] == MENU, f'Insert: R and C red')
s.render(f'{outdir}/m7d_rowcol.png')
dkey(0x1C)
m.ram[L['DIRTY']] = 0                             # (saved: the Yes / No box)
m.ram[0x2FC] = 0x1C                               # Esc on the sheet: Quit? Yes / No
vbxesim.step(m, cpu)
for _ in range(200000):
    vbxesim.step(m, cpu)
a = attrs(12, 'Yes')
b = attrs(12, 'No ')
s.check(a[0][1] == KEYBTN and b[0][1] == KEYSEL, f'Quit box: Y {hex(a[0][1])} on the plain button, N {hex(b[0][1])} on the selected one')
s.render(f'{outdir}/m7d_quit.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
