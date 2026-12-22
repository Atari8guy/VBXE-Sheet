"""Extra screenshots for the manual: example sheets (loan and savings, class marks, shipping
look-up), the Options and Data menus. Prints each example's cells as shown, for the text."""
import os, sys, shutil
import vbxesim
from drive import Sheet

xex, lab, outdir = sys.argv[1:4]
os.makedirs(outdir, exist_ok=True)
disk = os.path.join(outdir, 'disk')
shutil.rmtree(disk, ignore_errors=True)
os.makedirs(disk)
vbxesim.DISK_DIR = disk
s = Sheet(xex, lab)
m, cpu, L = s.m, s.cpu, s.L
exec(open(os.path.join(os.path.dirname(__file__), 'm6test.py')).read().split('# --- every file')[0]
     .split("s = Sheet(xex, lab)")[1].split('def status')[0])
LOOP = s.LOOP


def settle(n=300000):
    for _ in range(n):
        vbxesim.step(m, cpu)


def expert(text):
    m.ram[0x2FC] = s.code['/']
    while m.ram[0x2FC] != 0xFF:
        vbxesim.step(m, cpu)
    settle(200000)
    for ch in text:
        dkey(s.code[ch])
    m.ram[0x2FC] = 0x0C
    run_to_loop()


def put(a, text):
    expert('G' + a)
    s.type(text)
    s.key(0x0C)


def open_menu(index):
    m.ram[L['LAST_MENU']] = index
    m.hw[0xD01F] = 0x03
    run_to_loop()
    m.hw[0xD01F] = 0x07
    settle()


def shot(name):
    s.render(os.path.join(outdir, name + '.png'))


def dump(title, rows):
    print(f'--- {title}')
    for r in rows:
        print(f'{r:2d}|' + s.row(r + 2)[3:79].rstrip())


def fresh():
    expert('E#')
    m.ram[0x2FC] = s.code['Y']
    run_to_loop()


# --- loan and savings
expert('FW18 A')
expert('FW13 B')
for a, t in [('A1', 'LOAN AND SAVINGS'),
             ('A3', 'LOAN AMOUNT'), ('B3', '15000'), ('A4', 'RATE A YEAR'), ('B4', '.065'),
             ('A5', 'YEARS'), ('B5', '5'),
             ('A7', 'MONTHLY PAYMENT'), ('B7', '@PMT(B3,B4/12,B5*12)'),
             ('A8', 'PAYMENTS'), ('B8', '+B5*12'), ('A9', 'TOTAL PAID'), ('B9', '+B7*B8'),
             ('A10', 'TOTAL INTEREST'), ('B10', '+B9-B3'),
             ('A12', 'MONTHLY DEPOSIT'), ('B12', '200'), ('A13', 'RATE A YEAR'), ('B13', '.04'),
             ('A14', 'YEARS'), ('B14', '10'), ('A15', 'SAVED AT THE END'), ('B15', '@FV(B12,B13/12,B14*12)'),
             ('A16', 'DEPOSITED'), ('B16', '+B12*B14*12'), ('A17', 'INTEREST EARNED'), ('B17', '+B15-B16')]:
    put(a, t)
for rng in ['B3', 'B7', 'B9:B10', 'B12', 'B15:B17']:
    expert('F$ ' + rng)
    expert('F, ' + rng)
expert('F% B4')
expert('F% B13')
expert('FP0 B5')
expert('FP0 B8')
expert('FL A1:A20')
expert('FP0 B14')
expert('GB7')
settle()
shot('11_loan')
dump('loan', range(1, 18))
save('D1:LOAN')

# --- class marks
fresh()
expert('FW10 A')
expert('FW9 B:F')
for a, t in [('A1', 'CLASS MARKS'), ('B3', 'TEST 1'), ('C3', 'TEST 2'), ('D3', 'TEST 3'), ('E3', 'AVERAGE'),
             ('F3', 'PASSED')]:
    put(a, t)
marks = [('ADAMS', 72, 85, 90), ('BAKER', 55, 48, 61), ('CHEN', 91, 94, 88), ('DIAZ', 40, 52, 47),
         ('EVANS', 66, 71, 80)]
for i, (n, a, b, c) in enumerate(marks):
    r = 4 + i
    put(f'A{r}', n)
    put(f'B{r}', str(a))
    put(f'C{r}', str(b))
    put(f'D{r}', str(c))
    put(f'E{r}', f'@AVG(B{r}:D{r})')
    put(f'F{r}', f'@IF E{r}>=50 THEN 1 ELSE 0')
for a, t in [('A10', 'CLASS AVG'), ('B10', '@AVG(B4:B8)'), ('C10', '@AVG(C4:C8)'), ('D10', '@AVG(D4:D8)'),
             ('E10', '@AVG(E4:E8)'), ('F10', '@SUM(F4:F8)'),
             ('A11', 'HIGHEST'), ('E11', '@MAX(E4:E8)'), ('A12', 'LOWEST'), ('E12', '@MIN(E4:E8)'),
             ('A13', 'SPREAD'), ('E13', '@RNG(E4:E8)'), ('A14', 'STUDENTS'), ('E14', '@CNT(E4:E8)'),
             ('A15', 'STD DEV'), ('E15', '@SD(E4:E8)')]:
    put(a, t)
expert('FR B3:F3')
expert('FL A1:A20')
expert('FP0 B4:D8')
expert('FP1 E4:E15')
expert('FP0 F4:F10')
expert('FP0 E14')
expert('GF4')
settle()
shot('12_marks')
dump('marks', range(1, 16))
save('D1:MARKS')

# --- shipping look-up
fresh()
expert('FW12 A')
expert('FW8 B:C')
expert('FW3 D')
expert('FW8 E:F')
for a, t in [('A1', 'SHIPPING'), ('A3', 'PARCEL'), ('B3', 'KG'), ('C3', 'COST'),
             ('E2', 'RATES'), ('E3', 'FROM KG'), ('F3', 'COST'),
             ('E4', '0'), ('F4', '4.95'), ('E5', '1'), ('F5', '7.50'), ('E6', '5'), ('F6', '12'),
             ('E7', '10'), ('F7', '18.50'), ('E8', '20'), ('F8', '29'),
             ('A4', 'BOOK'), ('B4', '.8'), ('A5', 'RADIO'), ('B5', '3.2'), ('A6', 'MONITOR'), ('B6', '12'),
             ('A7', 'DRIVE'), ('B7', '6.5'), ('A8', 'PRINTER'), ('B8', '22'),
             ('A10', 'TOTAL'), ('C10', '@SUM(C4:C8)')]:
    put(a, t)
for r in range(4, 9):
    put(f'C{r}', f'@LOOKUP(B{r},[E4]:[E8],1)')
expert('FR B3:C3')
expert('FL A1:A20')
expert('FR E3:F3')
expert('FP1 B4:B8')
expert('F$ C4:C10')
expert('F$ F4:F8')
expert('FP0 E4:E8')
expert('GC6')
settle()
shot('13_lookup')
dump('lookup', range(1, 11))
save('D1:SHIP')

# --- menus
open_menu(6)
settle()
shot('14_options')
m.ram[0x2FC] = 0x1C
run_to_loop()
open_menu(5)
settle()
shot('15_data')
m.ram[0x2FC] = 0x1C
run_to_loop()
print('done', sorted(os.listdir(outdir)))
