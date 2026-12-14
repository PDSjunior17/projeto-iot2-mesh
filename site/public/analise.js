// Análise de dados das leituras do período (sem dependências; testado em tool/analise.test.mjs).
// Entrada: pontos { date: Date, value: number }. Tudo é calculado no navegador, sobre as
// leituras já baixadas para os gráficos: não gasta leituras extras do Firestore.

/** Estatística descritiva + tendência (mínimos quadrados, unidades por hora). */
export function estatistica(pontos) {
  const pts = pontos.filter(p => p && p.date instanceof Date && Number.isFinite(p.value)).sort((a, b) => a.date - b.date);
  const n = pts.length;
  if (!n) return null;
  let soma = 0, iMin = 0, iMax = 0;
  pts.forEach((p, i) => {
    soma += p.value;
    if (p.value < pts[iMin].value) iMin = i;
    if (p.value > pts[iMax].value) iMax = i;
  });
  const media = soma / n;
  const desvio = n > 1 ? Math.sqrt(pts.reduce((a, p) => a + (p.value - media) ** 2, 0) / (n - 1)) : 0;
  const ordenados = pts.map(p => p.value).sort((a, b) => a - b);
  const mediana = n % 2 ? ordenados[(n - 1) / 2] : (ordenados[n / 2 - 1] + ordenados[n / 2]) / 2;

  let porHora = 0;
  if (n > 1) {
    const t0 = pts[0].date.getTime();
    const xs = pts.map(p => (p.date.getTime() - t0) / 3.6e6);
    const mx = xs.reduce((a, b) => a + b, 0) / n;
    let sxy = 0, sxx = 0;
    xs.forEach((x, i) => { sxy += (x - mx) * (pts[i].value - media); sxx += (x - mx) ** 2; });
    if (sxx > 0) porHora = sxy / sxx;
  }
  const faixa = pts[iMax].value - pts[iMin].value;
  const limiar = Math.max(1e-9, 0.05 * faixa);
  const tendencia = porHora > limiar ? 'subindo' : porHora < -limiar ? 'caindo' : 'estável';
  const ultimo = pts[n - 1];
  const z = desvio > 0 ? (ultimo.value - media) / desvio : 0;
  return {
    n, media, desvio, mediana,
    minimo: pts[iMin].value, minimoEm: pts[iMin].date,
    maximo: pts[iMax].value, maximoEm: pts[iMax].date,
    ultimo: ultimo.value, ultimoEm: ultimo.date, z,
    porHora, tendencia,
    inicio: pts[0].date, fim: ultimo.date,
  };
}

/** Média por hora do dia (0–23), para achar o horário de pico. Horas sem dados ficam null. */
export function perfilPorHora(pontos) {
  const soma = Array(24).fill(0), cont = Array(24).fill(0);
  for (const p of pontos) {
    if (!(p.date instanceof Date) || !Number.isFinite(p.value)) continue;
    const h = p.date.getHours();
    soma[h] += p.value; cont[h] += 1;
  }
  const medias = soma.map((s, h) => cont[h] ? s / cont[h] : null);
  let pico = null, vale = null;
  medias.forEach((m, h) => {
    if (m === null) return;
    if (pico === null || m > medias[pico]) pico = h;
    if (vale === null || m < medias[vale]) vale = h;
  });
  return { medias, contagem: cont, pico, vale };
}

/**
 * Fração do tempo fora dos limites { min, max }: cada leitura "vale" até a próxima
 * (no máximo `tetoMs`, para um buraco sem dados não contar como fora do limite).
 */
export function tempoForaDoLimite(pontos, limites, tetoMs = 15 * 60e3) {
  const { min, max } = limites || {};
  if (!Number.isFinite(min) && !Number.isFinite(max)) return null;
  const pts = pontos.filter(p => Number.isFinite(p.value)).sort((a, b) => a.date - b.date);
  let total = 0, fora = 0, eventos = 0, antesFora = false;
  pts.forEach((p, i) => {
    const prox = pts[i + 1];
    const dur = prox ? Math.min(prox.date - p.date, tetoMs) : 0;
    const estaFora = (Number.isFinite(min) && p.value < min) || (Number.isFinite(max) && p.value > max);
    total += dur;
    if (estaFora) fora += dur;
    if (estaFora && !antesFora) eventos += 1;
    antesFora = estaFora;
  });
  return { fracao: total ? fora / total : 0, eventos };
}

/** Correlação de Pearson entre duas variáveis medidas na mesma leitura. null se < 3 pares. */
export function correlacao(pares) {
  const ps = pares.filter(([a, b]) => Number.isFinite(a) && Number.isFinite(b));
  const n = ps.length;
  if (n < 3) return null;
  const ma = ps.reduce((s, [a]) => s + a, 0) / n, mb = ps.reduce((s, [, b]) => s + b, 0) / n;
  let sab = 0, saa = 0, sbb = 0;
  for (const [a, b] of ps) { sab += (a - ma) * (b - mb); saa += (a - ma) ** 2; sbb += (b - mb) ** 2; }
  return saa > 0 && sbb > 0 ? sab / Math.sqrt(saa * sbb) : null;
}

/** Texto da correlação para o usuário. */
export function descreverCorrelacao(r) {
  if (r === null) return 'sem dados suficientes';
  const a = Math.abs(r);
  const forca = a >= 0.7 ? 'forte' : a >= 0.4 ? 'moderada' : a >= 0.2 ? 'fraca' : 'desprezível';
  return forca === 'desprezível' ? 'sem relação aparente' : `${forca} ${r > 0 ? 'positiva' : 'negativa'}`;
}

/** CSV (separador ";" e vírgula decimal, como o Excel em português abre direto). */
export function paraCsv(linhas, colunas) {
  const cel = v => {
    if (v === null || v === undefined) return '';
    if (v instanceof Date) return v.toISOString();
    if (typeof v === 'number') return String(v).replace('.', ',');
    const s = String(v);
    return /[;"\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  return [colunas.join(';'), ...linhas.map(l => colunas.map(c => cel(l[c])).join(';'))].join('\r\n') + '\r\n';
}
