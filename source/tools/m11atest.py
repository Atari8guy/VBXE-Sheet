"""After Version 1.0: nothing shows above the menu bar or below the status line, also during disk
access: the XDL ends with the overlay off, and ANTIC's display list is at $9C00, outside the
$4000-$7FFF window where SpartaDOS X and RAM disks switch in extended memory banks.
Usage: m11atest.py xex lab outdir"""
import os, sys, shutil
from PIL import Image
import vbxesim
from drive import Sheet

xex, lab, outdir = sys.argv[1:4]
os.makedirs(outdir, exist_ok=True)
disk = os.path.join(outdir, 'disk')
shutil.rmtree(disk, ignore_errors=True)
os.makedirs(disk)
vbxesim.DISK_DIR = disk
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])


def borders_blank(name):
    path = os.path.join(outdir, name + '.png')
    s.render(path)
    im = Image.open(path).convert('RGB')
    w, h = im.size
    bad = [(x, y) for y in list(range(0, 48)) + list(range(432, h)) for x in range(0, w, 4) if im.getpixel((x, y)) != (0, 0, 0)]
    return not bad, len(bad)


s.enter('1')
ok, n = borders_blank('sheet')
s.check(ok, f'on the sheet: nothing above the menu bar or below the status line ({n} lit pixels)')
save('ONE')
ok, n = borders_blank('after_save')
s.check(ok, f'after a save: borders still blank ({n} lit pixels)')
# fill VRAM after the screen with text, as the file box and Save text do with row 24
base = L.get('SCR_VRAM', 0x1000)                   # (inc/memmap.inc)
pitch = 160
for r in range(24, 30):                            # copies of the status line (row 23)
    for i in range(pitch):
        m.vram[base + r * pitch + i] = m.vram[base + 23 * pitch + i]
ok, n = borders_blank('scratch')
s.check(ok, f'with text in the rows after the screen: borders blank ({n} lit pixels)')
dl = m.ram[0x230] | m.ram[0x231] << 8
s.check(not 0x4000 <= dl < 0x8000 and dl // 1024 == (dl + 5) // 1024, f'display list at {dl:04X}: outside $4000-$7FFF, within one 1K block')
s.check(list(m.ram[dl:dl + 6]) == [0x70, 0x70, 0x70, 0x41, dl & 0xFF, dl >> 8], f'it is 3 blank lines and JVB to itself: {bytes(m.ram[dl:dl + 6]).hex()}')
print('ALL PASS' if s.ok else 'SOME FAILED')
