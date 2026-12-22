"""Accuracy of @SIN @COS @TAN @ATAN @ASIN @ACOS in the simulator (whose add, multiply and divide
are the real machine's): error of the 9 figures a cell shows (truncated, as the real OS displays)
against the true value, over many arguments. Usage: trigacc.py xex lab"""
import sys, math, random
from decimal import Decimal as D, getcontext
import vbxesim
from drive import Sheet

getcontext().prec = 40
s = Sheet(*sys.argv[1:3])
m, cpu, L = s.m, s.cpu, s.L


def tobcd(x):
    if x == 0:
        return bytes(6)
    sign = 0x80 if x < 0 else 0
    x = abs(D(repr(x)))
    e = 0
    while x >= 100:
        x /= 100
        e += 1
    while x < 1:
        x *= 100
        e -= 1
    mm = int(x * D(100) ** 4)
    ds = f'{mm:010d}'
    return bytes([sign | (e + 0x40)]) + bytes(int(ds[i]) << 4 | int(ds[i + 1]) for i in range(0, 10, 2))


def frombcd(b):
    if b[1] == 0:
        return D(0)
    mant = int(''.join(f'{x:02X}' for x in b[1:]))
    v = D(mant) * D(100) ** ((b[0] & 0x7F) - 0x40 - 4)
    return -v if b[0] & 0x80 else v


def call(name, x):
    m.ram[0xD4:0xDA] = tobcd(x)
    vbxesim.call(m, cpu, L[name])
    return frombcd(bytes(m.ram[0xD4:0xDA]))


def units9(got, true):
    """Difference in units of the 9th significant figure of the true value."""
    if true == 0:
        return 0
    e = D(true).copy_abs().adjusted()
    return float((D(got) - D(true)) / (D(10) ** (e - 8)))


FUNCS = [('M_SIN', math.sin, lambda r: r.uniform(-7, 7)), ('M_COS', math.cos, lambda r: r.uniform(-7, 7)),
         ('M_TAN', math.tan, lambda r: r.uniform(-1.5, 1.5)), ('M_ATAN', math.atan, lambda r: r.uniform(-20, 20)),
         ('M_ASIN', math.asin, lambda r: r.uniform(-.99, .99)), ('M_ACOS', math.acos, lambda r: r.uniform(-.99, .99))]
r = random.Random(3)
for name, f, gen in FUNCS:
    if name not in L:
        continue
    errs = []
    for i in range(300):
        x = round(gen(r), 4)
        xb = float(frombcd(tobcd(x)))
        errs.append(units9(call(name, x), D(repr(f(xb)))))
    a = sorted(abs(e) for e in errs)
    print(f'{name:7s} 9th figure: mean |err| {sum(a) / len(a):5.2f}, 95% {a[int(.95 * len(a))]:5.2f}, max {a[-1]:5.2f}, '
          f'bias {sum(errs) / len(errs):+5.2f}')
for name, x, f in [('M_SIN', 2.5, math.sin), ('M_COS', 2.5, math.cos), ('M_TAN', 2.5, math.tan),
                   ('M_ASIN', .125, math.asin), ('M_ACOS', .125, math.acos), ('M_ATAN', 2.5, math.atan)]:
    print(f'   {name}({x}) = {call(name, x):.12}  true {f(x):.12}')
