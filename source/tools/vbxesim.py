"""Run a VBXE Sheet .xex on a 6502 emulator with a simulated VBXE FX 1.2x card,
then render what the card would display (from VRAM, XDL and palette) to a PNG.

The simulated card follows the register layout the program uses, so this checks
the program's logic (what lands in VRAM, the XDL, the palette), not the
correctness of those assumptions about real VBXE hardware.
"""
import sys
from py65.devices.mpu6502 import MPU
from PIL import Image

FONT = open('/usr/bin/atari800', 'rb').read()[0x8d780:0x8d780 + 1024]


class Machine:
    def __init__(self, base=0xD640):
        self.ram = bytearray(65536)
        self.ram[0xE000:0xE400] = FONT
        self.ram[0x02FC] = 0xFF            # CH: no key
        self.vram = bytearray(512 * 1024)
        self.base = base
        self.regs = {}
        self.pal = [[(0, 0, 0)] * 256 for _ in range(4)]
        self.csel = 0
        self.psel = 0
        self.rgb = [0, 0, 0]
        self.writes = []
        self.hw = {0xD01F: 0x07, 0xD010: 0x01, 0xD011: 0x01, 0xD300: 0xFF}   # CONSOL, TRIG0/1, PORTA idle

    def win(self, a):
        ctrl, bank = self.regs.get(0x1E, 0), self.regs.get(0x1F, 0)
        if not (ctrl & 0x08 and bank & 0x80):        # bit3 = MCE (CPU enable)
            return None
        start = ctrl & 0xF0
        size = 0x1000 << (ctrl & 3)
        start <<= 8
        if start <= a < start + size:
            return (bank & 0x7F) * size + (a - start)
        return None

    # py65 memory protocol
    def __getitem__(self, a):
        if isinstance(a, slice):
            return [self[i] for i in range(*a.indices(65536))]
        if self.base <= a < self.base + 0x20:
            off = a - self.base
            return {0: 0x10, 1: 0x26}.get(off, 0xFF)
        if a in self.hw:
            return self.hw[a]
        if 0xD600 <= a < 0xD800:
            return 0xFF                    # empty bus
        w = self.win(a)
        if w is not None:
            return self.vram[w]
        return self.ram[a]

    def __setitem__(self, a, v):
        if self.base <= a < self.base + 0x20:
            off = a - self.base
            self.regs[off] = v
            self.writes.append((off, v))
            if off == 0x04:
                self.csel = v
            elif off == 0x05:
                self.psel = v & 3
            elif off in (6, 7):
                self.rgb[off - 6] = v
            elif off == 8:
                self.rgb[2] = v
                self.pal[self.psel][self.csel] = tuple(self.rgb)
                self.csel = (self.csel + 1) & 0xFF
            return
        w = self.win(a)
        if w is not None:
            self.vram[w] = v
            return
        if a >= 0xC000:
            return                          # ROM / hardware
        self.ram[a] = v

    def __len__(self):
        return 65536


# --- OS floating point stand-ins (AFP $D800, FASC $D8E6) -------------------
import re as _re
from decimal import Decimal as _D
import syncalc as _sc

def _afp(m, cpu):
    ptr = m.ram[0xF3] | m.ram[0xF4] << 8
    cix = m.ram[0xF2]
    s = bytes(m.ram[ptr + cix:ptr + cix + 60]).split(b'\x9b')[0].decode('latin1')
    ws = len(s) - len(s.lstrip(' '))
    mt = _re.match(r'-?(\d+\.?\d*|\.\d+)(E[+-]?\d+)?', s[ws:])
    if not mt:
        cpu.p |= 1
        return
    v = _D(mt.group(0))
    b = _sc.decimal_to_bcd(v)
    m.ram[0xD4:0xDA] = b
    m.ram[0xF2] = cix + ws + len(mt.group(0))
    cpu.p &= ~1

