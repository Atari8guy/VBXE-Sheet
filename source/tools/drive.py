"""Shared helpers for driving VBXE Sheet on the simulated machine."""
import vbxesim
from vbxesim import step


class Sheet:
    NAMED = {'ret': 0x0C, 'esc': 0x1C, 'up': 0x8E, 'down': 0x8F, 'left': 0x86, 'right': 0x87,
             'bs': 0x34, 'sdel': 0x74, 'home': 0x76}

    def __init__(self, xex, lab):
        self.L = {}
        for line in open(lab):
            p = line.split()
            if len(p) == 3:
                self.L[p[2]] = int(p[1], 16)
        self.LOOP = self.L['MAIN.LOOP']
        self.m, self.cpu, self.boot = vbxesim.run(xex, self.LOOP, max_steps=6_000_000)
        assert self.cpu.pc == self.LOOP
        m, L = self.m, self.L
        lo = [m.ram[L['KT_LO'] + i] for i in range(64)]
        sh = [m.ram[L['KT_SH'] + i] for i in range(64)]
        self.code = {}
        for k in range(64):
            if sh[k] != 0xFF:
                self.code.setdefault(chr(sh[k]), k | 0x40)
            if lo[k] != 0xFF:
                c = chr(lo[k])
                self.code[c.upper() if c.isalpha() else c] = k
        self.ok = True
        self.steps = 0

    def v(self, lbl, n=1):
        a = self.L[lbl]
        return self.m.ram[a] if n == 1 else self.m.ram[a] | self.m.ram[a + 1] << 8

    def key(self, code, limit=40_000_000):
        m, cpu = self.m, self.cpu
        m.ram[0x2FC] = code
        step(m, cpu)
        n = 0
        while not (cpu.pc == self.LOOP and m.ram[0x2FC] == 0xFF and n > 0):
            step(m, cpu)
            n += 1
            assert n < limit, f'stuck at {cpu.pc:04X}'
        self.steps = n
        return n

    def type(self, text):
        for ch in text:
            self.key(self.code[ch])

    def press(self, *names):
        for nme in names:
            self.key(self.NAMED[nme])

    def enter(self, text):
        """Type an entry and press Return; returns instructions taken by Return."""
        self.type(text)
        return self.key(0x0C)

    def goto(self, c, r):
        self.press('home')
        for _ in range(r):
            self.press('down')
        for _ in range(c):
            self.press('right')
        self.press('up', 'down') if r else None
        if r == 0 and c == 0:
            pass

    def row(self, r):
        o = ''
        for c in range(80):
            ch = self.m.vram[0x1000 + r * 160 + c * 2] & 0x7F
            a = ch + 0x20 if ch < 0x40 else (ch - 0x40 if ch < 0x60 else ch)
            o += chr(a) if 32 <= a < 127 else '#'
        return o

    def cell_text(self, col, row):
        """What the screen shows in sheet cell (col, row) if visible, assuming default widths."""
        x = 4 + 9 * col
        return self.row(3 + row)[x:x + 9]

    def check(self, cond, what):
        print(('PASS ' if cond else 'FAIL ') + what)
        self.ok &= bool(cond)

    def render(self, path):
        vbxesim.render(self.m, path)
