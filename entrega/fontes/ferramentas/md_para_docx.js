// Converte o Markdown simples dos documentos da entrega em .docx (Word).
//   node md_para_docx.js <entrada.md> <saida.docx>
// Suporta: capa (bloco "---" no início com titulo/subtitulo/linhas), # ## ###, parágrafos com
// **negrito**, *itálico* e `código`, listas com "- " e "1. ", tabelas "| a | b |", imagens
// "![legenda](caminho)" (relativo ao .md), blocos ``` de código, "\pagebreak" e "[[SUMARIO]]".
const fs = require('fs');
const path = require('path');
const {
  Document, Packer, Paragraph, TextRun, HeadingLevel, AlignmentType, Table, TableRow, TableCell,
  WidthType, ShadingType, BorderStyle, ImageRun, PageBreak, LevelFormat, TableOfContents,
  Footer, PageNumber, Header,
} = require('docx');

const [, , entrada, saida] = process.argv;
if (!entrada || !saida) { console.error('uso: node md_para_docx.js <entrada.md> <saida.docx>'); process.exit(2); }
const base = path.dirname(path.resolve(entrada));
let texto = fs.readFileSync(entrada, 'utf8').replace(/\r\n/g, '\n');

// ---------------------------------------------------------------- capa
let capa = null;
const mCapa = texto.match(/^---\n([\s\S]*?)\n---\n/);
if (mCapa) {
  capa = {};
  let chave = null;
  for (const l of mCapa[1].split('\n')) {
    const m = l.match(/^(\w+):\s*(.*)$/);
    if (m) { chave = m[1]; capa[chave] = m[2] ? m[2] : []; }
    else if (chave && l.trim().startsWith('- ')) capa[chave].push(l.trim().slice(2));
  }
  texto = texto.slice(mCapa[0].length);
}

const FONTE = 'Arial';
const LARGURA = 9638; // A4 com margens de 2 cm (11906 - 2*1134)

// ---------------------------------------------------------------- texto em linha
function runs(s, extra = {}) {
  const out = [];
  const re = /(\*\*[^*]+\*\*|`[^`]+`|\*[^*\s][^*]*\*)/g;
  let i = 0, m;
  while ((m = re.exec(s))) {
    if (m.index > i) out.push(new TextRun({ text: s.slice(i, m.index), ...extra }));
    const t = m[0];
    if (t.startsWith('**')) out.push(new TextRun({ text: t.slice(2, -2), bold: true, ...extra }));
    else if (t.startsWith('`')) out.push(new TextRun({ text: t.slice(1, -1), font: 'Consolas', size: (extra.size || 22) - 2, ...extra, ...{ font: 'Consolas' } }));
    else out.push(new TextRun({ text: t.slice(1, -1), italics: true, ...extra }));
    i = m.index + t.length;
  }
  if (i < s.length) out.push(new TextRun({ text: s.slice(i), ...extra }));
  return out;
}

// ---------------------------------------------------------------- imagens
function tamanhoPng(buf) {
  if (buf.readUInt32BE(0) === 0x89504e47) return { w: buf.readUInt32BE(16), h: buf.readUInt32BE(20), tipo: 'png' };
  // JPEG: procura o marcador SOF
  let p = 2;
  while (p < buf.length) {
    if (buf[p] !== 0xff) { p++; continue; }
    const mk = buf[p + 1];
    if (mk >= 0xc0 && mk <= 0xc3) return { h: buf.readUInt16BE(p + 5), w: buf.readUInt16BE(p + 7), tipo: 'jpg' };
    p += 2 + buf.readUInt16BE(p + 2);
  }
  throw new Error('imagem desconhecida');
}

let nFig = 0;
function imagem(legenda, arquivo, larguraCm) {
  const buf = fs.readFileSync(path.resolve(base, arquivo));
  const { w, h, tipo } = tamanhoPng(buf);
  const maxW = 620, maxH = 820; // pontos (~16,5 cm x 22 cm)
  const limW = larguraCm ? Math.min(maxW, larguraCm * 37.6) : maxW; // {w=6cm} depois da imagem
  const esc = Math.min(limW / w, maxH / h, larguraCm ? Infinity : 1);
  nFig += 1;
  return [
    new Paragraph({ alignment: AlignmentType.CENTER, spacing: { before: 120, after: 60 }, keepNext: true,
      children: [new ImageRun({ type: tipo, data: buf, transformation: { width: Math.round(w * esc), height: Math.round(h * esc) } })] }),
    new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 200 },
      children: runs(`Figura ${nFig} – ${legenda}`, { size: 18, italics: true, color: '444444' }) }),
  ];
}

