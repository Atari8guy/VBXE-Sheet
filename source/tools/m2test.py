"""Scripted key test for milestone 2 on the simulated VBXE."""
import sys
import vbxesim

xex, lab, outdir = sys.argv[1:4]
L = {}
for line in open(lab):
    p = line.split()
    if len(p) == 3:
        L[p[2]] = int(p[1], 16)
LOOP = L['MAIN.LOOP']

m, cpu, steps = vbxesim.run(xex, LOOP)
assert cpu.pc == LOOP, 'did not reach main loop'

KEY = {'up': 0x8E, 'down': 0x8F, 'left': 0x86, 'right': 0x87, 'pgup': 0xCE, 'pgdn': 0xCF,
       'pgleft': 0xC6, 'pgright': 0xC7, 'tab': 0x2C, 'stab': 0x6C, 'home': 0x76,
       'narrow': 0xA0, 'widen': 0xA2}               # Ctrl+, and Ctrl+. (milestone 3 on)
total = 0


def press(name, times=1):
    global total
    for _ in range(times):
        m.ram[0x2FC] = KEY[name]
        cpu.step()
        n = 0
        while not (cpu.pc == LOOP and m.ram[0x2FC] == 0xFF and n > 0):
            cpu.step()
            n += 1
            assert n < 2_000_000, f'stuck at {cpu.pc:04X}'
        total += n


def state():
    g = lambda k: m.ram[L[k]]
    return dict(cur=(g('CUR_C'), g('CUR_R')), left=g('LEFT_C'), top=g('TOP_R'),
                vis_n=g('VIS_N'), vis_end=m.ram[0x600 + g('VIS_N') - 1] + m.ram[0x650 + g('VIS_N') - 1])


def snap(name, note):
    vbxesim.render(m, f'{outdir}/{name}.png')
    print(f'{name:10s} {note:42s} {state()}')


snap('m2_0', 'start')
press('right', 3); press('down', 2)
snap('m2_1', 'right x3, down x2 -> D3')
press('right', 6)
snap('m2_2', 'right x6 -> J3, window scrolls')
press('pgdn', 13)
snap('m2_3', 'page down x13 -> row 255')
press('right', 140)
snap('m2_4', 'right x140 -> DX255 (stops at edge)')
press('widen', 30)
snap('m2_5', 'Ctrl+. x30 -> DX width 36 (max)')
press('home')
press('narrow', 10)
snap('m2_6', 'home, Ctrl+, x10 -> A width 1 (min)')
press('tab', 2); press('pgright'); press('pgleft')
snap('m2_7', 'tab x2, page right, page left')
press('up', 3); press('pgup')
snap('m2_8', 'up x3 at top, page up: stays at row 1')
print('instructions for all key presses:', total)