def _fasc(m, cpu):
    v = _sc.bcd_to_decimal(bytes(m.ram[0xD4:0xDA]))
    if v == 0:
        t = '0'
    elif _D('0.01') <= abs(v) < _D('1E10'):
        t = format(v.normalize(), 'f')
        if t.startswith('0.'): t = t[1:]
        if t.startswith('-0.'): t = '-' + t[2:]
    else:                                 # as the OS writes it: 1E+10, 1.0E-03
        sign, digits, exp = v.normalize().as_tuple()
        d = ''.join(map(str, digits))
        e = exp + len(d) - 1
        mant = d[0] + ('.' + d[1:] if len(d) > 1 else ('.0' if e < 0 else ''))
        t = ('-' if sign else '') + mant + 'E' + ('+' if e >= 0 else '-') + '%02d' % abs(e)
    b = t.encode()
    m.ram[0x580:0x580 + len(b)] = b
    m.ram[0x580 + len(b) - 1] |= 0x80
    m.ram[0xF3], m.ram[0xF4] = 0x80, 0x05

import math as _math

def _fr(m, a):
    return _sc.bcd_to_decimal(bytes(m.ram[a:a + 6]))

def _set(m, a, v, cpu):
    try:
        v = _D(v)
        if v != 0 and abs(v) >= _D('1E98'):
            raise OverflowError
        if v != 0 and abs(v) < _D('1E-98'):
            v = _D(0)
        m.ram[a:a + 6] = _sc.decimal_to_bcd(v)
        cpu.p &= ~1
    except (OverflowError, ArithmeticError, ValueError):
        cpu.p |= 1

def _bin(op):
    def f(m, cpu):
        a, b = _fr(m, 0xD4), _fr(m, 0xE0)
        try:
            r = op(a, b)
        except (ZeroDivisionError, ArithmeticError):
            cpu.p |= 1
            return
        _set(m, 0xD4, r, cpu)
    return f

def _uni(fn):
    def f(m, cpu):
        x = float(_fr(m, 0xD4))
        try:
            r = fn(x)
        except (ValueError, OverflowError):
            cpu.p |= 1
            return
        _set(m, 0xD4, _D(repr(r)), cpu)
    return f

def _ld(dst):
    def f(m, cpu):
        a = cpu.x | cpu.y << 8
        m.ram[dst:dst + 6] = m.ram[a:a + 6]
    return f

def _st(m, cpu):
    a = cpu.x | cpu.y << 8
    m.ram[a:a + 6] = m.ram[0xD4:0xDA]

def _fmove(m, cpu):
    m.ram[0xE0:0xE6] = m.ram[0xD4:0xDA]

def _zfr0(m, cpu):
    m.ram[0xD4:0xDA] = bytes(6)
    cpu.p &= ~1

def _ifp(m, cpu):
    _set(m, 0xD4, m.ram[0xD4] | m.ram[0xD5] << 8, cpu)

def _fpi(m, cpu):
    v = _fr(m, 0xD4)
    n = int(v.to_integral_value(rounding='ROUND_HALF_UP'))
    if not 0 <= n <= 65535:
        cpu.p |= 1
        return
    m.ram[0xD4], m.ram[0xD5] = n & 255, n >> 8
    cpu.p &= ~1

def _pos(fn):
    def g(x):
        if x <= 0:
            raise ValueError
        return fn(x)
    return g

# --- CIO stand-in ($E456): D: files in a folder on the host -----------------
import os as _os
DISK_DIR = None                           # set by a test: folder that is D1:
PRINTED = bytearray()                     # what was sent to P:
PRINTER_READY = True
DIR_STYLE = 'dos2'
DIR_LOG = []                              # folder commands seen (tests)                        # MyDOS lines; 'sdxs' SDX short form, 'sdx' long


def _resolve(spec):
    """'GAMES>OLD>X.SC' or '<X' -> (host folder, file part); folder None if missing.
    D1: starts at DISK_DIR (as SDX's current directory, < goes above it into
    DISK_DIR/.. only if that is a test disk too: here, never)."""
    folder = DISK_DIR or '.'
    parts = spec.replace(':', '>').split('>')
    for i, p in enumerate(parts[:-1]):
        while p.startswith('<'):
            if _os.path.abspath(folder) == _os.path.abspath(DISK_DIR or '.'):
                return None, parts[-1]
            folder = _os.path.dirname(folder); p = p[1:]
        if p:
            folder = _os.path.join(folder, p.upper())
            if not _os.path.isdir(folder):
                return None, parts[-1]
    last = parts[-1]
    while last.startswith('<'):
        if _os.path.abspath(folder) == _os.path.abspath(DISK_DIR or '.'):
            return None, last.lstrip('<')
        folder = _os.path.dirname(folder); last = last[1:]
    return folder, last
