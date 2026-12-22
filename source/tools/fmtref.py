"""The format reference sheet: 21 formats x 5 values (row = format * 5 + value)."""
FMTS = [
    ('fixed2', {}), ('fixed0', {'prec': 0}), ('fixed4', {'prec': 4}), ('dollars', {'dollars': True}),
    ('commas', {'commas': True}), ('$ ,', {'dollars': True, 'commas': True}), ('pct', {'percent': True}),
    ('pct0', {'percent': True, 'prec': 0}), ('paren', {'sign': '('}), ('drcr', {'sign': 'D'}),
    ('par$,', {'sign': '(', 'dollars': True, 'commas': True}), ('sci3', {'numtype': 'sci', 'prec': 3}),
    ('sci6', {'numtype': 'sci', 'prec': 6}), ('eng4', {'numtype': 'eng', 'prec': 4}),
    ('flt4', {'numtype': 'float', 'prec': 4}), ('flt8', {'numtype': 'float', 'prec': 8}),
    ('marg3', {'margin': 3}), ('mar2L', {'margin': 2, 'just': 'L'}), ('centre', {'just': 'C'}),
    ('sci3()', {'numtype': 'sci', 'prec': 3, 'sign': '('}), ('pct$', {'percent': True, 'dollars': True}),
]
VALS = ['1234.5', '-1234.5', '0', '.004', '1234567.891']
