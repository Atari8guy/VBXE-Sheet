"""Milestone 5 step 2 test: every @function, ranges, @IF with AND/OR/NOT, nesting.
Results are read from the cell records (all 10 digits) and compared with Python;
the ENCTEST cases use the values SynCalc 1985 itself showed for them."""
import math
import sys
from decimal import Decimal
from drive import Sheet
import syncalc

xex, lab, outdir = sys.argv[1:4]
s = Sheet(xex, lab)
L, m = s.L, s.m
m.ram[L['LAST_DIR']] = 0                          # entries move down


def value(c, r):
    ia = 0x10000 + r * 256 + c * 2
    p = m.vram[ia] | m.vram[ia + 1] << 8
    if not p:
        return None
    a = 0x20000 + p * 16
    if m.vram[a + 2] & 0x20:
        return 'E'
    return float(syncalc.bcd_to_decimal(bytes(m.vram[a + 4:a + 10])))


def nav(*keys):
    s.press(*keys)
    m.ram[L['LAST_DIR']] = 0                      # back to moving down after Return


def column(entries):
    for e in entries:
        s.enter(e)


# data: B1.. as in the SynCalc encoder test (price, qty, total, rate, tax ...)
price, qty, rate = 1234.5, 3, .05
total = price * qty
tax = total * rate
nav('right')                                  # B1
column(['1234.5', '3', '+B1*B2', '.05', '+B3*B4', '+B1/7', '-B5', 'JUNE'])
nav('down')                                   # B9 blank
column(['-1000', '400', '400', '400'])            # B10:B13 (manual's NPV example)
nav('home', 'right', 'right')                 # C1:C4 lookup keys, E1:E4 results
column(['2.3', '3.45', '5.89', '7.42'])
nav('home', 'right', 'right', 'right', 'right')
column(['10', '12', '13', '14'])