_iocb = {}                                # channel -> [name, data, pos, mode]

def _cio(m, cpu):
    x = cpu.x
    base = 0x340 + x
    cmd = m.ram[base + 2]
    buf = m.ram[base + 4] | m.ram[base + 5] << 8
    ln = m.ram[base + 8] | m.ram[base + 9] << 8
    st = 1
    if cmd == 3:                          # OPEN: name at buf, ATASCII, ends with EOL
        raw = bytes(m.ram[buf:buf + 64]).split(b'\x9b')[0].decode('latin1').strip()
        name = raw.split(':', 1)[1] if ':' in raw else raw
        folder, name = _resolve(name)
        path = _os.path.join(folder, name.upper()) if folder else '/nonexistent/x'
        mode = m.ram[base + 10]
        if raw.upper().startswith('P'):   # the printer: kept in PRINTED
            if PRINTER_READY:
                _iocb[x] = ['P:', bytearray(), 0, 8]
            else:
                st = 138
        elif mode == 6:                     # directory listing
            import fnmatch
            pat = name.upper() or '*.*'
            lines = []
            if folder is None:
                st = 150                  # (no such directory)
            else:
                for f in sorted(_os.listdir(folder)):
                    full = _os.path.join(folder, f)
                    n, _, e = f.upper().partition('.')
                    if _os.path.isdir(full):
                        if DIR_STYLE == 'sdx':
                            lines.append(f'{n:8s}     <DIR>  06-11-26 12:00')
                        elif DIR_STYLE == 'sdxs':
                            lines.append(f'  {n:8s}\xc4\xc9\xd2 002')
                        else:
                            lines.append(f' :{n:8s}    008')
                        continue
                    if fnmatch.fnmatch(f.upper() if e else f.upper() + '.', pat if '.' in pat else pat + '.*'):
                        sz = (_os.path.getsize(full) + 124) // 125
                        if DIR_STYLE == 'sdx':
                            lines.append(f'{n:8s} {e:3s}      {sz} 06-11-26 12:00')
                        else:
                            lines.append(f'  {n:8s}{e:3s} {sz:03d}')
                if DIR_STYLE == 'sdx':
                    lines = ['Volume:    TEST', 'Directory: MAIN', ''] + lines
                lines.append('707 FREE SECTORS')
                _iocb[x] = [None, bytearray(b''.join(l.encode('latin1') + b'\x9b' for l in lines)), 0, 4]
        elif mode & 8:
            if folder is None:
                st = 150                  # (no such directory)
            else:
                _iocb[x] = [path, bytearray(), 0, 8]
        elif _os.path.exists(path):
            _iocb[x] = [path, bytearray(open(path, 'rb').read()), 0, 4]
        else:
            st = 170                      # file not found
    elif cmd == 12:                       # CLOSE
        f = _iocb.pop(x, None)
        if f and f[3] == 8:
            if f[0] == 'P:':
                PRINTED.extend(f[1])
            else:
                open(f[0], 'wb').write(f[1])
    elif cmd == 7:                        # GET CHARS
        f = _iocb.get(x)
        if not f:
            st = 133
        else:
            chunk = f[1][f[2]:f[2] + ln]
            m.ram[buf:buf + len(chunk)] = chunk
            f[2] += len(chunk)
            m.ram[base + 8], m.ram[base + 9] = len(chunk) & 255, len(chunk) >> 8
            if len(chunk) < ln:
                st = 136                  # end of file
    elif cmd == 5:                        # GET RECORD (to EOL)
        f = _iocb.get(x)
        if not f:
            st = 133
        elif f[2] >= len(f[1]):
            st = 136
            m.ram[base + 8], m.ram[base + 9] = 0, 0
        else:
            end = f[1].find(b'\x9b', f[2])
            end = len(f[1]) if end < 0 else end + 1
            chunk = f[1][f[2]:min(end, f[2] + ln)]
            m.ram[buf:buf + len(chunk)] = chunk
            f[2] += len(chunk)
            m.ram[base + 8], m.ram[base + 9] = len(chunk) & 255, len(chunk) >> 8
    elif cmd in (0x20, 0x21):             # RENAME "D1:OLD,NEW" / DELETE
        raw = bytes(m.ram[buf:buf + 96]).split(b'\x9b')[0].decode('latin1').strip()
        spec = raw.split(':', 1)[1] if ':' in raw else raw
        old, _, newn = spec.partition(',')
        folder, fn = _resolve(old)
        path = _os.path.join(folder, fn.upper()) if folder else '/nonexistent/x'
        if cmd == 0x21:
            if _os.path.isfile(path):
                _os.remove(path)
            elif _os.path.isdir(path):        # (a folder: removed, empty or not - the worst case)
                import shutil as _sh
                _sh.rmtree(path)
                DIR_LOG.append(('delete', path))
            else:
                st = 170
        else:
            if _os.path.isfile(path) and newn:
                _os.rename(path, _os.path.join(folder, newn.split(':')[-1].upper()))
            else:
                st = 170
    elif cmd in (42, 43):                 # MKDIR / RMDIR (SpartaDOS X; MyDOS has 42)
        raw = bytes(m.ram[buf:buf + 96]).split(b'\x9b')[0].decode('latin1').strip()
        folder, fn = _resolve(raw.split(':', 1)[1] if ':' in raw else raw)
        path = _os.path.join(folder, fn.upper()) if folder and fn else None
        DIR_LOG.append(('mkdir' if cmd == 42 else 'rmdir', path))
        if path is None:
            st = 150
        elif cmd == 42:
            if _os.path.exists(path):
                st = 151
            else:
                _os.mkdir(path)
        elif not _os.path.isdir(path):
            st = 170
        elif _os.listdir(path):
            st = 167
        else:
            _os.rmdir(path)
    elif cmd == 11:                       # PUT CHARS
        f = _iocb.get(x)
        if not f:
            st = 133
        else:
            f[1] += bytes(m.ram[buf:buf + ln])
    m.ram[base + 3] = st
    cpu.y = st
    cpu.p = (cpu.p & ~0x82) | (0x80 if st >= 128 else 0) | (0 if st else 2)


