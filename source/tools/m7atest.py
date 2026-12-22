"""Milestone 7 step 1: every number format against SynCalc 1985's own screen
(the reference sheet FM.SC was loaded in SynCalc and its display read off)."""
import os, shutil, sys
import vbxesim
from drive import Sheet
sys.path.insert(0, os.path.dirname(__file__))
from fmtref import FMTS, VALS

xex, lab, outdir, fm = sys.argv[1:5]
disk = os.path.join(outdir, 'disk'); os.makedirs(disk, exist_ok=True)
vbxesim.DISK_DIR = disk
shutil.copy(fm, os.path.join(disk, 'FM.SC'))
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])

# what SynCalc 1985 showed, row by row (format name -> the five values)
SC = {
 'fixed2': ['1234.50', '-1234.50', '0.00', '0.00', '1234567.90'],
 'fixed0': ['1235', '-1235', '0', '0', '1234568'],
 'fixed4': ['1234.5000', '-1234.5000', '0.0000', '0.0040', '1234567.8900'],
 'dollars': ['$1234.50', '-$1234.50', '$0.00', '$0.00', '$1234567.90'],
 'commas': ['1,234.50', '-1,234.50', '0.00', '0.00', '1,234,567.90'],
 '$ ,': ['$1,234.50', '-$1,234.50', '$0.00', '$0.00', '$1,234,567.90'],
 'pct': ['123450.00%', '-123450.00%', '0.00%', '0.40%', '123456789.00%'],
 'pct0': ['123450%', '-123450%', '0%', '0%', '123456790%'],
 'paren': ['1234.50 ', '(1234.50)', '0.00 ', '0.00 ', '1234567.90 '],
 'drcr': ['1234.50 DR', '1234.50 CR', '0.00 DR', '0.00 DR', '1234567.90 DR'],
 'par$,': ['$1,234.50 ', '($1,234.50)', '$0.00 ', '$0.00 ', '$1,234,567.90 '],
 'sci3': ['1.23+03', '-1.23+03', '0.00+00', '4.00-03', '1.23+06'],
 'sci6': ['1.23450+03', '-1.23450+03', '0.00000+00', '4.00000-03', '1.23457+06'],
 'eng4': ['1.235+03', '-1.235+03', '0.000+00', '4.000-03', '1.235+06'],
 'flt4': ['1234.5', '-1234.5', '0.000', '0.004000', '1234567.9'],
 'flt8': ['1234.5000', '-1234.5000', '0.0000000', '0.0040000000', '1234567.9'],
 'marg3': ['1234.50', '-1234.50', '0.00', '0.00', '1234567.90'],
 'mar2L': ['1234.50', '-1234.50', '0.00', '0.00', '1234567.90'],
 'centre': ['1234.50', '-1234.50', '0.00', '0.00', '1234567.90'],
 'sci3()': ['1.23+03 ', '(1.23+03)', '0.00+00 ', '4.00-03 ', '1.23+06 '],
 'pct$': ['$123450.00%', None, None, None, None],     # only the first row was on screen
}

# SynCalc was read off in the emulator, whose built-in OS (AltirraOS) rounds in FADD; the real
# OS does not (FPADD.XEX, 2026-11-07), so on a real Atari SynCalc and VBXE Sheet both show
# 1234567.891 (stored as 1234567.89) at two decimals as .89, not .90.
for k, row in SC.items():
    if row[4]:
        row[4] = row[4].replace('1234567.90', '1234567.89').replace('234,567.90', '234,567.89').replace('123456790%', '123456789%')
W = 16


def field(text, kw):
    mg = kw.get('margin', 0)
    j = kw.get('just', 'R')
    if j == 'L':
        return (' ' * mg + text).ljust(W)
    if j == 'C':
        p = (W - len(text)) // 2
        return (' ' * p + text).ljust(W)
    return (text + ' ' * mg).rjust(W)


load('D1:FM.SC')
rows = {}
want_rows = len(FMTS) * len(VALS)
s.press('home')
s.press('right')
while len(rows) < want_rows:
    top = s.v('TOP_R')
    for i in range(20):
        rows[top + i] = s.row(3 + i)[18:18 + W]
    for _ in range(20):
        s.press('down')
r = 0
for name, kw in FMTS:
    for vi, v in enumerate(VALS):
        want = SC[name][vi]
        if want is not None:
            got = rows[r]
            s.check(got == field(want, kw), f'{name:7s} {v:12s} {got!r} (SynCalc {field(want, kw)!r})')
        r += 1
s.render(f'{outdir}/m7a_formats.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
