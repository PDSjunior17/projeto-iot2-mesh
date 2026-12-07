// Gráfico de linha em SVG, sem biblioteca.
// - eixo X é tempo de verdade (não índice): de `from` até `to`;
// - a linha quebra onde a série ficou muito mais calada que o normal;
// - várias séries no mesmo gráfico (uma por estação, no modo "Todas");
// - linhas tracejadas de limite (mín./máx.);
// - mira + dica com o mouse/toque e com o teclado (← → Home End Esc).

const NS = 'http://www.w3.org/2000/svg';
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;' }[c]));

// Intervalo "normal" da série = mediana dos intervalos; quebra quando passa de 3× isso (mín. 3 min).
function gapThreshold(points) {
  if (points.length < 3) return Infinity;
  const d = [];
  for (let i = 1; i < points.length; i++) d.push(points[i].t - points[i - 1].t);
  d.sort((a, b) => a - b);
  const median = d[Math.floor(d.length / 2)];
  return Math.max(median * 3, 3 * 60e3);
}

function segments(points) {
  const limit = gapThreshold(points);
  const out = [];
  let cur = [];
  for (let i = 0; i < points.length; i++) {
    if (i && points[i].t - points[i - 1].t > limit) { out.push(cur); cur = []; }
    cur.push(points[i]);
  }
  if (cur.length) out.push(cur);
  return out;
}

function timeLabel(t, span) {
  const d = new Date(t);
  if (span <= 36 * 3600e3) return d.toLocaleTimeString('pt-BR', { hour:'2-digit', minute:'2-digit' });
  return d.toLocaleDateString('pt-BR', { day:'2-digit', month:'2-digit' });
}

/**
 * @param {HTMLElement} container
 * @param {object} opt
 *   series: [{ label, color, points:[{date:Date, value:number}] }]
 *   unit, decimals, title, from:Date, to:Date, limits:{min?, max?}
 */
