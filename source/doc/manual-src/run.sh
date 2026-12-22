#!/bin/sh
# Builds the manual in two passes (page numbers from pass 1 go into pass 2's contents and index)
# and checks they agree. Needs node with the docx package, LibreOffice (soffice) and poppler
# (pdftotext). Screenshots come from ../screenshots: 01-10 by tools/shots.py and shots2.py,
# 11-15 by tools/shots3.py, each cropped to 1280 x 384 (rows 48 to 432 of the 1280 x 480 render).
cd "$(dirname "$0")"
pdf() { soffice --headless --convert-to pdf $1.docx >/dev/null 2>&1; }
node build.js pass1.docx >/dev/null && pdf pass1 && python3 paginate.py pass1.pdf pass1.docx.toc.json pages1.json
node build.js pass2.docx pages1.json >/dev/null && pdf pass2 && python3 paginate.py pass2.pdf pass2.docx.toc.json pages2.json
python3 -c "
import json; a=json.load(open('pages1.json')); b=json.load(open('pages2.json'))
print('contents agree' if a['toc']==b['toc'] else 'CONTENTS DIFFER', '| index agrees' if a['index']==b['index'] else '| INDEX DIFFERS', '| pdf pages', b['pdfpages'])"
cp pass2.docx "VBXE Sheet User Manual.docx"; cp pass2.pdf "VBXE Sheet User Manual.pdf"