def _bcd_round(v):
    """v to Atari BCD, rounding the 10th digit half up (as the OS add does:
    SynCalc shows 1234567.89 + .005 as 1234567.90)."""
    from decimal import ROUND_HALF_UP
    v = _D(v)
    if v == 0:
        return bytes(6)
    sign = 0x80 if v < 0 else 0
    v = abs(v)
    exp = 0
    while v >= 100:
        v /= 100
        exp += 1
    while v < 1:
        v *= 100
        exp -= 1
    mm = int((v * _D(100) ** 4).quantize(_D(1), rounding=ROUND_HALF_UP))
    if mm >= 10 ** 10:
        mm //= 100
        exp += 1
    ds = f'{mm:010d}'
    return bytes([sign | (exp + 64)]) + bytes(int(ds[i]) << 4 | int(ds[i + 1]) for i in range(0, 10, 2))


def _addsub_os(a, b, sub):
    """The real OS's FADD/FSUB, byte for byte (FPADD.XEX on Brett's XL: 4,000 cases, 0
    differences): the smaller operand is shifted right by whole bytes and what falls off is
    dropped; a carry shifts the sum right a byte; no rounding. (The emulator's built-in
    AltirraOS rounds instead: SynCalc there shows 1234567.891 as 1234567.90, the real OS .89.)
    Returns the six bytes, or None on overflow."""
    def i(bs):
        return int(''.join(f'{x:02X}' for x in bs))
    b = bytearray(b)
    if sub:
        b[0] ^= 0x80
    a = bytearray(a)
    if b[1] == 0:
        return bytes(a)
    if a[1] == 0:
        return bytes(b)
    if (a[0] & 0x7F) < (b[0] & 0x7F):
        a, b = b, a
    d = (a[0] & 0x7F) - (b[0] & 0x7F)
    if d >= 5:
        return bytes(a)
    ma, mb = i(a[1:]), i(b[1:]) // (100 ** d)
    e, sign = a[0] & 0x7F, a[0] & 0x80
    if (a[0] ^ b[0]) & 0x80 == 0:
        r = ma + mb
        if r >= 100 ** 5:
            r //= 100
            e += 1
            if e > 0x70:
                return None
    else:
        r = ma - mb
        if r < 0:
            r, sign = -r, sign ^ 0x80
        if r == 0:
            return bytes(6)
        while r < 100 ** 4:
            r *= 100
            e -= 1
            if e < 0:
                return bytes(6)
    ds = f'{r:010d}'
    return bytes([sign | e]) + bytes(int(ds[k]) << 4 | int(ds[k + 1]) for k in range(0, 10, 2))


