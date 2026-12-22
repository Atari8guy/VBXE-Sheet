"""SynCalc (Atari 8-bit, 1985) worksheet (.SC) reader/writer.

Format as reverse-engineered from SynCalc 1985 and real template files (VBXE Sheet, Phase 0).

File layout
  0x00  last row used (0-based)        0x01  last column used (0-based)
  0x02  recalc order: 00 = by column, FF = by row
  0x03  recalc mode:  00 = automatic, FF = manual
  0x04  128 column widths (1-36)
  0x84  16-byte bitmap, bit c (LSB first) = column c has its own width
  0x94  global format: flag, f1, f2, 00  (same bit layout as a cell)
  0x98  global column width
  0x99  unknown (00 or FF seen; preserved)
  Not saved at all: text mode (overflow/bounded), titles, windows, Use Labels,
  cursor position. Formula results are not saved either: load, then recalc.
  0x9A  cells: (last_row+1) * (last_col+1) records, in REVERSE row-major order
        (bottom-right cell first, A1 last)

Cell record: flag, f1, f2, len, payload[len & 0x7F]
  flag  bits 7-6  type: 00 empty, 01 label, 10 number/formula
        bits 5-2  precision (0-10)
        bits 1-0  unknown (seen in some files; preserved)
  f1    bit 2 (04) individually formatted (else follows global)
        bit 3 (08) percent   bit 4 (10) dollars   bit 5 (20) commas
        bits 7-6  number type: 00 fixed, 40 floating, 80 scientific, C0 engineering
        bits 1-0  sign: 0 minus, 2 parentheses, 3 DR/CR
  f2    bits 7-6  justify: 00 right, 40 left, 80 centre
        bit 3 (08) protect value
        bits 2-0  margin
        bit 4 (10) text overflow: set on a long label AND on each neighbour cell
                   SynCalc writes holding the spilled-over slice of its text
        bit 5 (20) value is an error (cell shows EEEE); SynCalc sets it when saving
  len   bit 7  protect entry; bits 6-0 payload length
  payload: label text, or formula tokens (a plain number is a one-token formula)
"""
import struct
from decimal import Decimal, getcontext

getcontext().prec = 40

# ---------------------------------------------------------------- tokens
FUNCS = {0x1A: 'ABS', 0x1B: 'INT', 0x1C: 'LOG', 0x1D: 'LN', 0x1E: 'EXP', 0x1F: 'SQRT',
         0x20: 'SIN', 0x21: 'COS', 0x22: 'TAN', 0x23: 'ASIN', 0x24: 'ACOS', 0x25: 'ATAN',
         0x26: 'SUM', 0x27: 'MIN', 0x28: 'MAX', 0x29: 'AVG', 0x2A: 'MEAN', 0x2B: 'CNT',
         0x2C: 'RNG', 0x2D: 'FV', 0x2E: 'VAR', 0x2F: 'SD', 0x30: 'NPV', 0x31: 'PMT',
         0x32: 'LOOKUP', 0x33: 'PI'}
FUNC_TOK = {v: k for k, v in FUNCS.items()}
SYM = {0x04: '(', 0x05: ')', 0x06: ',', 0x07: ':', 0x0B: '=', 0x0C: '<>', 0x0D: '<=',
       0x0E: '>=', 0x0F: '<', 0x10: '>', 0x11: '+', 0x12: '-', 0x13: '*', 0x14: '/', 0x15: '^'}
SYM_TOK = {v: k for k, v in SYM.items()}
WORDS = {0x08: '@IF ', 0x09: ' AND ', 0x0A: ' OR ', 0x16: ' THEN ', 0x17: ' ELSE '}
WORD_TOK = {'IF': 0x08, 'AND': 0x09, 'OR': 0x0A, 'THEN': 0x16, 'ELSE': 0x17}
NUM, REL, ABS_OPEN, ABS_CLOSE, UPLUS, UMINUS = 0x00, 0x01, 0x02, 0x03, 0x18, 0x19