// ---------------------------------------------------------------- tabelas
const borda = { style: BorderStyle.SINGLE, size: 4, color: 'A6B4C8' };
function tabela(linhas) {
  const celulas = linhas.filter(l => !/^\|\s*:?-{2,}/.test(l)).map(l => l.trim().replace(/^\||\|$/g, '').split('|').map(c => c.trim()));
  const nCol = Math.max(...celulas.map(c => c.length));
  // largura proporcional ao texto mais longo de cada coluna (mín. 8%)
  // largura pela média do texto da coluna (cabeçalho conta como mínimo), limitada a 70 caracteres
  const comp = Array.from({ length: nCol }, (_, j) => {
    const corpo = celulas.slice(1).map(r => (r[j] || '').length);
    const media = corpo.length ? corpo.reduce((a, b) => a + b, 0) / corpo.length : 0;
    return Math.min(Math.max(media, Math.max(...corpo, 0) * 0.45, (celulas[0][j] || '').length * 0.8, 3), 70);
  });
  const soma = comp.reduce((a, b) => a + b, 0);
  let larg = comp.map(c => Math.max(Math.round(LARGURA * c / soma), Math.round(LARGURA * 0.08)));
  const ajuste = LARGURA - larg.reduce((a, b) => a + b, 0);
  larg[larg.indexOf(Math.max(...larg))] += ajuste;
  return new Table({
    width: { size: LARGURA, type: WidthType.DXA }, columnWidths: larg,
    rows: celulas.map((r, i) => new TableRow({
      tableHeader: i === 0,
      children: Array.from({ length: nCol }, (_, j) => new TableCell({
        width: { size: larg[j], type: WidthType.DXA },
        borders: { top: borda, bottom: borda, left: borda, right: borda },
        shading: i === 0 ? { type: ShadingType.CLEAR, color: 'auto', fill: 'DCE6F2' } : undefined,
        margins: { top: 40, bottom: 40, left: 80, right: 80 },
        children: [new Paragraph({ children: runs(r[j] || '', { size: 18, bold: i === 0 ? true : undefined }) })],
      })),
    })),
  });
}

// ---------------------------------------------------------------- corpo
const filhos = [];
const linhas = texto.split('\n');
let i = 0;
let paragrafo = [];
function fecharParagrafo() {
  if (!paragrafo.length) return;
  filhos.push(new Paragraph({ alignment: AlignmentType.JUSTIFIED, spacing: { after: 140, line: 300 }, children: runs(paragrafo.join(' ')) }));
  paragrafo = [];
}
let listaNum = 0;
while (i < linhas.length) {
  const l = linhas[i];
  if (/^```/.test(l)) {
    fecharParagrafo();
    const bloco = [];
    i++;
    while (i < linhas.length && !/^```/.test(linhas[i])) bloco.push(linhas[i++]);
    i++;
    bloco.forEach((b, k) => filhos.push(new Paragraph({
      spacing: { after: k === bloco.length - 1 ? 160 : 0 }, shading: { type: ShadingType.CLEAR, color: 'auto', fill: 'F2F4F7' },
      children: [new TextRun({ text: b || ' ', font: 'Consolas', size: 17 })],
    })));
    continue;
  }
  if (l.trim() === '\\pagebreak') { fecharParagrafo(); filhos.push(new Paragraph({ children: [new PageBreak()] })); i++; continue; }
  if (l.trim() === '[[SUMARIO]]') {
    fecharParagrafo();
    filhos.push(new Paragraph({ heading: HeadingLevel.HEADING_1, children: [new TextRun('Sumário')] }));
    filhos.push(new TableOfContents('Sumário', { hyperlink: true, headingStyleRange: '1-2' }));
    filhos.push(new Paragraph({ children: runs('(No Word: clique com o botão direito no sumário → Atualizar campo.)', { size: 16, color: '888888', italics: true }) }));
    filhos.push(new Paragraph({ children: [new PageBreak()] }));
    i++; continue;
  }
  const h = l.match(/^(#{1,3})\s+(.*)$/);
  if (h) {
    fecharParagrafo();
    const nivel = [HeadingLevel.HEADING_1, HeadingLevel.HEADING_2, HeadingLevel.HEADING_3][h[1].length - 1];
    filhos.push(new Paragraph({ heading: nivel, children: runs(h[2]) }));
    i++; continue;
  }
  const img = l.match(/^!\[(.*)\]\(([^)]*)\)(?:\{w=([\d.]+)cm\})?\s*$/);
  if (img) { fecharParagrafo(); filhos.push(...imagem(img[1], img[2], img[3] && Number(img[3]))); i++; continue; }
  if (/^\|/.test(l)) {
    fecharParagrafo();
    const bloco = [];
    while (i < linhas.length && /^\|/.test(linhas[i])) bloco.push(linhas[i++]);
    filhos.push(tabela(bloco));
    filhos.push(new Paragraph({ spacing: { after: 120 }, children: [] }));
    continue;
  }
  const li = l.match(/^(\s*)- (.*)$/);
  if (li) {
    fecharParagrafo();
    filhos.push(new Paragraph({ numbering: { reference: 'marcadores', level: li[1].length >= 2 ? 1 : 0 }, spacing: { after: 60 }, children: runs(li[2]) }));
    i++; continue;
  }
  const ln = l.match(/^(\d+)\. (.*)$/);
  if (ln) {
    fecharParagrafo();
    if (ln[1] === '1') listaNum += 1;
    filhos.push(new Paragraph({ numbering: { reference: 'numeros', level: 0, instance: listaNum }, spacing: { after: 60 }, children: runs(ln[2]) }));
    i++; continue;
  }
  if (l.startsWith('> ')) {
    fecharParagrafo();
    filhos.push(new Paragraph({ indent: { left: 400 }, spacing: { after: 140 }, border: { left: { style: BorderStyle.SINGLE, size: 12, color: '2E5DA8', space: 8 } },
      children: runs(l.slice(2), { color: '333333' }) }));
    i++; continue;
  }
  if (!l.trim()) { fecharParagrafo(); i++; continue; }
  paragrafo.push(l.trim());
  i++;
}
fecharParagrafo();

