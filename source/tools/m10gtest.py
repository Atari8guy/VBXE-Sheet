"""File picker folders: Ctrl+N makes a new folder, Ctrl+D on a folder removes it only if it is
empty (MyDOS: DELETE, SpartaDOS X: RMDIR). Usage: m10gtest.py xex lab outdir"""
import os, sys, shutil
import vbxesim
from drive import Sheet

xex, lab, outdir = sys.argv[1:4]
src = open(os.path.join(os.path.dirname(__file__), 'm8atest.py')).read()
head = src.split('# files on the disk')[0]
exec(head)
os.makedirs(outdir, exist_ok=True)


def box_text():
    return ''.join(s.row(r) for r in range(3, 22))


s.enter('1')
save('ONE')
for dos, style, rm in (('MyDOS', 'dos2', 'delete'), ('SpartaDOS X', 'sdxs', 'rmdir')):
    m.ram[0x700] = ord('S') if dos[0] == 'S' else 0
    vbxesim.DIR_STYLE = style
    vbxesim.DIR_LOG.clear()
    open_menu(FILE, 'S')
    s.check('Ctrl+N' in s.row(20) and 'New folder' in s.row(20), f'{dos}: the hint names Ctrl+N: {s.row(20)[10:72]!r}')
    dk(0xA3)                                      # Ctrl+N
    s.check('New folder name:' in box_text(), f'{dos}: Ctrl+N asks the name')
    dtype('WORK')
    dk(0x0C)
    s.check(os.path.isdir(os.path.join(disk, 'WORK')) and ('mkdir', os.path.join(disk, 'WORK')) in vbxesim.DIR_LOG,
            f'{dos}: XIO 42 made D1:WORK: {vbxesim.DIR_LOG}')
    s.check('Created D1:WORK' in status(), f'{dos}: message: {status()!r}')
    names = listed()
    s.check('WORK>' in names and 'Files in D1:' in s.row(5), f'{dos}: listed again, with WORK>: {names}')
    # a folder inside it, then a file in it: not empty
    dkey(0x76)
    dtype('D1:WORK>')
    dk(0x0C)
    s.check('Files in D1:WORK>' in s.row(5), f'{dos}: into WORK: {s.row(5)[10:40]!r}')
    dk(0xA3)
    dtype('SUB')
    dk(0x0C)
    s.check(os.path.isdir(os.path.join(disk, 'WORK', 'SUB')), f'{dos}: D1:WORK>SUB made inside the folder listed')
    s.check('SUB>' in listed() and 'Files in D1:WORK>' in s.row(5), f'{dos}: still in WORK, SUB listed: {listed()}')
    finish(0x1C)
    # Ctrl+D on WORK> (it holds SUB): refused, nothing removed
    vbxesim.DIR_LOG.clear()
    open_menu(FILE, 'S')
    dkey(0x76)
    dtype('D1:WORK>')
    dk(0xBA)
    s.check('Folder not empty' in status() and os.path.isdir(os.path.join(disk, 'WORK', 'SUB'))
            and not vbxesim.DIR_LOG, f'{dos}: a folder with something in it is kept: {status()!r} {vbxesim.DIR_LOG}')
    s.check('Files in D1: ' in s.row(5), f'{dos}: the list is of D1: again: {s.row(5)[10:40]!r}')
    # into WORK, choose SUB> (empty), Ctrl+D, N then Y
    dkey(0x76)
    dtype('D1:WORK>')
    dk(0x0C)
    names = listed()
    dkey(0x8F)
    dk(0x8F)                                      # < up, SUB>
    s.check('D1:WORK>SUB>' in s.row(18), f'{dos}: SUB> chosen: {s.row(18)[10:40]!r} {names}')
    dk(0xBA)
    s.check('Delete this folder?' in box_text() and 'D1:WORK>SUB' in box_text(), f'{dos}: Ctrl+D on an empty folder asks')
    dk(0x23)                                      # N
    s.check(os.path.isdir(os.path.join(disk, 'WORK', 'SUB')), f'{dos}: N keeps it')
    dkey(0x76)
    dtype('D1:WORK>SUB>')
    dk(0xBA)
    dk(0x2B)                                      # Y
    s.check(not os.path.exists(os.path.join(disk, 'WORK', 'SUB')) and (rm, os.path.join(disk, 'WORK', 'SUB')) in vbxesim.DIR_LOG,
            f'{dos}: Y removes it with {rm}: {vbxesim.DIR_LOG}')
    s.check('Deleted D1:WORK>SUB' in status(), f'{dos}: message: {status()!r}')
    s.check('Files in D1:WORK> ' in s.row(5) and listed() == ['< up'], f'{dos}: back in WORK, now empty: {listed()}')
    # now WORK is empty: from the top
    dk(0x8F)
    dk(0x0C)                                      # < up
    dkey(0x76)
    dtype('D1:WORK>')
    dk(0xBA)
    dk(0x2B)
    s.check(not os.path.exists(os.path.join(disk, 'WORK')), f'{dos}: WORK removed once empty')
    s.check('WORK>' not in listed(), f'{dos}: and gone from the list: {listed()}')
    # Ctrl+D on a file still deletes the file; Ctrl+N then Esc does nothing
    dk(0xA3)
    dk(0x1C)
    s.check(sorted(os.listdir(disk)) == ['ONE.SC'], f'{dos}: Esc makes nothing: {os.listdir(disk)}')
    s.render(f'{outdir}/m10g_{style}.png')
    finish(0x1C)

# a save still works after all this, into a new folder
m.ram[0x700] = 0
vbxesim.DIR_STYLE = 'dos2'
open_menu(FILE, 'S')
dk(0xA3)
dtype('KEEP')
dk(0x0C)
dkey(0x76)
dtype('D1:KEEP>')
dk(0x0C)
dkey(0x76)
dtype('D1:KEEP>NEW')
dkey(0x0C)
run_to_loop()
s.check(os.path.exists(os.path.join(disk, 'KEEP', 'NEW.SC')) and 'Saved D1:KEEP>NEW.SC' in status(),
        f'saved into the new folder: {status()!r}')
print('ALL PASS' if s.ok else 'SOME FAILED')
