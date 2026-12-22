"""Builds REF.SC, the reference sheet for comparing SynCalc and VBXE Sheet on the real machine:
every function and operator, with its inputs, column A a description, column B the formula,
all shown in scientific notation with 9 significant figures. Also writes REF_LAYOUT.TXT."""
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
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])
PANE = L['PANE']


def expert(text):
    m.ram[0x2FC] = s.code['/']
    while m.ram[0x2FC] != 0xFF:
        vbxesim.step(m, cpu)
    for _ in range(200000):
        vbxesim.step(m, cpu)
    for ch in text:
        dkey(s.code[ch])
    m.ram[0x2FC] = 0x0C
    run_to_loop()


def put(a, text):
    expert('G' + a)
    s.type(text)
    s.key(0x0C)


INPUTS = [('A1', 'VBXE SHEET / SYNCALC REFERENCE'),
          ('A3', 'X'), ('B3', '2.5'), ('A4', 'Y'), ('B4', '-3'), ('A5', 'Z'), ('B5', '.125'),
          ('A6', 'N'), ('B6', '7'), ('A7', 'RATE'), ('B7', '.08'), ('A8', 'TERM'), ('B8', '12'),
          ('A9', 'AMOUNT'), ('B9', '1000'), ('A10', 'ERROR CELL'), ('B10', '1/0'),
          ('D2', 'LIST'), ('D3', '12'), ('D4', '3.5'), ('D5', '-4'), ('D6', '0'), ('D7', '100'),
          ('D8', '7.25'), ('D9', '200000'), ('D10', '.001'), ('D11', '42'), ('D12', '15'),
          ('F2', 'KEY'), ('G2', 'VALUE'),
          ('F3', '1'), ('F4', '5'), ('F5', '10'), ('F6', '20'), ('F7', '50'), ('F8', '100'),
          ('G3', '10'), ('G4', '50'), ('G5', '100'), ('G6', '200'), ('G7', '500'), ('G8', '1000'),
          ('A13', 'TEST'), ('B13', 'RESULT')]

TESTS = [
    ('X+Y', '+B3+B4'), ('X-Y', '+B3-B4'), ('X*Y', '+B3*B4'), ('X/Y', '+B3/B4'),
    ('X^2', '+B3^2'), ('N^Z', '+B6^B5'), ('-X', '-B3'), ('(X+Y)*Z', '(B3+B4)*B5'),
    ('X+Y*Z', '+B3+B4*B5'), ('2^3^2', '2^3^2'), ('Y^2', '+B4^2'), ('1/3', '1/3'), ('2/3', '2/3'),
    ('1/3+2/3', '1/3+2/3'), ('1-1/3-2/3', '1-1/3-2/3'), ('1E10*1E10', '1E10*1E10'),
    ('1E-50*1E-50', '1E-50*1E-50'), ('1E50*1E50', '1E50*1E50'), ('1/0', '1/0'), ('0/5', '0/5'),
    ('1234567.891+.005', '1234567.891+.005'), ('2.1-2', '2.1-2'), ('.1+.2', '.1+.2'),
    ('100000*100000/3', '100000*100000/3'), ('[X]*2', '+[B3]*2'),
    ('ABS(Y)', '@ABS(B4)'), ('INT(X)', '@INT(B3)'), ('INT(-X)', '@INT(-B3)'),
    ('SQRT(N)', '@SQRT(B6)'), ('SQRT(2)', '@SQRT(2)'), ('LOG(AMOUNT)', '@LOG(B9)'),
    ('LN(N)', '@LN(B6)'), ('EXP(Z)', '@EXP(B5)'), ('EXP(1)', '@EXP(1)'),
    ('SIN(X)', '@SIN(B3)'), ('COS(X)', '@COS(B3)'), ('TAN(X)', '@TAN(B3)'),
    ('ASIN(Z)', '@ASIN(B5)'), ('ACOS(Z)', '@ACOS(B5)'), ('ATAN(X)', '@ATAN(B3)'), ('PI', '@PI'),
    ('SUM(LIST)', '@SUM(D3:D12)'), ('MIN(LIST)', '@MIN(D3:D12)'), ('MAX(LIST)', '@MAX(D3:D12)'),
    ('AVG(LIST)', '@AVG(D3:D12)'), ('MEAN(LIST)', '@MEAN(D3:D12)'), ('CNT(LIST)', '@CNT(D3:D12)'),
    ('RNG(LIST)', '@RNG(D3:D12)'), ('VAR(LIST)', '@VAR(D3:D12)'), ('SD(LIST)', '@SD(D3:D12)'),
    ('SUM(D3:D5,X,10)', '@SUM(D3:D5,B3,10)'), ('SUM WITH LABELS', '@SUM(A3:B5)'),
    ('FV(1000,.1,12)', '@FV(1000,.1,12)'), ('FV(AMT,RATE,TERM)', '@FV(B9,B7,B8)'),
    ('PMT(1000,.1,12)', '@PMT(1000,.1,12)'), ('PMT(AMT,RATE,TERM)', '@PMT(B9,B7,B8)'),
    ('NPV(D3:D6,.1)', '@NPV(D3:D6,.1)'), ('NPV(LIST,RATE)', '@NPV(D3:D12,B7)'),
    ('LOOKUP(7)', '@LOOKUP(7,F3:F8,1)'), ('LOOKUP(100)', '@LOOKUP(100,F3:F8,1)'),
    ('LOOKUP(0)', '@LOOKUP(0,F3:F8,1)'), ('LOOKUP(N)', '@LOOKUP(B6,F3:F8,1)'),
    ('IF X>Y', '@IF B3>B4 THEN 1 ELSE 0'), ('IF X<Y', '@IF B3<B4 THEN 1 ELSE 0'),
    ('IF X=2.5', '@IF B3=2.5 THEN 10 ELSE 20'), ('IF X<>2.5', '@IF B3<>2.5 THEN 10 ELSE 20'),
    ('IF <= AND >=', '@IF B3<=2.5 AND B4>=-3 THEN 1 ELSE 0'), ('IF > OR <', '@IF B3>9 OR B4<0 THEN 1 ELSE 0'),
    ('IF (OR) AND', '@IF (1<2 OR 1<2) AND 1>2 THEN 1 ELSE 0'),
    ('ERROR+1', '+B10+1'), ('SUM WITH ERROR', '@SUM(B9:B10)'), ('CNT WITH ERROR', '@CNT(B9:B10)'),
]

expert('FGS')
expert('FGP9')
expert('FW20 A')
expert('FW16 B')
expert('FW12 D:G')
for a, t in INPUTS:
    put(a, t)
expert('F. D3:G12')
expert('FP3 D3:G12')
expert('FL A1:A99')
r = 14
for name, f in TESTS:
    put(f'A{r}', name if name[0].isalpha() else '"' + name)
    put(f'B{r}', f)
    r += 1
last = r - 1
save('D1:REF')
expert(f'LST A1:G{last} D1:REFVBX')
with open(os.path.join(outdir, 'REF_LAYOUT.TXT'), 'w') as fo:
    fo.write('REF.SC - the reference sheet (every cell, as typed)\n\n')
    for a, t in INPUTS:
        fo.write(f'{a:5s} {t}\n')
    r = 14
    for name, f in TESTS:
        fo.write(f'A{r:<4d} {name:22s} B{r:<4d} {f}\n')
        r += 1
print('rows', last, os.listdir(disk))
s.render(f'{outdir}/ref.png')
