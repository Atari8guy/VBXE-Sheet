"""Milestone 5 step 1 test: formula entry, evaluation, errors, editing, recalc."""
import sys
from drive import Sheet

xex, lab, outdir = sys.argv[1:4]
s = Sheet(xex, lab)
s.m.ram[s.L['LAST_DIR']] = 0                      # entries move down

entries = [
    ('10', '10.00'),                              # A1
    ('20', '20.00'),                              # A2
    ('+A1+A2', '30.00'),                          # A3
    ('+A3*2-A1/4', '57.50'),                      # A4
    ('+(A1+A2)*(A2-A1)', '300.00'),               # A5
    ('2^10', '1024.00'),                          # A6
    ('-2^3', '-8.00'),                            # A7
    ('+A1/0', 'EEEEEEEE'),                        # A8: divide by zero (a space first; stripped here)
    ('+A8+1', '1.00'),                            # A9: an E cell counts as 0 (as in SynCalc)
    ('+[A1]*3', '30.00'),                         # A10: absolute reference
    ('+B1', '0.00'),                              # A11: B1 is a label (below)
    ('+A13*2', '10.00'),                          # A12: refers below
    ('5', '5.00'),                                # A13
    ('@SUM(A1:A2)', '30.00'),                     # A14
    ('-(A1-A2)/2+.5', '5.50'),                    # A15
]
for i, (text, _) in enumerate(entries):
    s.enter(text)
s.key(0x87)                                       # B1 is in column B, row 1
s.press('home', 'right')
s.enter('TEXT')
for i, (text, want) in enumerate(entries):
    got = s.cell_text(0, i).strip()
    s.check(got == want, f'A{i + 1}: {text:20s} shows {got!r} (want {want!r})')

# edit A1 -> everything that depends on it follows
s.press('home')
s.key(0x0C)
s.check(s.row(1)[8:20].strip() == '10', 'Return on A1 shows its number for editing')
s.press('bs', 'bs')
n = s.enter('100')
s.check(s.cell_text(0, 2).strip() == '120.00' and s.cell_text(0, 3).strip() == '215.00',
        'A1 changed to 100: A3 = 120, A4 = 215 after recalc')
print(f'   (Return with recalc of {len(entries)} cells took {n} instructions, about {n * 4 / 1.79e6:.2f} s at 1.79 MHz)')

# formulas come back as text
for r, want in ((2, '+A1+A2'), (4, '(A1+A2)*(A2-A1)'), (9, '[A1]*3'), (13, '@SUM(A1:A2)'), (14, '-(A1-A2)/2+.5')):
    s.press('home')
    for _ in range(r):
        s.press('down')
    got = s.row(1)[8:40].strip()
    s.check(got == want, f'A{r + 1} entry line shows {got!r}')

# a syntax error keeps the editor open with a message
s.press('home')
for _ in range(15):
    s.press('down')
s.type('+A1+')
s.key(0x0C)
s.check('Syntax error' in s.row(23) and s.v('EDITING') == 1, '+A1+ : "Syntax error", still editing')
s.press('esc')
for bad in ('+A1+*2', '+(A1', '+ZZ1', '+A256', '@FOO(1)'):
    s.type(bad)
    s.key(0x0C)
    s.check(s.v('EDITING') == 1, f'{bad}: rejected')
    s.press('esc')
s.render(f'{outdir}/m5_step1.png')
print('ALL PASS' if s.ok else 'SOME FAILED')
