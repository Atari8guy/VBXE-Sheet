"""Milestone 9 step 2: Help > Keys, Options > Save settings, and the settings read at start-up."""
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
OPTIONS, HELP, GLOBAL, COMMAND = 6, 7, 4, 3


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


def status():
    return s.row(23)[1:43].strip()


def v(name):
    return m.ram[L[name]]


# --- Help > Keys
s.enter('42')
m.ram[L['LAST_MENU']] = HELP
m.hw[0xD01F] = 0x03
run_to_loop()
m.hw[0xD01F] = 0x07
run_to_loop()
dkey(s.code['K'])
for _ in range(400000):
    vbxesim.step(m, cpu)
page = '\n'.join(s.row(r) for r in range(1, 23))
s.check('Keys' in s.row(2) and 'Ctrl+arrows' in page and 'Shift+Esc' in page and 'Press any key' in page,
        'Help > Keys shows the page')
rr = next(r for r in range(1, 23) if 'Ctrl+arrows' in s.row(r))
at = m.vram[0x1000 + rr * 160 + s.row(rr).index('Ctrl+arrows') * 2 + 1]
s.check(at == L['ATTR_ERROR'], f'key names in white on red ({hex(at)})')
s.render(f'{outdir}/m9b_keys.png')
m.ram[0x2FC] = 0x21                               # any key (space)
run_to_loop()
s.check('42' in s.row(3) and 'Keys' not in s.row(2), 'a key closes it, the sheet is back')

# --- the settings
cmd(OPTIONS, 'K')                                 # key click off
cmd(OPTIONS, 'P')                                 # Atari printer codes on
cmd(GLOBAL, 'T')                                  # text overflow off
cmd(GLOBAL, 'A')                                  # automatic recalc off
cmd(COMMAND, 'H')                                 # headings off
save('SETT')
s.check((v('CLICK_ON'), v('PRN_ATARI'), v('TEXT_OVF'), v('AUTO_ON'), v('HEADS')) == (0, 1, 0, 0, 0), 'settings changed')
BY = v('BY_ROWS')
cmd(OPTIONS, 'S')
cfg = os.path.join(disk, 'VBXESHT.CFG')
s.check(os.path.exists(cfg) and 'Settings saved in D:VBXESHT.CFG' in status(), f'Options > Save settings: {status()!r}')
data = open(cfg, 'rb').read()
s.check(len(data) == 53 and data[:5] == b'VBXS\x02' and data[5:11] == bytes([0, 1, 0, 0, BY, 0]) and data[12:16] == b'SETT'
        and data[52] == 0,
        f'the file: {data[:20]!r}')

# --- start again: the settings come back
s2 = Sheet(xex, lab)
m, cpu, L = s2.m, s2.cpu, s2.L
s2.ok = s.ok
s = s2
exec(prelude)
s.check((v('CLICK_ON'), v('PRN_ATARI'), v('TEXT_OVF'), v('AUTO_ON'), v('BY_ROWS'), v('HEADS'), v('RN_W')) == (0, 1, 0, 0, BY, 0, 0),
        f'read at start-up: click {v("CLICK_ON")}, printer {v("PRN_ATARI")}, overflow {v("TEXT_OVF")}, auto {v("AUTO_ON")}, '
        f'heads {v("HEADS")}')
s.check(bytes(m.ram[L['FN_TXT']:L['FN_TXT'] + v('FN_LEN')]) == b'SETT', 'the last file name too (the file box opens there)')
s.check('Manual' in s.row(23) or 'Man' in s.row(23), f'status shows manual recalc: {s.row(23)[40:79]!r}')
s.check(s.row(2)[:4] != '    ' or 'A' not in s.row(2)[:12], f'no headings on screen: {s.row(2)[:30]!r}')

# --- a file that is not ours: ignored
open(cfg, 'wb').write(b'NOPE' + bytes(48))
s3 = Sheet(xex, lab)
m, cpu, L = s3.m, s3.cpu, s3.L
s3.ok = s.ok
s = s3
s.check((v('CLICK_ON'), v('PRN_ATARI'), v('HEADS')) == (1, 0, 1), 'a file that is not ours: the usual settings')
os.remove(cfg)
s4 = Sheet(xex, lab)
m, cpu, L = s4.m, s4.cpu, s4.L
s4.ok = s.ok
s = s4
s.check((v('CLICK_ON'), v('HEADS')) == (1, 1), 'no file: the usual settings')
print('ALL PASS' if s.ok else 'SOME FAILED')
