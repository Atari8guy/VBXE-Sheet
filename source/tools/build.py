"""Build SynCalc 1985 worksheets from scratch, and rewrite NOT out of @IF conditions.

SynCalc 1985 has no NOT (its keyword table has no entry for it), so VBXE Sheet keeps NOT
internally and removes it when saving: NOT a<b -> a>=b, and De Morgan for AND/OR.
SynCalc binds AND tighter than OR and accepts parentheses around conditions
(both checked in SynCalc 1985).
"""
import re
from syncalc import tokenize, col_index, col_name

# ------------------------------------------------------------------ NOT removal
NEGATE = {'=': '<>', '<>': '=', '<': '>=', '>=': '<', '>': '<=', '<=': '>'}
_LEX = re.compile(r'\s*(<>|<=|>=|=|<|>|\(|\)|\bAND\b|\bOR\b|\bNOT\b|[^\s()<>=]+)', re.I)


def _lex(s):
    toks, pos = [], 0
    while pos < len(s):
        m = _LEX.match(s, pos)
        if not m or m.end() == pos:
            break
        t = m.group(1)
        u = t.upper()
        if u in ('AND', 'OR', 'NOT'):
            toks.append(('kw', u))
        elif t in NEGATE:
            toks.append(('rel', t))
        elif t == '(':
            toks.append(('lp', t))
        elif t == ')':
            toks.append(('rp', t))
        else:
            toks.append(('x', t))
        pos = m.end()
    return toks


class _P:
    def __init__(self, toks):
        self.t, self.i = toks, 0

    def peek(self):
        return self.t[self.i] if self.i < len(self.t) else (None, None)

    def cond_or(self):
        items = [self.cond_and()]
        while self.peek() == ('kw', 'OR'):
            self.i += 1
            items.append(self.cond_and())
        return items[0] if len(items) == 1 else ('or', items)

    def cond_and(self):
        items = [self.cond_not()]
        while self.peek() == ('kw', 'AND'):
            self.i += 1
            items.append(self.cond_not())
        return items[0] if len(items) == 1 else ('and', items)

    def cond_not(self):
        if self.peek() == ('kw', 'NOT'):
            self.i += 1
            return ('not', self.cond_not())
        if self.peek()[0] == 'lp':                 # try a parenthesised condition
            save = self.i
            try:
                self.i += 1
                node = self.cond_or()
                if self.peek()[0] != 'rp':
                    raise ValueError
                self.i += 1
                if self.peek()[0] in ('kw', 'rp', None):
                    return node
            except ValueError:
                pass
            self.i = save                          # it was arithmetic, e.g. (A1+B1)<C1
        return self.comparison()

    def expr(self):
        out, depth = [], 0
        while self.i < len(self.t):
            k, v = self.t[self.i]
            if depth == 0 and (k in ('rel', 'kw') or k == 'rp'):
                break
            depth += (k == 'lp') - (k == 'rp')
            out.append(v)
            self.i += 1
        if not out:
            raise ValueError('empty expression')
        return ''.join(out)

    def comparison(self):
        lhs = self.expr()
        k, op = self.peek()
        if k != 'rel':
            raise ValueError('comparison expected')
        self.i += 1
        return ('cmp', lhs, op, self.expr())


def _push(node, neg=False):
    kind = node[0]
    if kind == 'not':
        return _push(node[1], not neg)
    if kind == 'cmp':
        _, l, op, r = node
        return ('cmp', l, NEGATE[op] if neg else op, r)
    if neg:
        kind = 'or' if kind == 'and' else 'and'
    return (kind, [_push(n, neg) for n in node[1]])


def _render(node, parent=None):
    if node[0] == 'cmp':
        return f'{node[1]}{node[2]}{node[3]}'
    sep = ' AND ' if node[0] == 'and' else ' OR '
    s = sep.join(_render(n, node[0]) for n in node[1])
    return f'({s})' if node[0] == 'or' and parent == 'and' else s


