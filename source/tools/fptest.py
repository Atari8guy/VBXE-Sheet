"""Milestone 10 step 2: fp.asm's multiply and divide against exact arithmetic, truncated to ten
digits (as the OS math pack does), on random Atari BCD numbers; and their cycle counts."""
import sys, random
from decimal import Decimal as D, getcontext
import vbxesim
from drive import Sheet

getcontext().prec = 60
xex, lab = sys.argv[1:3]
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
MUL, DIV = L['FP_MUL'], L['FP_DIV']


def rnd_num(r):
    e = r.randint(0x40 - 6, 0x40 + 6)
    b0 = r.randint(1, 99)
    rest = [r.randint(0, 99) for _ in range(4)]
    if r.random() < 0.3:                      # short numbers, like most typed in
        k = r.randint(0, 4)
        rest = rest[:k] + [0] * (4 - k)
    sign = 0x80 if r.random() < 0.3 else 0
    tobcd = lambda v: (v // 10) << 4 | v % 10
    return bytes([sign | e, tobcd(b0)] + [tobcd(v) for v in rest])


def value(b):
    if b[1] == 0:
        return D(0)
    mant = int(''.join(f'{x:02X}' for x in b[1:]))
    v = D(mant) * D(100) ** ((b[0] & 0x7F) - 0x40 - 4)
    return -v if b[0] & 0x80 else v


def model(a, b, op):
    """Exact result truncated to five base-100 bytes, as Atari BCD."""
    x = value(a) * value(b) if op == '*' else value(a) / value(b)
    if x == 0:
        return bytes(6)
    sign = 0x80 if x < 0 else 0
    x = abs(x)
    e = 0
    while x >= 100:
        x /= 100
        e += 1
    while x < 1:
        x *= 100
        e -= 1
    mm = int(x * D(100) ** 4)                # truncated
    ds = f'{mm:010d}'
    return bytes([sign | (e + 0x40)]) + bytes(int(ds[i]) << 4 | int(ds[i + 1]) for i in range(0, 10, 2))


def run(addr, a, b):
    m.ram[0xD4:0xDA] = a
    m.ram[0xE0:0xE6] = b
    c0 = cpu.processorCycles
    vbxesim.call(m, cpu, addr)
    return bytes(m.ram[0xD4:0xDA]), cpu.processorCycles - c0, cpu.p & 1, bytes(m.ram[0xE0:0xE6])


def bcd2int(bs):
    return int(''.join(f'{x:02X}' for x in bs))


def int2bcd(v, n=5):
    ds = f'{v:0{2 * n}d}'
    return [int(ds[i]) << 4 | int(ds[i + 1]) for i in range(0, 2 * n, 2)]


def model_add(a, b, sub):
    """The OS's FADD/FSUB as fpadd.asm does it: align by dropping bytes, no guard digits."""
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
    ma, mb = bcd2int(a[1:]), bcd2int(b[1:]) // (100 ** d)
    e, sign = a[0] & 0x7F, a[0] & 0x80
    if (a[0] ^ b[0]) & 0x80 == 0:
        r = ma + mb
        if r >= 100 ** 5:
            r //= 100
            e += 1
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
    return bytes([sign | e] + int2bcd(r))


def rnd_near(r):
    """Pairs with exponents close together, to exercise the alignment."""
    a = rnd_num(r)
    b = bytearray(rnd_num(r))
    b[0] = (b[0] & 0x80) | max(1, min(0x7F, (a[0] & 0x7F) + r.randint(-6, 6)))
    if r.random() < 0.1:
        b[1:] = a[1:]
    return a, bytes(b)


r = random.Random(1)
ok = True
for name, sub in ((('+', False), ('-', True)) if 'FP_ADD' in L else ()):
    bad, cyc = 0, []
    for i in range(4000):
        a, b = rnd_near(r)
        got, n, c, fr1 = run(L['FP_SUB'] if sub else L['FP_ADD'], a, b)
        want = model_add(a, b, sub)
        cyc.append(n)
        if got != want or c or fr1 != b:
            bad += 1
            if bad <= 5:
                print(f'   {a.hex()} {name} {b.hex()}: got {got.hex()} want {want.hex()} C={c}')
    print(f'{"PASS" if not bad else "FAIL"} {name}: 4000 random cases, {bad} wrong; cycles avg {sum(cyc) // len(cyc)}, max {max(cyc)}')
    ok &= not bad
for a, b, sub, want, wc in [
        (bytes([0x40, 1, 0, 0, 0, 0]), bytes([0x40, 1, 0, 0, 0, 0]), True, bytes(6), 0),
        (bytes([0x40, 0x99, 0x99, 0x99, 0x99, 0x99]), bytes([0x3C, 0x01, 0, 0, 0, 0]), False, bytes([0x41, 1, 0, 0, 0, 0]), 0),
        (bytes([0x40, 1, 0, 0, 0, 0]), bytes([0x3B, 0x99, 0, 0, 0, 0]), True, bytes([0x40, 1, 0, 0, 0, 0]), 0),
        (bytes([0x70, 0x99, 0, 0, 0, 0]), bytes([0x70, 0x50, 0, 0, 0, 0]), False, None, 1),
        (bytes(6), bytes([0x40, 5, 0, 0, 0, 0]), True, bytes([0xC0, 5, 0, 0, 0, 0]), 0)] if 'FP_ADD' in L else []:
    got, n, c, _ = run(L['FP_SUB'] if sub else L['FP_ADD'], a, b)
    good = c == wc and (want is None or got == want)
    print(('PASS' if good else 'FAIL') + f' {a.hex()} {"-" if sub else "+"} {b.hex()} -> {got.hex()} C={c}')
    ok &= good
for op, addr in (('*', MUL), ('/', DIV)):
    bad, cyc, worst = 0, [], 0
    for i in range(3000):
        a, b = rnd_num(r), rnd_num(r)
        got, n, c, fr1 = run(addr, a, b)
        want = model(a, b, op)
        cyc.append(n)
        if got != want or c or fr1 != b:
            bad += 1
            if bad <= 5:
                print(f'   {a.hex()} {op} {b.hex()}: got {got.hex()} want {want.hex()} C={c}')
    print(f'{"PASS" if not bad else "FAIL"} {op}: 3000 random cases, {bad} wrong; '
          f'cycles avg {sum(cyc) // len(cyc)}, max {max(cyc)}')
    ok &= not bad

# special cases
for a, b, op, want_c, want in [
        (bytes(6), rnd_num(r), '*', 0, bytes(6)),
        (rnd_num(r), bytes(6), '/', 1, None),
        (bytes(6), bytes([0x40, 1, 0, 0, 0, 0]), '/', 0, bytes(6)),
        (bytes([0x70, 0x99, 0, 0, 0, 0]), bytes([0x41, 0x99, 0, 0, 0, 0]), '*', 1, None),   # overflow
        (bytes([0x40, 1, 0, 0, 0, 0]), bytes([0x40, 3, 0, 0, 0, 0]), '/', 0, bytes([0x3F, 0x33, 0x33, 0x33, 0x33, 0x33])),
        (bytes([0x40, 0x10, 0, 0, 0, 0]), bytes([0x40, 0x10, 0, 0, 0, 0]), '*', 0, bytes([0x41, 1, 0, 0, 0, 0]))]:
    got, n, c, _ = run(MUL if op == '*' else DIV, a, b)
    good = c == want_c and (want is None or got == want)
    print(('PASS' if good else 'FAIL') + f' {a.hex()} {op} {b.hex()} -> {got.hex()} C={c}')
    ok &= good
print('ALL PASS' if ok else 'SOME FAILED')
