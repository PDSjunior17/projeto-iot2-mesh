// Gráfico de linha em SVG, sem biblioteca: um eixo só, linha de 2 px, grade discreta,
// mira vertical com dica ao passar o ponteiro (ou ao usar as setas do teclado).
const NS = 'http://www.w3.org/2000/svg';
const ALTURA = 210;
const M = { e: 46, d: 12, t: 10, b: 26 };

function el(nome, attrs = {}, pai) {
  const e = document.createElementNS(NS, nome);
  for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, v);
  if (pai) pai.appendChild(e);
  return e;
}

/** Escala "bonita": passos de 1, 2, 2,5 ou 5 vezes uma potência de 10. */
export function escalaBonita(min, max, alvo = 4) {
  if (!(max > min)) {
    const c = Math.abs(min) || 1;
    min -= c * 0.5;
    max += c * 0.5;
  }
  const bruto = (max - min) / alvo;
  const pot = 10 ** Math.floor(Math.log10(bruto));
  const f = bruto / pot;
  const passo = (f <= 1 ? 1 : f <= 2 ? 2 : f <= 2.5 ? 2.5 : f <= 5 ? 5 : 10) * pot;
  const ini = Math.floor(min / passo) * passo;
  const fim = Math.ceil(max / passo) * passo;
  const marcas = [];
  for (let v = ini; v <= fim + passo / 2; v += passo) marcas.push(Math.round(v / passo * 1e6) / 1e6 * passo);
  return { ini, fim, marcas, passo };
}

const PASSOS_TEMPO = [5, 10, 15, 30, 60, 120, 180, 360, 720, 1440, 2880, 10080].map((m) => m * 60000);

/** Marcas de tempo alinhadas à hora local (ou ao dia, nos passos de 1 dia ou mais). */
export function marcasDeTempo(de, ate, maxMarcas = 6) {
  const passo = PASSOS_TEMPO.find((p) => (ate - de) / p <= maxMarcas) ?? PASSOS_TEMPO.at(-1);
  const fusoMs = new Date(de).getTimezoneOffset() * -60000;
  const marcas = [];
  let t = Math.ceil((de + fusoMs) / passo) * passo - fusoMs;
  for (; t <= ate; t += passo) marcas.push(t);
  return { marcas, passo };
}

