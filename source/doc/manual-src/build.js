// Builds the VBXE Sheet manual (.docx) from content.js.
// node build.js out.docx [pages.json]   pages.json: {toc: {key: page}, index: [[term, [pages], sub?]]}
const fs = require('fs');
const path = require('path');
const {
  Document, Packer, Paragraph, TextRun, ImageRun, Table, TableRow, TableCell, WidthType,
  AlignmentType, HeadingLevel, BorderStyle, ShadingType, PageBreak, Footer, PageNumber,
  LevelFormat, NumberFormat, PositionalTab, PositionalTabAlignment, PositionalTabRelativeTo,
  PositionalTabLeader, SectionType, TableLayoutType, VerticalAlign, TabStopType, Tab,
} = require('docx');

const content = require('./content.js');
const out = process.argv[2] || 'manual.docx';
const pages = process.argv[3] ? JSON.parse(fs.readFileSync(process.argv[3])) : null;

const NAVY = '1F3A5F', ACCENT = '2E6DA4', RED = 'B22222', GREY = '5A6270', RULE = 'C9D3E0';
const BODY = 'Georgia', HEAD = 'Arial', MONO = 'Courier New';
const TW = 9360;                         // text width, DXA (6.5 in)

// ---- inline markup: **bold**, `code`, *italic*
function runs(text, base = {}) {
  const out = [];
  const re = /(\*\*[^*]+\*\*|`[^`]+`|\*[^*\s][^*]*\*)/g;
  let last = 0, m;
  while ((m = re.exec(text))) {
    if (m.index > last) out.push(new TextRun({ text: text.slice(last, m.index), ...base }));
    const t = m[0];
    if (t.startsWith('**')) out.push(new TextRun({ text: t.slice(2, -2), ...base, bold: true }));
    else if (t.startsWith('`')) out.push(new TextRun({ text: t.slice(1, -1), ...base, font: MONO, size: base.size ? base.size - 2 : 19, color: '7A1F1F' }));
    else out.push(new TextRun({ text: t.slice(1, -1), ...base, italics: true }));
    last = m.index + t.length;
  }
  if (last < text.length) out.push(new TextRun({ text: text.slice(last), ...base }));
  return out;
}
const plain = s => s.replace(/\*\*|`/g, '').replace(/\*([^*]+)\*/g, '$1');

// ---- blocks
const thin = { style: BorderStyle.SINGLE, size: 4, color: RULE };
function table(widths, head, rows) {
  const tw = widths.map(w => Math.round(w * 1440));
  const total = tw.reduce((a, b) => a + b, 0);
  const keep = rows.length <= 14;
  const cell = (t, i, header, alt, last) => new TableCell({
    width: { size: tw[i], type: WidthType.DXA },
    shading: header ? { type: ShadingType.CLEAR, color: 'auto', fill: NAVY } : (alt ? { type: ShadingType.CLEAR, color: 'auto', fill: 'F3F6FA' } : undefined),
    margins: { top: 60, bottom: 60, left: 100, right: 100 },
    verticalAlign: VerticalAlign.TOP,
    borders: { top: thin, bottom: thin, left: thin, right: thin },
    children: [new Paragraph({ spacing: { before: 0, after: 0, line: 252, lineRule: 'auto' }, keepNext: keep && !last,
      children: header ? [new TextRun({ text: t, bold: true, color: 'FFFFFF', font: HEAD, size: 17 })]
                       : runs(t, { size: 18 }) })],
  });
  return new Table({
    width: { size: total, type: WidthType.DXA }, columnWidths: tw, layout: TableLayoutType.FIXED,
    rows: [new TableRow({ tableHeader: true, cantSplit: true, children: head.map((h, i) => cell(h, i, true)) }),
      ...rows.map((r, ri) => new TableRow({ cantSplit: true, children: r.map((t, i) => cell(t, i, false, ri % 2 === 1, ri === rows.length - 1)) }))],
  });
}
const gap = (after = 120) => new Paragraph({ spacing: { before: 0, after }, children: [] });

let chap = 0, chapLabel = '', fig = 0;
const toc = [];                          // [level, key, label, title]
function key(level, title) { return `${level}|${chapLabel}|${title}`; }

function img(file, widthIn) {
  const data = fs.readFileSync(path.join(__dirname, file));
  const w = data.readUInt32BE(16), h = data.readUInt32BE(20);
  const px = Math.round(widthIn * 96);
  return new ImageRun({ type: 'png', data, transformation: { width: px, height: Math.round(px * h / w) } });
}

function block(b) {
  const [kind, ...a] = b;
  switch (kind) {
    case 'chapter': case 'appendix': {
      let label, title, intro;
      if (kind === 'chapter') { chap++; label = `CHAPTER ${chap}`; chapLabel = String(chap); [title, intro] = a; }
      else { label = `APPENDIX ${a[0]}`; chapLabel = a[0]; [, title, intro] = a; }
      fig = 0;
      toc.push([1, key(1, title), kind === 'chapter' ? `${chap}` : chapLabel, title]);
      return [
        new Paragraph({ pageBreakBefore: true, spacing: { before: 720, after: 60 },
          children: [new TextRun({ text: label, font: HEAD, size: 20, bold: true, color: ACCENT, characterSpacing: 40 })] }),
        new Paragraph({ heading: HeadingLevel.HEADING_1, children: [new TextRun(title)] }),
        new Paragraph({ spacing: { before: 120, after: 360, line: 300, lineRule: 'auto' }, children: runs(intro, { italics: true, size: 23, color: GREY }) }),
      ];
    }
    case 'h2':
      toc.push([2, key(2, a[0]), '', a[0]]);
      return [new Paragraph({ heading: HeadingLevel.HEADING_2, children: runs(a[0]) })];
    case 'h3':
      return [new Paragraph({ heading: HeadingLevel.HEADING_3, children: runs(a[0]) })];
    case 'p':
      return [new Paragraph({ children: runs(a[0]) })];
    case 'bullets':
      return a[0].map(t => new Paragraph({ numbering: { reference: 'bullets', level: 0 }, spacing: { after: 80 }, children: runs(t) }));
    case 'steps': {
      const ref = `steps${++stepsN}`;
      numRefs.push(ref);
      return a[0].map(t => new Paragraph({ numbering: { reference: ref, level: 0 }, spacing: { after: 100 }, children: runs(t) }));
    }
    case 'table':
      return [table(a[0], a[1], a[2]), gap(200)];
    case 'code':
      return a[0].map((line, i) => new Paragraph({
        spacing: { before: i === 0 ? 60 : 0, after: i === a[0].length - 1 ? 200 : 0, line: 240, lineRule: 'auto' },
        indent: { left: 240, right: 240 },
        shading: { type: ShadingType.CLEAR, color: 'auto', fill: 'F2F4F7' },
        border: { left: { style: BorderStyle.SINGLE, size: 18, color: ACCENT, space: 8 } },
        keepLines: true, keepNext: i < a[0].length - 1,
        children: [new TextRun({ text: line || ' ', font: MONO, size: 17, color: '1A1A1A' })],
      }));
    case 'fig':
      fig++;
      return [
        new Paragraph({ alignment: AlignmentType.CENTER, keepNext: true, spacing: { before: 120, after: 60 },
          children: [img(a[0], 6.5)] }),
        new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 240 },
          children: [new TextRun({ text: `Figure ${chapLabel}.${fig}  `, bold: true, font: HEAD, size: 16, color: NAVY }),
            ...runs(a[1], { italics: true, size: 17, color: GREY })] }),
      ];
    case 'tip':
      return [new Paragraph({
        spacing: { before: 120, after: 240, line: 276, lineRule: 'auto' }, indent: { left: 120, right: 120 },
        shading: { type: ShadingType.CLEAR, color: 'auto', fill: 'EAF2FB' },
        border: { left: { style: BorderStyle.SINGLE, size: 24, color: ACCENT, space: 10 },
                  top: { style: BorderStyle.SINGLE, size: 2, color: 'EAF2FB', space: 6 },
                  bottom: { style: BorderStyle.SINGLE, size: 2, color: 'EAF2FB', space: 6 } },
        children: [new TextRun({ text: a[0] + '.  ', bold: true, font: HEAD, size: 19, color: ACCENT }), ...runs(a[1], { size: 20 })],
      })];
    default: throw new Error('block ' + kind);
  }
}

let stepsN = 0;
const numRefs = [];
const body = content.flatMap(block);

// ---- title page
const titlePage = [
  new Paragraph({ spacing: { before: 1400, after: 0 }, children: [new TextRun({ text: 'VBXE Sheet', font: HEAD, size: 88, bold: true, color: NAVY })] }),
  new Paragraph({ spacing: { before: 120, after: 240 }, border: { bottom: { style: BorderStyle.SINGLE, size: 18, color: ACCENT, space: 8 } },
    children: [new TextRun({ text: 'The 80-column spreadsheet for Atari 8-bit computers with VBXE', font: HEAD, size: 28, color: GREY })] }),
  new Paragraph({ spacing: { before: 480, after: 480 }, alignment: AlignmentType.CENTER, children: [img('../screenshots/01_main.png', 6.5)] }),
  new Paragraph({ spacing: { before: 600, after: 80 }, children: [new TextRun({ text: 'User Manual', font: HEAD, size: 44, bold: true, color: NAVY })] }),
  new Paragraph({ spacing: { after: 80 }, children: [new TextRun({ text: 'Version 1.0.1  ·  December 2026', font: HEAD, size: 24, color: GREY })] }),
  new Paragraph({ spacing: { before: 1200, after: 0 }, children: [new TextRun({ text: 'Reads and writes SynCalc worksheets  ·  MyDOS and SpartaDOS X  ·  ST mouse  ·  NTSC and PAL', font: HEAD, size: 18, color: GREY })] }),
];

// ---- contents
const tocParas = [
  new Paragraph({ spacing: { before: 0, after: 360 }, border: { bottom: { style: BorderStyle.SINGLE, size: 12, color: ACCENT, space: 6 } },
    children: [new TextRun({ text: 'Contents', font: HEAD, size: 48, bold: true, color: NAVY })] }),
  ...toc.map(([lvl, k, num, title]) => {
    const pg = pages && pages.toc[k] != null ? String(pages.toc[k]) : '00';
    const tab = new Tab();
    const tabStops = [{ type: TabStopType.RIGHT, position: TW, leader: 'dot' }];
    if (lvl === 1) {
      const lab = /^\d+$/.test(num) ? `${num}   ` : `Appendix ${num}   `;
      return new Paragraph({ spacing: { before: 200, after: 40 }, keepNext: true, tabStops, children: [
        new TextRun({ text: lab, font: HEAD, bold: true, size: 21, color: ACCENT }),
        new TextRun({ text: title, font: HEAD, bold: true, size: 21, color: NAVY }),
        new TextRun({ children: [tab, pg], font: HEAD, bold: true, size: 21, color: NAVY })] });
    }
    return new Paragraph({ spacing: { before: 0, after: 20 }, indent: { left: 420 }, tabStops, children: [
      new TextRun({ text: plain(title), size: 19 }), new TextRun({ children: [tab, pg], size: 19, color: GREY })] });
  }),
  new Paragraph({ spacing: { before: 200, after: 40 }, tabStops: [{ type: TabStopType.RIGHT, position: TW, leader: 'dot' }], children: [
    new TextRun({ text: 'Index', font: HEAD, bold: true, size: 21, color: NAVY }),
    new TextRun({ children: [new Tab(),
      pages && pages.toc['index'] != null ? String(pages.toc['index']) : '00'], font: HEAD, bold: true, size: 21, color: NAVY })] }),
];

// ---- index
const idx = [
  new Paragraph({ heading: HeadingLevel.HEADING_1, pageBreakBefore: false, children: [new TextRun('Index')] }),
];
const idxBody = [];
if (pages && pages.index) {
  let letter = '';
  for (const [term, pgs, sub] of pages.index) {
    const L = term[0].toUpperCase();
    const first = /[A-Z]/.test(L) ? L : '@';
    if (!sub && first !== letter) {
      letter = first;
      idxBody.push(new Paragraph({ spacing: { before: 200, after: 60 }, keepNext: true,
        children: [new TextRun({ text: letter === '@' ? 'Symbols and functions' : letter, font: HEAD, bold: true, size: 22, color: ACCENT })] }));
    }
    idxBody.push(new Paragraph({ spacing: { before: 0, after: 20, line: 240, lineRule: 'auto' }, indent: sub ? { left: 480, hanging: 240 } : { left: 240, hanging: 240 },
      children: [...runs(term, { size: 17 }), new TextRun({ text: pgs.length ? ', ' + pgs.join(', ') : '', size: 17, color: GREY })] }));
  }
} else {
  idxBody.push(new Paragraph({ children: [new TextRun('INDEX PLACEHOLDER')] }));
}

const footer = (roman) => new Footer({ children: [new Paragraph({
  tabStops: [{ type: TabStopType.RIGHT, position: TW }],
  border: { top: { style: BorderStyle.SINGLE, size: 4, color: RULE, space: 6 } },
  children: [new TextRun({ text: 'VBXE Sheet User Manual', font: HEAD, size: 16, color: GREY }),
    new TextRun({ children: [new Tab(), PageNumber.CURRENT], font: HEAD, size: 16, color: NAVY, bold: true })],
})] });

const page = { size: { width: 12240, height: 15840 }, margin: { top: 1300, bottom: 1300, left: 1440, right: 1440, footer: 600 } };
const numbering = { config: [
  { reference: 'bullets', levels: [{ level: 0, format: LevelFormat.BULLET, text: '•', alignment: AlignmentType.LEFT,
      style: { paragraph: { indent: { left: 540, hanging: 300 } }, run: { color: ACCENT } } }] },
  ...numRefs.map(r => ({ reference: r, levels: [{ level: 0, format: LevelFormat.DECIMAL, text: '%1.', alignment: AlignmentType.LEFT,
      style: { paragraph: { indent: { left: 540, hanging: 360 } }, run: { bold: true, color: ACCENT, font: HEAD } } }] })),
] };

const doc = new Document({
  creator: 'VBXE Sheet', title: 'VBXE Sheet User Manual', description: 'User manual for VBXE Sheet',
  styles: {
    default: { document: { run: { font: BODY, size: 20, color: '222222' }, paragraph: { spacing: { after: 140, line: 288, lineRule: 'auto' } } } },
    paragraphStyles: [
      { id: 'Heading1', name: 'Heading 1', basedOn: 'Normal', next: 'Normal', quickFormat: true,
        run: { font: HEAD, size: 52, bold: true, color: NAVY },
        paragraph: { spacing: { before: 0, after: 120 }, keepNext: true, outlineLevel: 0,
          border: { bottom: { style: BorderStyle.SINGLE, size: 12, color: ACCENT, space: 8 } } } },
      { id: 'Heading2', name: 'Heading 2', basedOn: 'Normal', next: 'Normal', quickFormat: true,
        run: { font: HEAD, size: 30, bold: true, color: NAVY },
        paragraph: { spacing: { before: 400, after: 140 }, keepNext: true, outlineLevel: 1 } },
      { id: 'Heading3', name: 'Heading 3', basedOn: 'Normal', next: 'Normal', quickFormat: true,
        run: { font: HEAD, size: 23, bold: true, color: ACCENT },
        paragraph: { spacing: { before: 260, after: 100 }, keepNext: true, outlineLevel: 2 } },
    ],
  },
  numbering,
  sections: [
    { properties: { page }, children: titlePage },
    { properties: { page: { ...page, pageNumbers: { start: 1, formatType: NumberFormat.LOWER_ROMAN } }, type: SectionType.NEXT_PAGE },
      footers: { default: footer(true) }, children: tocParas },
    { properties: { page: { ...page, pageNumbers: { start: 1, formatType: NumberFormat.DECIMAL } }, type: SectionType.NEXT_PAGE },
      footers: { default: footer(false) }, children: body },
    { properties: { page, type: SectionType.NEXT_PAGE, column: { count: 2, space: 480 } },
      footers: { default: footer(false) }, children: [...idx, ...idxBody] },
  ],
});

Packer.toBuffer(doc).then(buf => {
  fs.writeFileSync(out, buf);
  fs.writeFileSync(out + '.toc.json', JSON.stringify(toc));
  console.log('wrote', out, toc.length, 'contents entries');
});