def remove_not(text):
    """Rewrite every @IF condition that uses NOT into an equivalent one without it."""
    if not re.search(r'\bNOT\b', text, re.I):
        return text
    out, pos = [], 0
    for m in re.finditer(r'@IF\s', text, re.I):
        then = re.compile(r'\bTHEN\b', re.I).search(text, m.end())
        cond = text[m.end():then.start()]
        p = _P(_lex(cond))
        tree = p.cond_or()
        if p.i != len(p.t):
            raise ValueError(f'cannot parse condition {cond!r}')
        out.append(text[pos:m.end()] + _render(_push(tree)) + ' ')
        pos = then.start()
    out.append(text[pos:])
    return ''.join(out)


# ------------------------------------------------------------------ sheet builder
def split_addr(a):
    m = re.fullmatch(r'([A-Za-z]{1,2})(\d+)', a)
    return int(m.group(2)) - 1, col_index(m.group(1).upper())


class Builder:
    def __init__(self, global_width=9, by_row=False, manual=False, overflow=True):
        self.gw, self.by_row, self.manual, self.overflow = global_width, by_row, manual, overflow
        self.gfmt = [0x08, 0x00, 0x00]     # precision 2, fixed, minus, right-justified
        self.widths = {}
        self.cells = {}                    # (r, c) -> [flag, f1, f2, prote, payload]

    def width(self, col, w):
        self.widths[col_index(col)] = w

    def colw(self, c):
        return self.widths.get(c, self.gw)

    def _fmt(self, kind, kw):
        flag, f1, f2 = self.gfmt
        prote = False
        if kw:
            f1 |= 0x04
            if 'prec' in kw:
                flag = (flag & 0xC3) | (kw['prec'] << 2)
            if 'just' in kw:
                f2 = (f2 & 0x3F) | {'R': 0x00, 'L': 0x40, 'C': 0x80}[kw['just']]
            if 'margin' in kw:
                f2 = (f2 & 0xF8) | kw['margin']
            if 'numtype' in kw:
                f1 = (f1 & 0x3F) | {'fixed': 0, 'float': 0x40, 'sci': 0x80, 'eng': 0xC0}[kw['numtype']]
            if 'sign' in kw:
                f1 = (f1 & 0xFC) | {'-': 0, '(': 2, 'D': 3}[kw['sign']]
            for key, bit in (('percent', 0x08), ('dollars', 0x10), ('commas', 0x20)):
                if kw.get(key):
                    f1 |= bit
            if kw.get('protv'):
                f2 |= 0x08
            prote = bool(kw.get('prote'))
        return [kind | (flag & 0x3F), f1, f2, prote]

    def label(self, a, text, **kw):
        r, c = split_addr(a)
        self.cells[(r, c)] = self._fmt(0x40, kw) + [text.encode('latin1')]

    def formula(self, a, text, **kw):
        r, c = split_addr(a)
        self.cells[(r, c)] = self._fmt(0x80, kw) + [tokenize(remove_not(text), r, c)]

    def to_bytes(self):
        cells = {k: list(v) for k, v in self.cells.items()}
        if self.overflow:                  # SynCalc stores spilled label text in the next cells
            for (r, c), cell in sorted(self.cells.items()):
                if cell[0] & 0xC0 != 0x40:
                    continue
                text, w = cell[4], self.colw(c)
                if len(text) <= w:
                    continue
                cells[(r, c)][2] |= 0x10
                pos, cc = w, c + 1
                while pos < len(text) and cc < 128 and (r, cc) not in self.cells:
                    cw = self.colw(cc)
                    cells[(r, cc)] = [cell[0], cell[1], cell[2] | 0x10, cell[3], text[pos:pos + cw]]
                    pos, cc = pos + cw, cc + 1
        last_r = max(r for r, _ in cells)
        last_c = max(c for _, c in cells)
        out = bytearray([last_r, last_c, 0xFF if self.by_row else 0, 0xFF if self.manual else 0])
        out += bytes(self.colw(c) for c in range(128))
        bitmap = bytearray(16)
        for c in self.widths:
            bitmap[c // 8] |= 1 << (c % 8)
        out += bitmap + bytes(self.gfmt + [0, self.gw, 0])
        empty = [self.gfmt[0] & 0x3F, self.gfmt[1], self.gfmt[2], False, b'']
        for r in range(last_r, -1, -1):
            for c in range(last_c, -1, -1):
                flag, f1, f2, prote, pl = cells.get((r, c), empty)
                out += bytes([flag, f1, f2, (0x80 if prote else 0) | len(pl)]) + pl
        return bytes(out)