const fmtHora = new Intl.DateTimeFormat('pt-BR', { hour: '2-digit', minute: '2-digit' });
const fmtDia = new Intl.DateTimeFormat('pt-BR', { day: '2-digit', month: '2-digit' });
const fmtCompleto = new Intl.DateTimeFormat('pt-BR', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit' });

export function formatarNumero(v, decimais) {
  return v.toLocaleString('pt-BR', { minimumFractionDigits: decimais, maximumFractionDigits: decimais });
}

/**
 * Desenha um gráfico dentro de `caixa`.
 *   dados: [{ t: ms, v: número }] em ordem de tempo
 *   de, ate: limites do eixo do tempo (ms)
 *   opcoes: { nome, unidade, cor (var CSS), decimais }
 */
export function desenhar(caixa, dados, de, ate, opcoes) {
  caixa.replaceChildren();
  if (!dados.length) {
    const p = document.createElement('div');
    p.className = 'sem-dados';
    p.textContent = 'Nenhuma leitura neste período.';
    caixa.appendChild(p);
    return;
  }
  const L = Math.max(260, caixa.clientWidth || 320);
  const area = { x0: M.e, x1: L - M.d, y0: M.t, y1: ALTURA - M.b };
  const x = (t) => area.x0 + ((t - de) / (ate - de)) * (area.x1 - area.x0);

  let mn = Infinity, mx = -Infinity;
  for (const p of dados) {
    if (p.v < mn) mn = p.v;
    if (p.v > mx) mx = p.v;
  }
  const esc = escalaBonita(mn, mx);
  const y = (v) => area.y1 - ((v - esc.ini) / (esc.fim - esc.ini)) * (area.y1 - area.y0);

  const svg = el('svg', { viewBox: `0 0 ${L} ${ALTURA}`, role: 'img', tabindex: '0' });
  const ultimo = dados.at(-1);
  svg.setAttribute('aria-label',
    `${opcoes.nome}: ${dados.length} leituras, de ${formatarNumero(mn, opcoes.decimais)} a ${formatarNumero(mx, opcoes.decimais)} ${opcoes.unidade}; última ${formatarNumero(ultimo.v, opcoes.decimais)} ${opcoes.unidade}. Use as setas para percorrer.`);

  // grade e eixo y
  for (const v of esc.marcas) {
    el('line', { x1: area.x0, x2: area.x1, y1: y(v), y2: y(v), class: v === esc.ini ? 'g-eixo' : 'g-grade' }, svg);
    const tx = el('text', { x: area.x0 - 6, y: y(v) + 4, 'text-anchor': 'end', class: 'g-texto' }, svg);
    tx.textContent = formatarNumero(v, esc.passo < 1 ? 1 : 0);
  }
  // eixo x
  const { marcas, passo } = marcasDeTempo(de, ate);
  for (const t of marcas) {
    const tx = el('text', { x: x(t), y: ALTURA - 8, 'text-anchor': 'middle', class: 'g-texto' }, svg);
    tx.textContent = passo >= 86400000 ? fmtDia.format(t) : fmtHora.format(t);
  }

  // Linha, quebrada onde a estação ficou muito mais tempo calada que o normal NAQUELE trecho
  // (compara cada intervalo com os vizinhos, para não quebrar quando o intervalo de envio muda).
  const dts = [];
  for (let i = 1; i < dados.length; i++) dts.push(dados[i].t - dados[i - 1].t);
  const quebra = (i) => {
    if (i === 0) return true;
    const viz = [];
    for (let j = Math.max(0, i - 5); j <= Math.min(dts.length - 1, i + 3); j++) if (j !== i - 1) viz.push(dts[j]);
    viz.sort((a, b) => a - b);
    const normal = viz.length ? viz[viz.length >> 1] : 0;
    return dts[i - 1] > Math.max(normal * 5, 15 * 60000);
  };
  const corta = dados.map((_, i) => quebra(i));
  let d = '';
  dados.forEach((p, i) => {
    d += `${corta[i] ? 'M' : 'L'}${x(p.t).toFixed(1)},${y(p.v).toFixed(1)}`;
  });
  el('path', { d, class: 'g-linha', style: `stroke:${opcoes.cor}` }, svg);
  // ponto solto (uma leitura isolada não forma linha) ou, com poucos dados, todos os pontos
  dados.forEach((p, i) => {
    const sozinho = corta[i] && (i === dados.length - 1 || corta[i + 1]);
    if (sozinho || dados.length <= 40) el('circle', { cx: x(p.t), cy: y(p.v), r: 4, class: 'g-ponto', style: `fill:${opcoes.cor}` }, svg);
  });

  // mira e dica
  const mira = el('line', { y1: area.y0, y2: area.y1, class: 'g-mira', visibility: 'hidden' }, svg);
  const marca = el('circle', { r: 5, class: 'g-ponto', visibility: 'hidden', style: `fill:${opcoes.cor}` }, svg);
  const dica = document.createElement('div');
  dica.className = 'dica';
  dica.hidden = true;
  const vv = document.createElement('div'), chave = document.createElement('i'), num = document.createElement('span');
  vv.className = 'v';
  chave.style.background = opcoes.cor;
  vv.append(chave, num);
  const nn = document.createElement('div'), hh = document.createElement('div');
  nn.className = 'n';
  hh.className = 'h';
  nn.textContent = opcoes.nome;
  dica.append(vv, nn, hh);

  let atual = -1;
  function mostrar(i) {
    atual = Math.max(0, Math.min(dados.length - 1, i));
    const p = dados[atual];
    const px = x(p.t), py = y(p.v);
    mira.setAttribute('x1', px); mira.setAttribute('x2', px); mira.setAttribute('visibility', 'visible');
    marca.setAttribute('cx', px); marca.setAttribute('cy', py); marca.setAttribute('visibility', 'visible');
    num.textContent = `${formatarNumero(p.v, opcoes.decimais)} ${opcoes.unidade}`;
    hh.textContent = fmtCompleto.format(p.t);
    dica.hidden = false;
    const escala = caixa.clientWidth / L;
    const w = dica.offsetWidth;
    let left = px * escala + 12;
    if (left + w > caixa.clientWidth) left = px * escala - w - 12;
    dica.style.left = `${Math.max(0, left)}px`;
    dica.style.top = `${Math.max(0, py * escala - 52)}px`;
  }
  function esconder() {
    mira.setAttribute('visibility', 'hidden');
    marca.setAttribute('visibility', 'hidden');
    dica.hidden = true;
    atual = -1;
  }
  function maisPerto(clientX) {
    const r = svg.getBoundingClientRect();
    const t = de + (((clientX - r.left) / r.width) * L - area.x0) / (area.x1 - area.x0) * (ate - de);
    let lo = 0, hi = dados.length - 1;
    while (lo < hi) {
      const m = (lo + hi) >> 1;
      if (dados[m].t < t) lo = m + 1; else hi = m;
    }
    return lo > 0 && Math.abs(dados[lo - 1].t - t) < Math.abs(dados[lo].t - t) ? lo - 1 : lo;
  }
  svg.addEventListener('pointermove', (e) => mostrar(maisPerto(e.clientX)));
  svg.addEventListener('pointerdown', (e) => mostrar(maisPerto(e.clientX)));
  svg.addEventListener('pointerleave', () => { if (document.activeElement !== svg) esconder(); });
  svg.addEventListener('blur', esconder);
  svg.addEventListener('keydown', (e) => {
    if (e.key === 'ArrowLeft') { mostrar(atual < 0 ? dados.length - 1 : atual - 1); e.preventDefault(); }
    else if (e.key === 'ArrowRight') { mostrar(atual < 0 ? dados.length - 1 : atual + 1); e.preventDefault(); }
    else if (e.key === 'Escape') esconder();
  });

  caixa.append(svg, dica);
}