export function drawChart(container, opt) {
  const { unit = '', decimals = 1, title = '', limits = {} } = opt;
  const series = (opt.series || [])
    .map(s => ({ ...s, points: s.points.filter(p => Number.isFinite(p.value) && p.date).map(p => ({ t: +p.date, v: p.value })).sort((a, b) => a.t - b.t) }))
    .filter(s => s.points.length);

  if (!series.length) { container.innerHTML = '<div class="empty-cell">Sem dados para esta variável no período.</div>'; return; }

  const all = series.flatMap(s => s.points);
  const from = +(opt.from || all[0].t), to = +(opt.to || all.at(-1).t);
  const span = Math.max(to - from, 60e3);

  let min = Math.min(...all.map(p => p.v)), max = Math.max(...all.map(p => p.v));
  if (Number.isFinite(limits.min)) min = Math.min(min, limits.min);
  if (Number.isFinite(limits.max)) max = Math.max(max, limits.max);
  if (min === max) { min -= 1; max += 1; }
  const pad = (max - min) * 0.12; min -= pad; max += pad;

  const w = 640, h = 155, left = 40, right = 12, top = 12, bottom = 22;
  const iw = w - left - right, ih = h - top - bottom;
  const x = t => left + (t - from) / span * iw;
  const y = v => top + (max - v) / (max - min) * ih;
  const fmtV = v => Number(v).toFixed(decimals);

  let svg = '';
  // grade horizontal
  for (const f of [0, 0.5, 1]) {
    const yy = top + ih * f, v = max - (max - min) * f;
    svg += `<line class="chart-gridline" x1="${left}" y1="${yy}" x2="${w - right}" y2="${yy}"/><text class="chart-label" x="${left - 7}" y="${yy + 3}" text-anchor="end">${fmtV(v)}</text>`;
  }
  // marcas de tempo
  for (let i = 0; i <= 4; i++) {
    const t = from + span * i / 4, xx = x(t);
    const anchor = i === 0 ? 'start' : i === 4 ? 'end' : 'middle';
    svg += `<text class="chart-label" x="${xx}" y="${h - 4}" text-anchor="${anchor}">${timeLabel(t, span)}</text>`;
  }
  // limites
  for (const [k, label] of [['max', 'máx'], ['min', 'mín']]) {
    const v = limits[k];
    if (!Number.isFinite(v)) continue;
    svg += `<line class="chart-limit" x1="${left}" y1="${y(v)}" x2="${w - right}" y2="${y(v)}"/><text class="chart-limit-label" x="${w - right - 2}" y="${y(v) - 3}" text-anchor="end">${label} ${fmtV(v)}</text>`;
  }
  // séries
  for (const s of series) {
    for (const seg of segments(s.points)) {
      if (seg.length === 1) {
        svg += `<circle cx="${x(seg[0].t).toFixed(1)}" cy="${y(seg[0].v).toFixed(1)}" r="2.2" fill="${s.color}"/>`;
      } else {
        const d = seg.map((p, i) => `${i ? 'L' : 'M'}${x(p.t).toFixed(1)},${y(p.v).toFixed(1)}`).join(' ');
        svg += `<path class="chart-line" d="${d}" stroke="${s.color}"/>`;
      }
    }
  }
  svg += `<g class="chart-cursor" visibility="hidden"><line class="chart-crosshair" y1="${top}" y2="${top + ih}"/>${series.map(s => `<circle class="chart-dot" r="3.6" fill="${s.color}"/>`).join('')}</g>`;
  svg += `<rect class="chart-hit" x="${left}" y="${top}" width="${iw}" height="${ih}" fill="transparent"/>`;

  const legend = series.length > 1
    ? `<div class="chart-legend">${series.map(s => `<span><i style="background:${s.color}"></i>${esc(s.label)}</span>`).join('')}</div>` : '';

  container.innerHTML = `${legend}<div class="chart-svg"><svg viewBox="0 0 ${w} ${h}" role="img" tabindex="0" aria-label="Gráfico de ${esc(title)}. Use as setas para percorrer as leituras.">${svg}</svg><div class="chart-tip" hidden></div></div>`;

  // ---- interação ----
  const root = container.querySelector('svg');
  const tip = container.querySelector('.chart-tip');
  const cursor = root.querySelector('.chart-cursor');
  const cross = cursor.querySelector('line');
  const dots = [...cursor.querySelectorAll('circle')];
  const times = [...new Set(all.map(p => p.t))].sort((a, b) => a - b);
  let idx = -1;

  const nearest = (pts, t) => {
    let best = null, bd = Infinity;
    for (const p of pts) { const d = Math.abs(p.t - t); if (d < bd) { bd = d; best = p; } }
    return best;
  };

  function show(t) {
    const tol = span / 40; // só mostra o ponto da série se estiver perto do instante
    cursor.setAttribute('visibility', 'visible');
    cross.setAttribute('x1', x(t)); cross.setAttribute('x2', x(t));
    const rows = [];
    series.forEach((s, i) => {
      const p = nearest(s.points, t);
      const ok = p && Math.abs(p.t - t) <= tol;
      dots[i].setAttribute('visibility', ok ? 'visible' : 'hidden');
      if (ok) {
        dots[i].setAttribute('cx', x(p.t)); dots[i].setAttribute('cy', y(p.v));
        rows.push(`<div><i style="background:${s.color}"></i>${series.length > 1 ? esc(s.label) + ': ' : ''}<b>${fmtV(p.v)}</b> ${esc(unit)}</div>`);
      }
    });
    tip.innerHTML = `<small>${new Date(t).toLocaleString('pt-BR', { day:'2-digit', month:'2-digit', hour:'2-digit', minute:'2-digit' })}</small>${rows.join('')}`;
    tip.hidden = false;
    const r = root.getBoundingClientRect();
    const px = x(t) / w * r.width;
    tip.style.left = px > r.width / 2 ? '' : `${px + 12}px`;
    tip.style.right = px > r.width / 2 ? `${r.width - px + 12}px` : '';
  }
  function hide() { cursor.setAttribute('visibility', 'hidden'); tip.hidden = true; }

  function fromEvent(e) {
    const r = root.getBoundingClientRect();
    const sx = (e.clientX - r.left) / r.width * w;
    const t = from + (sx - left) / iw * span;
    const p = nearest(all, t);
    idx = times.indexOf(p.t);
    show(p.t);
  }
  root.addEventListener('pointermove', fromEvent);
  root.addEventListener('pointerdown', fromEvent);
  root.addEventListener('pointerleave', e => { if (e.pointerType === 'mouse') hide(); });
  root.addEventListener('blur', hide);
  root.addEventListener('keydown', e => {
    if (e.key === 'Escape') { hide(); return; }
    const step = { ArrowLeft: -1, ArrowRight: 1 }[e.key];
    if (step) idx = idx < 0 ? times.length - 1 : Math.min(times.length - 1, Math.max(0, idx + step));
    else if (e.key === 'Home') idx = 0;
    else if (e.key === 'End') idx = times.length - 1;
    else return;
    e.preventDefault();
    show(times[idx]);
  });
}