def _addsub(sub):
    def f(m, cpu):
        r = _addsub_os(bytes(m.ram[0xD4:0xDA]), bytes(m.ram[0xE0:0xE6]), sub)
        if r is None:
            cpu.p |= 1
            return
        m.ram[0xD4:0xDA] = r
        cpu.p &= ~1
    return f


HOOKS = {0xE456: _cio, 0xD800: _afp, 0xD8E6: _fasc,
         0xDA66: _addsub(False), 0xDA60: _addsub(True),
         0xDADB: _bin(lambda a, b: a * b), 0xDB28: _bin(lambda a, b: a / b),
         0xDD89: _ld(0xD4), 0xDD98: _ld(0xE0), 0xDDA7: _st, 0xDDB6: _fmove,
         0xDA44: _zfr0, 0xD9AA: _ifp, 0xD9D2: _fpi,
         0xDDC0: _uni(_math.exp), 0xDDCC: _uni(lambda x: 10 ** x),
         0xDECD: _uni(_pos(_math.log)), 0xDED1: _uni(_pos(_math.log10))}

FRAME_CYCLES = 29868                     # NTSC: 1.79 MHz / 59.92 frames per second


def step(m, cpu):
    if cpu.processorCycles - getattr(m, 'frame_at', 0) >= FRAME_CYCLES:
        m.frame_at = cpu.processorCycles      # RTCLOK ticks once a frame
        for a in (0x14, 0x13, 0x12):
            m.ram[a] = (m.ram[a] + 1) & 0xFF
            if m.ram[a]:
                break
    h = HOOKS.get(cpu.pc)
    if h:
        h(m, cpu)
        lo = m.ram[0x100 + ((cpu.sp + 1) & 0xFF)]
        hi = m.ram[0x100 + ((cpu.sp + 2) & 0xFF)]
        cpu.sp = (cpu.sp + 2) & 0xFF
        cpu.pc = ((hi << 8) | lo) + 1
    else:
        cpu.step()


def segments(path):
    d = open(path, 'rb').read()
    p = 0
    while p < len(d):
        if d[p:p + 2] == b'\xff\xff':
            p += 2
        s = d[p] | d[p + 1] << 8
        e = d[p + 2] | d[p + 3] << 8
        p += 4
        yield s, d[p:p + e - s + 1]
        p += e - s + 1


def call(m, cpu, addr, max_steps=50_000_000):
    """Run a subroutine to its RTS (as DOS runs an INI address)."""
    cpu.pc = addr
    cpu.sp = 0xF0
    m.ram[0x0600] = 0x00
    m.ram[0x1F1] = 0xFF
    m.ram[0x1F2] = 0x05
    n = 0
    while cpu.pc != 0x0600 and n < max_steps:
        step(m, cpu)
        n += 1
    return n


def load_xex(m, path, cpu=None):
    """Load the segments in order; INI addresses ($2E2) run as they arrive."""
    for start, data in segments(path):
        m.ram[0x2E2] = m.ram[0x2E3] = 0
        m.ram[start:start + len(data)] = data
        ini = m.ram[0x2E2] | m.ram[0x2E3] << 8
        if cpu is not None and start <= 0x2E2 <= start + len(data) - 1 and ini:
            call(m, cpu, ini)
    return m.ram[0x2E0] | m.ram[0x2E1] << 8


