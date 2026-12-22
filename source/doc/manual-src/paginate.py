"""Reads the rendered PDF of a build, finds the page of every contents entry and index term,
and writes pages.json for the next build. Usage: paginate.py manual.pdf manual.docx.toc.json pages.json"""
import sys, json, re, subprocess

pdf, tocf, outf = sys.argv[1:4]
txt = subprocess.run(['pdftotext', '-layout', pdf, '-'], capture_output=True, text=True).stdout
pages = txt.split('\f')
lines = [[re.sub(r'\s+', ' ', l).strip() for l in p.splitlines()] for p in pages]
flat = [re.sub(r'\s+', ' ', p).lower() for p in pages]

# body page 1 = the page holding "CHAPTER 1"
first = next(i for i, ls in enumerate(lines) if 'CHAPTER 1' in ls)
idx_page = max(i for i, ls in enumerate(lines) if i > first and any(l == 'Index' or l.startswith('Index ') for l in ls))
num = lambda i: i - first + 1

toc = json.load(open(tocf))
res, cur = {}, first
plain = lambda s: re.sub(r'\*\*|`', '', s)
for lvl, key, n, title in toc:
    t = plain(title)
    for i in range(cur, idx_page):
        if any(l == t or l.startswith(t + ' ') and lvl == 1 for l in lines[i]):
            res[key] = num(i)
            cur = i
            break
    else:
        print('NOT FOUND', key)
res['index'] = num(idx_page)