def col_name(c):
    return chr(65 + c) if c < 26 else chr(64 + c // 26) + chr(65 + c % 26)


def col_index(s):
    return ord(s[0]) - 65 if len(s) == 1 else (ord(s[0]) - 64) * 26 + ord(s[1]) - 65


def addr(r, c):
    return f'{col_name(c)}{r + 1}'


def s8(b):
    return b - 256 if b > 127 else b


# ---------------------------------------------------------------- Atari BCD floats
def bcd_to_decimal(b):
    if b[0] == 0 and not any(b[1:]):
        return Decimal(0)
    sign = -1 if b[0] & 0x80 else 1
    exp = (b[0] & 0x7F) - 64
    digits = ''.join(f'{x >> 4}{x & 15}' for x in b[1:6])
    return sign * Decimal(digits) * (Decimal(100) ** (exp - 4))


def decimal_to_bcd(v):
    v = Decimal(v)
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
    m = int((v * Decimal(100) ** 4).to_integral_value(rounding='ROUND_DOWN'))
    ds = f'{m:010d}'
    out = bytes([sign | (exp + 64)]) + bytes(int(ds[i]) << 4 | int(ds[i + 1]) for i in range(0, 10, 2))
    return out


def fmt_num(v):
    s = format(v.normalize(), 'f')
    if s.startswith('0.'):
        s = s[1:]
    return s


# ---------------------------------------------------------------- detokenize / tokenize
def detokenize(tok, row, col):
    out, i = [], 0
    while i < len(tok):
        t = tok[i]
        if t == NUM:
            out.append(fmt_num(bcd_to_decimal(tok[i + 1:i + 7]))); i += 7
        elif t == REL:
            rr, cc = row + s8(tok[i + 1]), col + s8(tok[i + 2])
            if 0 <= rr < 255 and 0 <= cc < 128:
                out.append(addr(rr, cc))
            else:                        # reference to a deleted row/column: SynCalc shows ???
                out.append(f'?REF({s8(tok[i + 1])},{s8(tok[i + 2])})')
            i += 3
        elif t == ABS_OPEN:
            out.append('[' + addr(tok[i + 1], tok[i + 2])); i += 3
        elif t == ABS_CLOSE:
            out.append(']'); i += 1
        elif t == UPLUS:
            out.append('+' if i else '++'); i += 1   # a leading '+' is normally dropped on entry
        elif t == UMINUS:
            out.append('-'); i += 1
        elif t in FUNCS:
            out.append('@' + FUNCS[t]); i += 1
        elif t in SYM:
            out.append(SYM[t]); i += 1
        elif t in WORDS:
            out.append(WORDS[t]); i += 1
        else:
            raise ValueError(f'unknown token {t:02x} in {tok.hex(" ")}')
    return ''.join(out)


def tokenize(text, row, col):
    """Formula text (as SynCalc shows it) -> token bytes, for a formula in cell (row, col)."""
    s, i, out = text.strip(), 0, bytearray()
    if s.startswith('+') and not s.startswith('++'):
        s = s[1:]                        # entry-mode '+' is not stored
    elif s.startswith('++'):
        s = s[1:]                        # explicit unary plus (older files)
    prev_operand = False
    while i < len(s):
        ch = s[i]
        if ch == ' ':
            i += 1; continue
        if ch == '@':
            j = i + 1
            while j < len(s) and s[j].isalpha():
                j += 1
            name = s[i + 1:j].upper()
            if name == 'IF':
                out.append(WORD_TOK['IF'])
            else:
                out.append(FUNC_TOK[name])
            prev_operand = name == 'PI'
            i = j; continue
        if s.startswith('?REF(', i):
            j = s.index(')', i)
            dr, dc = (int(x) for x in s[i + 5:j].split(','))
            out += bytes([REL, dr & 0xFF, dc & 0xFF])
            prev_operand = True; i = j + 1; continue
        if ch.isalpha():
            j = i
            while j < len(s) and s[j].isalpha():
                j += 1
            word = s[i:j].upper()
            if word == 'NOT':
                raise ValueError('SynCalc has no NOT: rewrite it first (build.remove_not)')
            if word in ('AND', 'OR', 'THEN', 'ELSE'):
                out.append(WORD_TOK[word]); prev_operand = False; i = j; continue
            k = j
            while k < len(s) and s[k].isdigit():
                k += 1
            r, c = int(s[j:k]) - 1, col_index(word)
            out += bytes([REL, (r - row) & 0xFF, (c - col) & 0xFF])
            prev_operand = True; i = k; continue
        if ch == '[':
            j = i + 1
            while s[j].isalpha():
                j += 1
            k = j
            while s[k].isdigit():
                k += 1
            out += bytes([ABS_OPEN, int(s[j:k]) - 1, col_index(s[i + 1:j].upper())])
            prev_operand = True; i = k; continue
        if ch == ']':
            out.append(ABS_CLOSE); i += 1; continue
        if ch.isdigit() or ch == '.':
            j = i
            while j < len(s) and (s[j].isdigit() or s[j] == '.'):
                j += 1
            if j < len(s) and s[j] in 'eE':
                j += 1
                if s[j] in '+-':
                    j += 1
                while j < len(s) and s[j].isdigit():
                    j += 1
            out.append(NUM); out += decimal_to_bcd(Decimal(s[i:j]))
            prev_operand = True; i = j; continue
        two = s[i:i + 2]
        if two in ('<>', '<=', '>='):
            out.append(SYM_TOK[two]); prev_operand = False; i += 2; continue
        if ch in '+-' and not prev_operand:
            out.append(UPLUS if ch == '+' else UMINUS); i += 1; continue
        if ch in SYM_TOK:
            out.append(SYM_TOK[ch]); prev_operand = ch == ')'; i += 1; continue
        raise ValueError(f'cannot tokenize {text!r} at {s[i:]!r}')
    return bytes(out)


# ---------------------------------------------------------------- formats
def describe_format(flag, f1, f2, lenb):
    parts = []
    parts.append({0: 'R', 0x40: 'L', 0x80: 'C'}.get(f2 & 0xC0, '?'))
    if f2 & 7:
        parts.append(f'M{f2 & 7}')
    parts.append(f'P{(flag >> 2) & 15}')
    parts.append({0: 'fixed', 0x40: 'float', 0x80: 'sci', 0xC0: 'eng'}[f1 & 0xC0])
    for bit, name in ((0x10, '$'), (0x20, ','), (0x08, '%')):
        if f1 & bit:
            parts.append(name)
    sign = f1 & 3
    if sign:
        parts.append({2: '()', 3: 'DR/CR', 1: 'sign1?'}[sign])
    if f2 & 0x08:
        parts.append('protV')
    if lenb & 0x80:
        parts.append('protE')
    if f1 & 0x04:
        parts.append('own')
    if f2 & 0x10:
        parts.append('overflow')
    if f2 & 0x20:
        parts.append('error')
    if flag & 3:
        parts.append(f'flag-low={flag & 3}')
    return ' '.join(parts)


# ---------------------------------------------------------------- sheet
class Sheet:
    def __init__(self, data):
        d = data
        self.last_row, self.last_col = d[0], d[1]
        self.by_row = d[2] == 0xFF
        self.manual = d[3] == 0xFF
        self.hdr23 = d[2:4]
        self.widths = list(d[4:132])
        self.width_set = d[132:148]
        self.global_fmt = d[0x94:0x98]
        self.global_width = d[0x98]
        self.unk99 = d[0x99]
        self.cells = {}            # (row, col) -> [flag, f1, f2, lenbyte, payload]
        p = 0x9A
        nr, nc = self.last_row + 1, self.last_col + 1
        order = [(r, c) for r in range(nr) for c in range(nc)][::-1]
        for r, c in order:
            flag, f1, f2, lb = d[p:p + 4]
            n = lb & 0x7F
            self.cells[(r, c)] = [flag, f1, f2, lb, d[p + 4:p + 4 + n]]
            p += 4 + n
        if p != len(d):
            raise ValueError(f'{len(d) - p} trailing bytes')

    def to_bytes(self):
        out = bytearray([self.last_row, self.last_col]) + self.hdr23
        out += bytes(self.widths) + self.width_set + self.global_fmt
        out += bytes([self.global_width, self.unk99])
        nr, nc = self.last_row + 1, self.last_col + 1
        for r, c in [(r, c) for r in range(nr) for c in range(nc)][::-1]:
            flag, f1, f2, lb, pl = self.cells[(r, c)]
            out += bytes([flag, f1, f2, (lb & 0x80) | len(pl)]) + pl
        return bytes(out)

    def content(self, r, c):
        flag, f1, f2, lb, pl = self.cells[(r, c)]
        kind = flag & 0xC0
        if kind == 0x40:
            return 'label', pl.decode('latin1')
        if kind == 0x80:
            return 'formula', detokenize(pl, r, c)
        return 'empty', ''

    def dump(self):
        lines = [f'size {addr(self.last_row, self.last_col)}  recalc '
                 f'{"rows" if self.by_row else "columns"} {"manual" if self.manual else "auto"}  '
                 f'global width {self.global_width}  global format [{describe_format(*self.global_fmt)}]']
        own = [f'{col_name(c)}={self.widths[c]}' for c in range(128) if self.width_set[c // 8] >> (c % 8) & 1]
        if own:
            lines.append('column widths: ' + ' '.join(own))
        for r in range(self.last_row + 1):
            for c in range(self.last_col + 1):
                kind, text = self.content(r, c)
                if kind == 'empty' and not self.cells[(r, c)][1] & 4:
                    continue
                cell = self.cells[(r, c)]
                shown = repr(text) if kind == 'label' else text
                lines.append(f'{addr(r, c):6s} {kind:7s} {shown:40s} [{describe_format(*cell[:4])}]')
        return '\n'.join(lines)


if __name__ == '__main__':
    import sys
    print(Sheet(open(sys.argv[1], 'rb').read()).dump())