vals = [price, qty, total]
mean = sum(vals) / 3
var = sum((v - mean) ** 2 for v in vals) / 2
i = rate / 12
E = 'E'
cases = [
    # maths (manual examples where it gives one)
    ('@SQRT(B2)', math.sqrt(3)), ('@SQRT(16)', 4), ('@INT(B6)', 176), ('@INT(-B6)', -176),
    ('@INT(3.129)', 3), ('@ABS(B7)', tax), ('@ABS(-3.29)', 3.29), ('@EXP(1)', math.e),
    ('@EXP(1.258)', 3.5183776), ('@LN(B2)', math.log(3)), ('@LN(1.258)', .22952316),
    ('@LOG(1000)', 3), ('@LOG(1.258)', .09968064), ('@PI', math.pi),
    ('@SIN(@PI/2)', 1), ('@COS(0)', 1), ('@COS(.3)', .9553365), ('@SIN(2)', math.sin(2)),
    ('@COS(10)', math.cos(10)), ('@SIN(-7.5)', math.sin(-7.5)), ('@TAN(.5)', math.tan(.5)),
    ('@ASIN(.5)', math.asin(.5)), ('@ASIN(-.3)', -.3046926540), ('@ACOS(.5)', math.acos(.5)),
    ('@ACOS(-.3)', 1.8754889), ('@ATAN(1)', math.atan(1)), ('@ATAN(-.3)', -.29145679),
    ('@ATAN(-20)', math.atan(-20)), ('@ASIN(1)', math.pi / 2),
    # statistics (SynCalc's own results for the encoder test)
    ('@SUM(B1:B3)', sum(vals)), ('@MIN(B1:B3)', min(vals)), ('@MAX(B1:B3)', max(vals)),
    ('@AVG(B1:B3)', mean), ('@MEAN(B1:B3)', sum(vals) / 2), ('@CNT(B1:B3)', 3),
    ('@RNG(B1:B3)', max(vals) - min(vals)), ('@VAR(B1:B3)', var), ('@SD(B1:B3)', math.sqrt(var)),
    ('@CNT(B1:B9)', 7), ('@SUM(B3:B1)', sum(vals)), ('@SUM(B1,B2,10)', price + qty + 10),
    ('@MAX(B8:B9)', 0), ('@SUM(B1:B2)*2+@AVG(B1:B2)', (price + qty) * 2 + (price + qty) / 2),
    ('@SUM(@SUM(B1:B2),B2*2)', price + qty + 6),
    # financial
    ('@FV(100,B4,10)', 100 * ((1 + rate) ** 10 - 1) / rate), ('@FV(1000,.1,12)', 21384.28377),
    ('@PMT(B3,B4/12,36)', total * i / (1 - (1 + i) ** -36)), ('@PMT(1000,.1,12)', 146.76332),
    ('@NPV(B1:B3,B4)', sum(v / (1 + rate) ** (k + 1) for k, v in enumerate(vals))),
    ('@NPV(B10:B13,.1)', sum(v / 1.1 ** (k + 1) for k, v in enumerate([-1000, 400, 400, 400]))),
    ('@LOOKUP(3.45,C1:C4,2)', 12), ('@LOOKUP(6,C1:C4,2)', 13), ('@LOOKUP(100,C1:C4,2)', 14),
    ('@LOOKUP(1,C1:C4,2)', 10), ('@LOOKUP(25,B1:C1,1)', 2.3), ('@IF (B2>2 THEN 1 ELSE 0)', 1),
    # @IF
    ('@IF B2>2 THEN 1 ELSE 0', 1), ('@IF B2>2 AND B1<1000 THEN 1 ELSE 0', 0),
    ('@IF B2>5 OR B1>1000 AND B2=3 THEN 1 ELSE 0', 1),
    ('@IF (B2>5 OR B1>1000) AND B2=4 THEN 1 ELSE 0', 0),
    ('@IF (B2+1)*2>7 THEN 1 ELSE 0', 1), ('@IF ((B2+1)*2>9) OR (B2=3) THEN 1 ELSE 0', 1),
    ('@IF B9=0 THEN 0 ELSE 1/B9', 0), ('@IF B2=3 THEN 1/0 ELSE 2', E),
    ('@IF B2=3 THEN @IF B1>2000 THEN 7 ELSE 8 ELSE 9', 8),
    ('+1+@IF B2=3 THEN 10 ELSE 20', 11), ('@IF B2<>3 THEN 1 ELSE @SUM(B1:B2)', price + qty),
    ('@IF B1>=1234.5 THEN 1 ELSE 0', 1), ('@IF B1<=1234 THEN 1 ELSE 0', 0),
    # NOT (the encoder test's nine, on this sheet's cells)
    ('@IF NOT B2>5 THEN 1 ELSE 0', 1), ('@IF NOT (B2>5 OR B1<1) THEN 1 ELSE 0', 1),
    ('@IF NOT (B2=3 AND B1>2000) THEN 1 ELSE 0', 1), ('@IF B2=3 AND NOT B1>2000 THEN 1 ELSE 0', 1),
    ('@IF NOT NOT B2=3 THEN 1 ELSE 0', 1), ('@IF NOT (B2<>3) OR B2>9 THEN 1 ELSE 0', 1),
    ('@IF NOT B2=3 THEN 1 ELSE 0', 0), ('@IF NOT (B2=3 OR B1>9999) THEN 1 ELSE 0', 0),
    ('@IF NOT ((B1+B2)*2<B3 AND (B2<1 OR B2>2)) THEN @IF NOT B2=3 THEN 7 ELSE 8 ELSE 9', 9),
    # square roots and powers over the whole range
    ('@SQRT(.0004)', .02), ('@SQRT(2E-7)', math.sqrt(2e-7)), ('@SQRT(12345678)', math.sqrt(12345678)),
    ('@SQRT(99.99)', math.sqrt(99.99)), ('@SQRT(1E97)', math.sqrt(1e97)), ('@SQRT(5E-90)', math.sqrt(5e-90)),
    ('2^-2', .25), ('(-2)^3', -8), ('1.5^2.5', 1.5 ** 2.5), ('1.01^99', 1.01 ** 99), ('+B1^0', 1),
    ('(-2)^.5', E),
    # errors
    ('@SQRT(-1)', E), ('@LN(0)', E), ('@ASIN(2)', E), ('@AVG(B8:B9)', E), ('@MEAN(B1)', E),
    ('@FV(100,0,10)', E),
]
nav('home', 'right', 'right', 'right')        # column D
for f, _ in cases:
    s.enter(f)

ok = True
for r, (f, want) in enumerate(cases):
    got = value(3, r)
    if want == E or got == E:
        good = got == want
    else:
        good = got is not None and math.isclose(got, want, rel_tol=1e-7, abs_tol=2e-6)
    s.check(good, f'D{r + 1:<3} {f:58s} = {got!r:24} (want {want!r})')

# entries that must be refused
nav('home')
for bad in ('@SUM(', '@IF B1 THEN 1 ELSE 2', '@IF B1>1 THEN 1', '@SQRT(1,2)', '@NPV(3,4)',
            '@IF B1>1 AND THEN 1 ELSE 2', '@LOOKUP(1,C1:C4)', '+NOT B1'):
    s.type(bad)
    s.key(0x0C)
    s.check(s.v('EDITING') == 1, f'{bad}: rejected')
    s.press('esc')

# formulas come back as text
for r in (29, 57, [f for f, _ in cases].index('2^-2')):
    nav('home', 'right', 'right', 'right')
    for _ in range(r):
        s.press('down')
    got = s.row(1)[8:68].strip()
    s.check(got == cases[r][0], f'D{r + 1} entry line shows {got!r}')
s.render(f'{outdir}/m5_step2.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