# index: term -> phrases (lower case; matched in the body's text)
I = [
 ('@ABS', ['@abs('], []), ('@ACOS', ['@acos('], []), ('@ASIN', ['@asin('], []), ('@ATAN', ['@atan('], []),
 ('@AVG', ['@avg('], []), ('@CNT', ['@cnt('], []), ('@COS', ['@cos('], []), ('@EXP', ['@exp('], []),
 ('@FV', ['@fv('], []), ('@IF', ['@if '], ['Conditions: @IF']), ('@INT', ['@int('], []), ('@LN', ['@ln('], []),
 ('@LOG', ['@log('], []), ('@LOOKUP', ['@lookup('], ['Look-up']), ('@MAX', ['@max('], []), ('@MEAN', ['@mean'], []),
 ('@MIN', ['@min('], []), ('@NPV', ['@npv('], []), ('@PI', ['@pi'], []), ('@PMT', ['@pmt('], []),
 ('@RNG', ['@rng('], []), ('@SD', ['@sd('], []), ('@SIN', ['@sin('], []), ('@SQRT', ['@sqrt('], []),
 ('@SUM', ['@sum('], []), ('@TAN', ['@tan('], []), ('@VAR', ['@var('], []),
 ('/ command line', [], ['Typing a command', 'Commands']),
 ('Absolute references', ['absolute reference'], []),
 ('Accuracy of the arithmetic', ['ninth figure'], ['How accurate the arithmetic is']),
 ('AND, OR, NOT', [], ['Conditions: @IF']),
 ('Atari key', ['the atari key', '**atari key**', 'atari key switch'], []),
 ('Auto recalc', ['auto recalc'], ['Recalculation']),
 ('By rows', ['by rows'], []),
 ('Columns, number of', [], ['Limits and technical notes']),
 ('Column width', ['command > width', 'global > width'], ['Column widths']),
 ('Commas format', [], ['Formatting cells', 'What the formats look like']),
 ('Condensed print', ['condensed'], ['Condensed print and printer codes']),
 ('Contents, printing', ['the contents print'], []),
 ('Copy', ['edit > copy'], ['Copy']),
 ('CSV files', ['save csv'], ['CSV files']),
 ('Delete a row or column', ['edit > delete'], ['Insert and Delete']),
 ('Deleting files', ['delete the file', 'delete a sheet'], []),
 ('Deleting folders', ['folder not empty'], ['Folders']),
 ('DIF files', ['save dif', 'load dif'], ['DIF files']),
 ('Differences from SynCalc', [], ['Differences from SynCalc']),
 ('Dollars format', [], ['Formatting cells', 'What the formats look like']),
 ('E (error cells)', ['eeeeeeee'], ['Errors']),
 ('Edit mode', ['edit mode'], ['Pointing at cells']),
 ('Editing a cell', ['edit > edit cell'], ['Editing an entry']),
 ('Engineering format', ['engineering'], ['What the formats look like']),
 ('Entry line', [], ['The screen', 'Editing an entry']),
 ('Entry line colours', ['light blue', 'teal'], []),
 ('Erase', ['edit > erase'], ['Erase']),
 ('Erase sheet', ['global > erase sheet'], []),
 ('Errors', [], ['Errors', 'Messages']),
 ('File box', [], ['The file box']),
 ('Folders', ['ctrl+n'], ['Folders']),
 ('Force recalc', ['force recalc'], []),
 ('Format menu', [], ['Formatting cells', 'Format']),
 ('Formulas', [], ['Writing a formula', 'Formula examples']),
 ('Functions', [], ['Function reference']),
 ('Global format', [], ['The global format']),
 ('Go to', ['command > go to'], []),
 ('Headings', ['command > headings'], ['Headings']),
 ('Insert a row or column', ['edit > insert'], ['Insert and Delete']),
 ('Justify', ['format > justify'], ['Formatting cells']),
 ('Keys', [], ['On the sheet', 'Keyboard and mouse']),
 ('Labels', [], ['Labels and values', 'Long labels']),
 ('Labels in formulas', ['use labels'], ['Labels in formulas']),
 ('Loading a sheet', ['file > load'], ['Loading and saving sheets']),
 ('Long labels', [], ['Long labels']),
 ('Margin', [], ['Formatting cells']),
 ('Menus', [], ['Using the menus']),
 ('Messages', [], ['Messages']),
 ('Mouse', [], ['Keyboard and mouse', 'With the mouse']),
 ('Mouse port', ['mouse: port'], []),
 ('Move', ['edit > move'], ['Move']),
 ('MyDOS', ['mydos'], []),
 ('Number type', [], ['Formatting cells']),
 ('Operators', [], ['Operators and their order']),
 ('Percent format', [], ['Formatting cells', 'What the formats look like']),
 ('Point mode', ['point mode'], ['Pointing at cells']),
 ('Precision', [], ['Formatting cells']),
 ('Printer codes', ['printer codes'], ['Printer codes in a label']),
 ('Printing', ['command > print'], ['Printing a range']),
 ('Protecting cells', ['format > protect'], ['Protected cells']),
 ('Quitting', ['file > quit'], ['Quitting']),
 ('Ranges', [], ['Cell references and ranges', 'Selecting a range']),
 ('Recalculation', ['recalc now'], ['Recalculation']),
 ('Relative references', ['relative reference'], []),
 ('Rename a file', ['rename the file', 'rename one'], []),
 ('Rows, number of', [], ['Limits and technical notes']),
 ('Saving a sheet', ['file > save'], ['Loading and saving sheets']),
 ('Scientific format', [], ['What the formats look like']),
 ('Selecting cells', [], ['Selecting a range']),
 ('Settings file', ['vbxesht.cfg'], ['The settings file']),
 ('Sign format', [], ['Formatting cells', 'What the formats look like']),
 ('Sort', ['command > sort'], ['Sort']),
 ('SpartaDOS X', ['spartados x'], []),
 ('Speed test', ['speed test'], []),
 ('Starting VBXE Sheet', [], ['Starting VBXE Sheet']),
 ('Statistics functions', [], ['Statistics']),
 ('Status line', [], ['The screen', 'Messages']),
 ('SynCalc', [], ['What VBXE Sheet does', 'Differences from SynCalc']),
 ('Syntax error', ['syntax error'], []),
 ('Text files', ['save text'], ['Text files']),
 ('Text overflow', ['text overflow'], ['Long labels']),
 ('Titles', ['command > titles'], ['Titles']),
 ('Trigonometry', [], ['Trigonometry']),
 ('Tutorial', [], ['Your first worksheet']),
 ('Unformat', ['unformat'], []),
 ('VBS.XEX', ['vbs.xex'], []),
 ('Window', ['command > window'], ['Window']),
 ('Worked examples', [], ['Worked examples']),
]
CAP = 5
index = []
bytitle = {}
for lvl, key, n, title in toc:
    if key in res:
        bytitle.setdefault(plain(title), []).append(res[key])
for term, phrases, heads in sorted(I, key=lambda x: (0 if x[0][0] in '@/[' else 1, x[0].lower().lstrip('@/[ '))):
    found = []
    for h in heads:
        if h not in bytitle:
            print('NO HEADING', h)
        found += bytitle.get(h, [])
    for i in range(first, idx_page):
        if any(ph in flat[i] for ph in phrases):
            found.append(num(i))
    # keep the first pages, joined into ranges
    found = sorted(set(found))
    if len(found) > CAP:
        found = found[:CAP]
    out, j = [], 0
    while j < len(found):
        k = j
        while k + 1 < len(found) and found[k + 1] == found[k] + 1:
            k += 1
        out.append(str(found[j]) if k == j else f'{found[j]}–{found[k]}')
        j = k + 1
    if not out:
        print('NO PAGES', term)
    index.append([term, out])
json.dump({'toc': res, 'index': index, 'first': first + 1, 'pdfpages': len(pages) - 1}, open(outf, 'w'), indent=0)
print('body starts at pdf page', first + 1, 'index at', num(idx_page), 'entries', len(index))