// ---------------------------------------------------------------- capa
const secoes = [];
const margens = { top: 1134, bottom: 1134, left: 1134, right: 1134 };
if (capa) {
  const c = [];
  for (const l of capa.topo || []) c.push(new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 40 }, children: runs(l, { size: 24, bold: true }) }));
  c.push(new Paragraph({ spacing: { before: 2600 }, children: [] }));
  c.push(new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 200 }, children: runs(capa.titulo || '', { size: 44, bold: true, color: '1F3864' }) }));
  if (capa.subtitulo) c.push(new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 600 }, children: runs(capa.subtitulo, { size: 28, color: '444444' }) }));
  for (const l of capa.autores || []) c.push(new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 40 }, children: runs(l, { size: 24 }) }));
  c.push(new Paragraph({ spacing: { before: 2400 }, children: [] }));
  for (const l of capa.rodape || []) c.push(new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 40 }, children: runs(l, { size: 22 }) }));
  secoes.push({ properties: { page: { margin: margens } }, children: c });
}
secoes.push({
  properties: { page: { margin: margens } },
  headers: capa && capa.cabecalho ? { default: new Header({ children: [new Paragraph({ alignment: AlignmentType.RIGHT, children: runs(capa.cabecalho, { size: 16, color: '888888' }) })] }) } : undefined,
  footers: { default: new Footer({ children: [new Paragraph({ alignment: AlignmentType.CENTER, children: [new TextRun({ children: [PageNumber.CURRENT], size: 18, color: '666666' })] })] }) },
  children: filhos,
});

const doc = new Document({
  creator: 'Grupo Rede LoRa',
  title: capa?.titulo || path.basename(entrada),
  features: { updateFields: true },
  styles: {
    default: { document: { run: { font: FONTE, size: 22 } } },
    paragraphStyles: [
      { id: 'Heading1', name: 'Heading 1', basedOn: 'Normal', next: 'Normal', quickFormat: true,
        run: { font: FONTE, size: 32, bold: true, color: '1F3864' }, paragraph: { spacing: { before: 360, after: 160 }, keepNext: true, outlineLevel: 0 } },
      { id: 'Heading2', name: 'Heading 2', basedOn: 'Normal', next: 'Normal', quickFormat: true,
        run: { font: FONTE, size: 26, bold: true, color: '2E5DA8' }, paragraph: { spacing: { before: 260, after: 120 }, keepNext: true, outlineLevel: 1 } },
      { id: 'Heading3', name: 'Heading 3', basedOn: 'Normal', next: 'Normal', quickFormat: true,
        run: { font: FONTE, size: 23, bold: true, color: '333333' }, paragraph: { spacing: { before: 200, after: 100 }, keepNext: true, outlineLevel: 2 } },
    ],
  },
  numbering: {
    config: [
      { reference: 'marcadores', levels: [
        { level: 0, format: LevelFormat.BULLET, text: '•', alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 500, hanging: 260 } } } },
        { level: 1, format: LevelFormat.BULLET, text: '◦', alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 1000, hanging: 260 } } } },
      ] },
      { reference: 'numeros', levels: [
        { level: 0, format: LevelFormat.DECIMAL, text: '%1.', alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 500, hanging: 300 } } } },
      ] },
    ],
  },
  sections: secoes,
});

Packer.toBuffer(doc).then(b => { fs.writeFileSync(saida, b); console.log('gerado', saida, `(${nFig} figuras)`); });