def run(path, stop_at, max_steps=2_000_000, shflok=0x40):
    m = Machine()
    m.ram[0x2BE] = shflok                  # OS boots with caps lock on
    cpu = MPU(memory=m)
    start = load_xex(m, path, cpu)
    cpu.pc = start
    cpu.sp = 0xF0
    # return address for the final RTS: point at a BRK at $0600
    m.ram[0x0600] = 0x00
    m[0x1F0 + 1] = 0x05
    m[0x1F0 + 2] = 0xFF
    steps = 0
    while cpu.pc != stop_at and steps < max_steps:
        step(m, cpu)
        steps += 1
        if steps % 500 == 0:
            m.ram[0x14] = (m.ram[0x14] + 1) & 0xFF   # RTCLOK frame tick
    return m, cpu, steps


def render(m, out):
    v = m.vram
    xdl = (m.regs.get(1, 0) | m.regs.get(2, 0) << 8 | m.regs.get(3, 0) << 16)
    p, y = xdl, 0
    img = Image.new('RGB', (640, 240), (0, 0, 0))
    ovadr = step = chbase = 0
    pal = 1
    log = []
    while True:
        c = v[p] | v[p + 1] << 8
        p += 2
        rpt = 0
        if c & 0x20:
            rpt = v[p]; p += 1
        if c & 0x40:
            ovadr = v[p] | v[p + 1] << 8 | v[p + 2] << 16
            step = v[p + 3] | v[p + 4] << 8
            p += 5
        if c & 0x80:
            p += 2
        if c & 0x100:
            chbase = v[p] * 0x800; p += 1
        if c & 0x200:
            p += 5
        if c & 0x400:
            p += 4
        if c & 0x800:
            pal = (v[p] >> 4) & 3
            p += 2
        lines = rpt + 1
        if c & 0x01 and c & 0x1000:
            log.append('WARNING: HR set on a text-mode entry')
        log.append(f'XDLC {c:04X} lines {lines} ovadr {ovadr:05X} step {step} chbase {chbase:05X} pal {pal}')
        for ln in range(lines):
            if c & 0x01 and y < 240:              # text mode, 80 columns
                row, sub = divmod(ln, 8)
                for col in range(80):
                    a = ovadr + row * step + col * 2
                    ch, at = v[a], v[a + 1]
                    bits = v[chbase + ch * 8 + sub]
                    fg = m.pal[pal][at & 0x7F]
                    bg = m.pal[pal][at] if at & 0x80 else (0, 0, 0)
                    for b in range(8):
                        img.putpixel((col * 8 + b, y), fg if bits & (0x80 >> b) else bg)
            y += 1
        if c & 0x8000:
            # the card keeps the last entry's mode after the XDL ends, to the end of the frame
            ln = lines
            while c & 0x01 and not c & 0x04 and y < 240:
                row, sub = divmod(ln, 8)
                for col in range(80):
                    a = ovadr + row * step + col * 2
                    ch, at = v[a], v[a + 1]
                    bits = v[chbase + ch * 8 + sub]
                    fg = m.pal[pal][at & 0x7F]
                    bg = m.pal[pal][at] if at & 0x80 else (0, 0, 0)
                    for b in range(8):
                        img.putpixel((col * 8 + b, y), fg if bits & (0x80 >> b) else bg)
                y += 1
                ln += 1
            break
    img = img.resize((1280, 480), Image.NEAREST)
    img.save(out)
    return log


if __name__ == '__main__':
    xex, lab, out = sys.argv[1:4]
    labels = {}
    for line in open(lab):
        parts = line.split()
        if len(parts) == 3:
            labels[parts[2]] = int(parts[1], 16)
    m, cpu, steps = run(xex, labels['MAIN.LOOP'])
    print(f'reached MAIN.LOOP after {steps} instructions' if cpu.pc == labels['MAIN.LOOP'] else f'STOPPED at {cpu.pc:04X}')
    print('VIDEO_CONTROL', m.regs.get(0), ' MEMAC ctrl', hex(m.regs.get(0x1E, 0)), ' bank', hex(m.regs.get(0x1F, 0)))
    print('SDLSTL', hex(m.ram[0x230] | m.ram[0x231] << 8), ' COLOR4', m.ram[0x2C8])
    print('palette 1 entries set:', [i for i, c in enumerate(m.pal[1]) if c != (0, 0, 0)])
    for l in render(m, out):
        print(l)
