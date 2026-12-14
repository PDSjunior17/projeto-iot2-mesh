import { isFirebaseConfigured, authState, login, logout, isAuthorized, watchStations, watchReadings, saveStationConfig, sendCommand, watchCommands } from './dados.js';
import { drawChart } from './grafico.js';
import { estatistica, perfilPorHora, tempoForaDoLimite, correlacao, descreverCorrelacao, paraCsv } from './analise.js';

// Nome, unidade, cor e casas decimais de cada variável.
// Variáveis novas aparecem sozinhas com o nome da chave; para dar nome e unidade, acrescente aqui.
// Chaves que começam com "_" (por exemplo _idade, _seq) são de controle e não viram gráfico.
const VARIAVEIS = {
  T:   { nome: 'Temperatura', unidade: '°C',  cor: '#ffad70', casas: 1 },
  U:   { nome: 'Umidade',     unidade: '%',   cor: '#55d4df', casas: 1 },
  bat: { nome: 'Bateria',     unidade: '%',   cor: '#54d6a0', casas: 0 },
  P:   { nome: 'Pressão',     unidade: 'hPa', cor: '#b49aff', casas: 1 },
  ir:  { nome: 'Infravermelho (1 = detectou)', unidade: '', cor: '#ff7a90', casas: 0 },
  det: { nome: 'Detecções', unidade: '', cor: '#e8d26a', casas: 0 },
  cont: { nome: 'Cliques no botão', unidade: '', cor: '#f0a35e', casas: 0 },
  luz: { nome: 'Luminosidade', unidade: '%', cor: '#ffd84d', casas: 0 },
  disp: { nome: 'Número no display', unidade: '', cor: '#7fd17f', casas: 0 },
};
const ORDEM = Object.keys(VARIAVEIS);
const varInfo = k => VARIAVEIS[k] || { nome: k, unidade: '', cor: '#8eb5ff', casas: 2 };
// Cores das estações no modo "Todas" (fixas pela ordem do ID, não mudam ao filtrar).
const CORES_ESTACOES = ['#6ca8ff', '#ffad70', '#54d6a0', '#b49aff', '#ff7a90', '#e8d26a', '#55d4df', '#c7cfdb'];
const SEM_SINAL_MS = 30 * 60e3;

const $ = id => document.getElementById(id);
const state = {
  user: null, stations: [], readings: new Map(), unsub: new Map(), demoCmds: {},
  selected: 'all', period: '24h', search: '',
  demo: new URLSearchParams(location.search).has('demo'),
};
const periods = { '6h': 6 * 3600e3, '24h': 24 * 3600e3, '7d': 7 * 86400e3, '30d': 30 * 86400e3 };
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const stamp = value => {
  const d = value?.toDate ? value.toDate() : value?.seconds ? new Date(value.seconds * 1000) : value instanceof Date ? value : value ? new Date(value) : null;
  return d && !Number.isNaN(d.getTime()) ? d : null;
};
const fmt = d => d ? d.toLocaleString('pt-BR', { day: '2-digit', month: '2-digit', year: '2-digit', hour: '2-digit', minute: '2-digit' }) : '—';
const fmtNum = (k, v) => Number(v).toFixed(varInfo(k).casas);
const stationName = s => s?.nome || s?.id || '—';

// ---------- leituras ----------

// Separa valores (viram gráfico) de chaves de controle ("_idade", "_seq").
function splitValues(reading) {
  let raw = {};
  if (reading.valores && typeof reading.valores === 'object') raw = reading.valores;
  else for (const part of String(reading.texto || '').split(';')) {
    const m = part.trim().match(/^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(-?\d+(?:[.,]\d+)?)$/);
    if (m) raw[m[1]] = m[2].replace(',', '.');
  }
  const values = {}, meta = {};
  for (const [k, v] of Object.entries(raw)) {
    const n = Number(v);
    if (Number.isFinite(n)) (k.startsWith('_') ? meta : values)[k] = n;
  }
  return { values, meta };
}

// Hora da medição: `medidoEm` se o receptor gravar; senão recebidoEm − _idade (segundos);
// senão a hora de chegada ao receptor (comportamento atual).
function enrich(reading) {
  const { values, meta } = splitValues(reading);
  const recv = stamp(reading.recebidoEm);
  let date = stamp(reading.medidoEm);
  if (!date && recv && Number.isFinite(meta._idade) && meta._idade >= 0) date = new Date(recv.getTime() - meta._idade * 1000);
  return { ...reading, _values: values, _meta: meta, _recv: recv, _date: date || recv };
}

const cleanValues = obj => Object.fromEntries(Object.entries(obj || {}).filter(([k, v]) => !k.startsWith('_') && Number.isFinite(Number(v))).map(([k, v]) => [k, Number(v)]));

function cutoff() { return Date.now() - (periods[state.period] || periods['24h']); }
function visibleStations() { return state.selected === 'all' ? state.stations : state.stations.filter(s => s.id === state.selected); }
function filteredReadings() {
  const min = cutoff(), out = [];
  for (const s of visibleStations()) for (const r of state.readings.get(s.id) || []) {
    if (r._date && r._date.getTime() >= min) out.push({ ...r, _station: s });
  }
  return out.sort((a, b) => b._date - a._date);
}

// ---------- estado das estações e alertas ----------

function lastSeen(s) { return stamp(s.vistoEm || s.ultimaEm); }
function activeStation(s) { const d = lastSeen(s); return !!d && Date.now() - d.getTime() <= SEM_SINAL_MS; }

function limitsOf(s) {
  const out = {};
  for (const [k, l] of Object.entries(s?.limites || {})) {
    const min = Number.isFinite(l?.min) ? l.min : undefined, max = Number.isFinite(l?.max) ? l.max : undefined;
    if (min !== undefined || max !== undefined) out[k] = { min, max };
  }
  return out;
}
function outOfLimit(s, k, v) {
  const l = limitsOf(s)[k];
  if (!l || !Number.isFinite(v)) return null;
  if (l.min !== undefined && v < l.min) return { lado: 'abaixo do mín.', lim: l.min };
  if (l.max !== undefined && v > l.max) return { lado: 'acima do máx.', lim: l.max };
  return null;
}
// Alerta = último valor da estação fora do limite configurado.
function stationAlerts(s) {
  const ultima = cleanValues(s.ultima), list = [];
  for (const k of Object.keys(limitsOf(s))) {
    const o = outOfLimit(s, k, ultima[k]);
    if (o) list.push({ s, k, v: ultima[k], ...o });
  }
  return list;
}

// ---------- telas ----------

function showLogin() { $('loginView').hidden = false; $('appView').hidden = true; }
function showApp() { $('loginView').hidden = true; $('appView').hidden = false; }
function setConnection(ok, msg) { $('connectionDot').parentElement.classList.toggle('online', !!ok); $('connectionText').textContent = msg; }
function stationColor(s) { return CORES_ESTACOES[Math.max(0, state.stations.indexOf(s)) % CORES_ESTACOES.length]; }

function selectStation(id) { state.selected = id; render(); }

function renderStations() {
  const nav = $('stationNav');
  if (!state.stations.length) nav.innerHTML = '<p class="muted tiny">Nenhuma estação encontrada.</p>';
  else {
    nav.innerHTML = `<button class="station-link ${state.selected === 'all' ? 'active' : ''}" data-station="all">◉ Todas as estações</button>` +
      state.stations.map(s => {
        const cls = stationAlerts(s).length ? 'alert' : activeStation(s) ? 'ok' : 'off';
        const tip = cls === 'alert' ? 'Valor fora do limite' : cls === 'ok' ? 'Ativa' : 'Sem sinal há mais de 30 min';
        return `<button class="station-link ${state.selected === s.id ? 'active' : ''}" data-station="${esc(s.id)}" title="${tip}"><i class="dot ${cls}"></i>${esc(stationName(s))}</button>`;
      }).join('');
    nav.querySelectorAll('[data-station]').forEach(b => b.addEventListener('click', () => selectStation(b.dataset.station)));
  }
  // seletor do celular (a barra lateral some em telas estreitas)
  const sel = $('stationSelect');
  sel.innerHTML = `<option value="all">Todas as estações</option>` + state.stations.map(s => `<option value="${esc(s.id)}">${esc(stationName(s))}</option>`).join('');
  sel.value = state.selected;
  const st = state.stations.find(s => s.id === state.selected);
  $('selectedStationName').textContent = state.selected === 'all' ? 'Todas as estações' : stationName(st) + (st?.nome ? ` · ${st.id}` : '');
  $('configBtn').hidden = !st;
}

function renderAlerts() {
  const alerts = visibleStations().flatMap(stationAlerts);
  const box = $('alertsBox');
  box.hidden = !alerts.length;
  box.innerHTML = alerts.map(a => {
    const info = varInfo(a.k), quando = stamp(a.s.ultimaEm || a.s.vistoEm);
    return `<div class="alert-item"><span class="alert-icon">⚠</span><div><strong>${esc(stationName(a.s))}</strong> — ${esc(info.nome)} ${fmtNum(a.k, a.v)} ${esc(info.unidade)} ${a.lado} ${fmtNum(a.k, a.lim)} ${esc(info.unidade)}<small>${quando ? 'última leitura ' + fmt(quando) : ''}</small></div></div>`;
  }).join('');
}

function avgOfLatest(stations, key) {
  const vals = stations.map(s => cleanValues(s.ultima)[key]).filter(Number.isFinite);
  return vals.length ? vals.reduce((a, b) => a + b, 0) / vals.length : null;
}

function renderMetrics(readings) {
  const stations = visibleStations(), active = stations.filter(activeStation).length;
  $('metricStations').textContent = stations.length;
  $('metricActive').textContent = `${active} ativa${active === 1 ? '' : 's'} · ${stations.length - active} sem sinal`;
  const t = avgOfLatest(stations, 'T'), u = avgOfLatest(stations, 'U');
  $('metricTemp').textContent = t === null ? '—' : t.toFixed(1) + ' °C';
  $('metricHumidity').textContent = u === null ? '—' : u.toFixed(1) + ' %';
  const sub = stations.length > 1 ? 'Média das últimas leituras' : 'Última leitura';
  $('metricTempSub').textContent = sub; $('metricHumiditySub').textContent = sub;
  const last = readings[0];
  $('metricLast').textContent = last ? last._date.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' }) : '—';
  $('metricLastStation').textContent = last ? stationName(last._station) : 'Nenhuma leitura';
  $('readingCount').textContent = `${readings.length} leitura${readings.length === 1 ? '' : 's'}`;
}

function renderCharts(readings) {
  const grid = $('chartsGrid');
  const keys = [...new Set(readings.flatMap(r => Object.keys(r._values)))]
    .sort((a, b) => (ORDEM.indexOf(a) + 1 || 99) - (ORDEM.indexOf(b) + 1 || 99) || a.localeCompare(b));
  if (!keys.length) { grid.innerHTML = '<div class="empty-card">Nenhuma leitura numérica no período selecionado.</div>'; return; }

  const stations = visibleStations();
  const multi = stations.length > 1;
  const single = multi ? null : stations[0];
  grid.innerHTML = keys.map((k, i) => {
    const info = varInfo(k);
    let head = '';
    if (single) {
      const last = readings.find(r => Number.isFinite(r._values[k]));
      const out = last && outOfLimit(single, k, last._values[k]);
      head = `<div><span class="chart-value ${out ? 'out' : ''}">${last ? fmtNum(k, last._values[k]) : '—'}</span><span class="chart-unit">${esc(info.unidade)}</span></div>`;
    } else {
      head = `<span class="chart-unit">${esc(info.unidade)}</span>`;
    }
    return `<article class="chart-card"><div class="chart-title"><h3>${esc(info.nome)}</h3>${head}</div><div class="chart-wrap" data-chart="${i}"></div></article>`;
  }).join('');

  const from = new Date(cutoff()), to = new Date();
  keys.forEach((k, i) => {
    const info = varInfo(k);
    const pts = list => list.filter(r => Number.isFinite(r._values[k])).map(r => ({ date: r._date, value: r._values[k] }));
    const series = multi
      ? stations.map(s => ({ label: stationName(s), color: stationColor(s), points: pts(readings.filter(r => r._station === s)) }))
      : [{ label: info.nome, color: info.cor, points: pts(readings) }];
    drawChart(grid.querySelector(`[data-chart="${i}"]`), {
      series, unit: info.unidade, decimals: info.casas, title: info.nome, from, to,
      limits: single ? limitsOf(single)[k] || {} : {},
    });
  });
}

// ---------- análise de dados ----------

const fmtHora = d => d.toLocaleString('pt-BR', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });
const fmtTaxa = (k, v) => `${v > 0 ? '+' : ''}${Number(v).toFixed(Math.max(1, varInfo(k).casas))}${varInfo(k).unidade ? ' ' + varInfo(k).unidade : ''}/h`;
// Variáveis de controle/estado: a estatística delas não diz nada (número escolhido, contador).
const SEM_ESTATISTICA = new Set(['disp']);

function keysOf(readings) {
  return [...new Set(readings.flatMap(r => Object.keys(r._values)))]
    .sort((a, b) => (ORDEM.indexOf(a) + 1 || 99) - (ORDEM.indexOf(b) + 1 || 99) || a.localeCompare(b));
}

function renderAnalysis(readings) {
  const keys = keysOf(readings).filter(k => !SEM_ESTATISTICA.has(k));
  const stations = visibleStations();
  const single = stations.length === 1 ? stations[0] : null;
  const insights = [];
  const rows = keys.map(k => {
    const info = varInfo(k), u = info.unidade ? ' ' + info.unidade : '';
    const pts = readings.filter(r => Number.isFinite(r._values[k])).map(r => ({ date: r._date, value: r._values[k] }));
    const s = estatistica(pts);
    if (!s) return '';
    const perfil = perfilPorHora(pts);
    const fora = single ? tempoForaDoLimite(pts, limitsOf(single)[k]) : null;
    const tCls = s.tendencia === 'subindo' ? 'trend-up' : s.tendencia === 'caindo' ? 'trend-down' : '';
    const seta = s.tendencia === 'subindo' ? '↗' : s.tendencia === 'caindo' ? '↘' : '→';

    // Frases automáticas (os "insights"): tendência, anomalia do último valor, pico, limites.
    if (s.n >= 5 && s.tendencia !== 'estável') {
      insights.push({ cls: s.tendencia === 'subindo' ? 'up' : 'down', txt: `<strong>${esc(info.nome)}</strong> está ${s.tendencia} (${fmtTaxa(k, s.porHora)}).`, sub: `de ${fmtNum(k, s.minimo)}${u} a ${fmtNum(k, s.maximo)}${u} no período` });
    }
    if (s.n >= 8 && Math.abs(s.z) >= 2) {
      insights.push({ cls: 'warn', txt: `Último valor de <strong>${esc(info.nome)}</strong> (${fmtNum(k, s.ultimo)}${u}) está fora do normal do período.`, sub: `${Math.abs(s.z).toFixed(1)} desvios ${s.z > 0 ? 'acima' : 'abaixo'} da média (${fmtNum(k, s.media)}${u})` });
    }
    if (fora && fora.eventos) {
      insights.push({ cls: 'warn', txt: `<strong>${esc(info.nome)}</strong> ficou fora do limite ${fora.eventos} vez${fora.eventos > 1 ? 'es' : ''} (${(fora.fracao * 100).toFixed(0)}% do tempo).`, sub: 'limites definidos em ⚙ Configurar estação' });
    }
    const horasComDados = perfil.contagem.filter(c => c > 0).length;
    if (perfil.pico !== null && horasComDados >= 3 && perfil.medias[perfil.pico] !== perfil.medias[perfil.vale]) {
      insights.push({ cls: '', txt: `<strong>${esc(info.nome)}</strong>: maior média às ${perfil.pico}h (${fmtNum(k, perfil.medias[perfil.pico])}${u}), menor às ${perfil.vale}h (${fmtNum(k, perfil.medias[perfil.vale])}${u}).`, sub: `média por hora do dia, ${horasComDados} horas com dados` });
    }

    const pico = perfil.pico !== null && horasComDados >= 2 ? `${perfil.pico}h` : '—';
    return `<tr><td>${esc(info.nome)}${u ? `<small>${esc(info.unidade)}</small>` : ''}</td><td>${s.n}</td>` +
      `<td>${fmtNum(k, s.minimo)}<small>${fmtHora(s.minimoEm)}</small></td><td>${fmtNum(k, s.maximo)}<small>${fmtHora(s.maximoEm)}</small></td>` +
      `<td>${fmtNum(k, s.media)}</td><td>${fmtNum(k, s.mediana)}</td><td>${s.desvio.toFixed(Math.max(1, info.casas))}</td>` +
      `<td class="${tCls}">${seta} ${s.tendencia}${s.n > 1 ? `<small>${fmtTaxa(k, s.porHora)}</small>` : ''}</td><td>${pico}</td>` +
      `<td>${fora ? `${(fora.fracao * 100).toFixed(0)}%<small>${fora.eventos} evento${fora.eventos === 1 ? '' : 's'}</small>` : '<small>sem limite</small>'}</td></tr>`;
  }).filter(Boolean);
  $('statsBody').innerHTML = rows.length ? rows.join('') : '<tr><td colspan="10" class="empty-cell">Nenhuma leitura numérica no período.</td></tr>';

  // Correlação entre pares de variáveis da mesma leitura (só com uma estação selecionada).
  const box = $('corrBox');
  const pares = [];
  if (single) for (let i = 0; i < keys.length; i++) for (let j = i + 1; j < keys.length; j++) {
    const r = correlacao(readings.map(x => [x._values[keys[i]], x._values[keys[j]]]));
    if (r !== null) pares.push(`<strong>${esc(varInfo(keys[i]).nome)}</strong> × <strong>${esc(varInfo(keys[j]).nome)}</strong>: r = ${r.toFixed(2)} (${descreverCorrelacao(r)})`);
  }
  box.hidden = !pares.length && !(!single && rows.length);
  box.innerHTML = pares.length ? 'Correlação no período — ' + pares.join(' · ')
    : 'Estatísticas com todas as estações juntas. Escolha uma estação para ver a correlação entre as variáveis e o tempo fora dos limites.';

  if (!insights.length && rows.length) insights.push({ cls: '', txt: 'Nada fora do comum no período: valores estáveis e dentro dos limites.', sub: `${readings.length} leituras analisadas` });
  $('insights').innerHTML = insights.slice(0, 8).map(i => `<div class="insight ${i.cls}">${i.txt}<small>${esc(i.sub)}</small></div>`).join('');
}

function exportCsv() {
  const readings = filteredReadings().slice().reverse();
  const keys = keysOf(readings);
  const linhas = readings.map(r => ({ estacao: r._station.id, nome: stationName(r._station), medido_em: r._date, recebido_em: r._recv, ...r._values }));
  const csv = paraCsv(linhas, ['estacao', 'nome', 'medido_em', 'recebido_em', ...keys]);
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob(['\ufeff' + csv], { type: 'text/csv;charset=utf-8' }));
  a.download = `leituras_${state.selected === 'all' ? 'todas' : state.selected}_${state.period}_${new Date().toISOString().slice(0, 10)}.csv`;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
}

function renderTable(readings) {
  const q = state.search.toLocaleLowerCase('pt-BR');
  const rows = readings.filter(r => !q || `${stationName(r._station)} ${r._station.id} ${r.texto || ''}`.toLocaleLowerCase('pt-BR').includes(q));
  $('readingsBody').innerHTML = rows.length ? rows.slice(0, 150).map(r => {
    const pills = Object.entries(r._values).map(([k, v]) => `<span class="reading-pill ${outOfLimit(r._station, k, v) ? 'out' : ''}">${esc(k)}: ${fmtNum(k, v)}</span>`).join('');
    const atraso = r._recv && Math.abs(r._recv - r._date) > 60e3 ? `<br><span class="muted tiny">recebida ${fmt(r._recv)}</span>` : '';
    return `<tr><td class="station-cell">${esc(stationName(r._station))}<br><span class="muted tiny">${esc(r._station.id)}</span></td><td>${fmt(r._date)}${atraso}</td><td><div class="reading-pills">${pills || '—'}</div></td><td>${esc(r.texto || '—')}</td></tr>`;
  }).join('') : '<tr><td colspan="4" class="empty-cell">Nenhuma leitura encontrada.</td></tr>';
}

function render() {
  renderStations();
  renderAlerts();
  const readings = filteredReadings();
  renderMetrics(readings);
  renderCharts(readings);
  renderAnalysis(readings);
  renderTable(readings);
  $('updatedAt').textContent = 'Atualizado ' + new Date().toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit', second: '2-digit' });
}
// Vários onSnapshot chegam juntos na abertura: desenha uma vez por quadro.
let pending = false;
function scheduleRender() { if (pending) return; pending = true; requestAnimationFrame(() => { pending = false; render(); }); }

// ---------- configuração da estação (nome e limites) ----------

function openConfig() {
  const s = state.stations.find(x => x.id === state.selected);
  if (!s) return;
  $('configTitle').textContent = s.id;
  $('configName').value = s.nome || '';
  $('configError').textContent = '';
  const keys = [...new Set([...ORDEM.filter(k => k !== 'P'), ...Object.keys(cleanValues(s.ultima)), ...Object.keys(limitsOf(s)),
    ...(state.readings.get(s.id) || []).flatMap(r => Object.keys(r._values))])];
  const lim = limitsOf(s);
  $('limitsBody').innerHTML = keys.map(k => {
    const info = varInfo(k);
    return `<tr data-key="${esc(k)}"><td>${esc(info.nome)} <span class="muted tiny">${esc(k)}${info.unidade ? ' · ' + esc(info.unidade) : ''}</span></td>
      <td><input type="number" step="any" data-lim="min" value="${lim[k]?.min ?? ''}" aria-label="Mínimo de ${esc(info.nome)}"></td>
      <td><input type="number" step="any" data-lim="max" value="${lim[k]?.max ?? ''}" aria-label="Máximo de ${esc(info.nome)}"></td></tr>`;
  }).join('');
  $('cmdError').textContent = '';
  openCommands(s.id);
  $('configDialog').showModal();
  $('configName').focus();
}

// ---------- comandos para a estação ----------

const ESTADOS = { pendente: 'na fila', enviado: 'enviado', entregue: 'entregue', respondido: 'respondido', erro: 'erro' };
let cmdState = { estacao: null, unsub: null, lista: [] };

function openCommands(estacao) {
  closeCommands();
  cmdState = { estacao, unsub: null, lista: state.demo ? (state.demoCmds[estacao] ||= []) : [] };
  renderCommands();
  if (!state.demo) {
    cmdState.unsub = watchCommands(estacao, lista => { cmdState.lista = lista; renderCommands(); },
      err => { console.error(err); $('cmdError').textContent = 'Não foi possível ler os comandos: ' + (err.code === 'permission-denied' ? 'publique o firestore.rules novo.' : err.message); });
  }
}
function closeCommands() { if (cmdState.unsub) cmdState.unsub(); cmdState.unsub = null; }

function renderCommands() {
  const ord = [...cmdState.lista].sort((a, b) => (stamp(b.criadoEm)?.getTime() ?? Infinity) - (stamp(a.criadoEm)?.getTime() ?? Infinity));
  $('cmdList').innerHTML = ord.length ? ord.slice(0, 8).map(c => {
    const quando = stamp(c.respondidoEm || c.entregueEm || c.enviadoEm || c.criadoEm);
    return `<li><div><b>${esc(c.texto)}</b> <span class="muted tiny">${quando ? fmt(quando) : 'agora'}</span>${c.resposta ? `<span class="cmd-resp">${esc(c.resposta)}</span>` : ''}</div><span class="cmd-state ${esc(c.estado)}">${esc(ESTADOS[c.estado] || c.estado)}</span></li>`;
  }).join('') : '<li class="muted">Nenhum comando enviado para esta estação.</li>';
}

async function issueCommand(texto) {
  $('cmdError').textContent = '';
  const estacao = cmdState.estacao;
  if (!estacao) return;
  try {
    if (state.demo) return simulateDemoCommand(estacao, texto);
    await sendCommand(estacao, texto);
  } catch (err) {
    console.error(err);
    $('cmdError').textContent = err.code === 'permission-denied'
      ? 'Sem permissão para mandar comandos. Publique o firestore.rules novo.'
      : 'Não foi possível mandar o comando: ' + (err.message || err);
  }
}

// Modo demonstração: o comando passa pelos estados sozinho, sem rede.
function simulateDemoCommand(estacao, texto) {
  const c = { id: String(Date.now()), estacao, texto, estado: 'pendente', criadoEm: new Date() };
  cmdState.lista.push(c); renderCommands();
  const s = state.stations.find(x => x.id === estacao);
  const resp = texto === 'status' ? 'led=off;intervalo=60;enviadas=42;entregues=42'
    : texto === 'ler' ? Object.entries(cleanValues(s?.ultima)).map(([k, v]) => `${k}=${v}`).join(';')
    : texto.startsWith('intervalo') ? `ok ${texto}` : `ok ${texto}`;
  const passos = [['enviado', 'enviadoEm'], ['entregue', 'entregueEm'], ['respondido', 'respondidoEm']];
  passos.forEach(([estado, campo], i) => setTimeout(() => {
    c.estado = estado; c[campo] = new Date(); if (estado === 'respondido') c.resposta = resp;
    if (cmdState.estacao === estacao) renderCommands();
  }, 900 * (i + 1)));
}

async function submitConfig(e) {
  e.preventDefault();
  const id = state.selected;
  const nome = $('configName').value.trim().slice(0, 40);
  const limites = {};
  for (const tr of $('limitsBody').querySelectorAll('tr')) {
    const k = tr.dataset.key, l = {};
    for (const inp of tr.querySelectorAll('input')) {
      if (inp.value.trim() === '') continue;
      const n = Number(inp.value.replace(',', '.'));
      if (!Number.isFinite(n)) { $('configError').textContent = `Valor inválido em ${varInfo(k).nome}.`; return; }
      l[inp.dataset.lim] = n;
    }
    if (l.min !== undefined && l.max !== undefined && l.min >= l.max) { $('configError').textContent = `${varInfo(k).nome}: o mínimo precisa ser menor que o máximo.`; return; }
    if (Object.keys(l).length) limites[k] = l;
  }
  const btn = $('configSave'); btn.disabled = true;
  try {
    if (state.demo) {
      const s = state.stations.find(x => x.id === id);
      if (nome) s.nome = nome; else delete s.nome;
      s.limites = limites;
      render();
    } else {
      await saveStationConfig(id, { nome, limites }); // a lista se atualiza sozinha pelo onSnapshot
    }
    $('configDialog').close();
  } catch (err) {
    console.error(err);
    $('configError').textContent = err.code === 'permission-denied'
      ? 'Sem permissão para salvar. Publique o firestore.rules novo (ele libera nome e limites para administradores).'
      : 'Não foi possível salvar: ' + (err.message || err);
  } finally { btn.disabled = false; }
}

// ---------- dados ----------

function demoData() {
  const now = Date.now();
  const stations = [
    { id: '000000E6', nome: 'Estação ambiental 01', vistoEm: new Date(now - 30e3), limites: { T: { min: 10, max: 35 }, bat: { min: 20 } } },
    { id: '000000E7', nome: 'Estação ambiental 02', vistoEm: new Date(now - 7 * 60e3), limites: { T: { max: 26 } } },
    { id: '000000E8', nome: 'Estação externa', vistoEm: new Date(now - 48 * 60e3) },
  ];
  const map = new Map();
  stations.forEach((s, n) => {
    const arr = [];
    const silent = n === 1 ? [now - 10 * 3600e3, now - 7 * 3600e3] : null; // trecho calado, para ver a quebra
    const end = now - (n === 2 ? 48 * 60e3 : n === 1 ? 7 * 60e3 : 30e3);
    for (let t = now - 30 * 86400e3; t <= end; t += 20 * 60e3) {
      if (silent && t > silent[0] && t < silent[1]) continue;
      const h = t / 3600e3;
      const T = 22 + n * 1.6 + Math.sin(h / 24 * 2 * Math.PI) * 3.2 + Math.sin(h / 5) * 0.4;
      const U = 64 - n * 4 - Math.sin(h / 24 * 2 * Math.PI) * 7;
      const bat = Math.max(5, 100 - ((now - t) / 86400e3) * 0.3 - n * 8);
      const v = { T: +T.toFixed(1), U: +U.toFixed(1), bat: Math.round(bat) };
      arr.push({ id: `${s.id}-${t}`, recebidoEm: new Date(t), texto: `T=${v.T};U=${v.U};bat=${v.bat}`, valores: v });
    }
    // uma leitura que ficou 10 min na fila da estação (_idade), para mostrar a hora da medição
    if (n === 0) arr.push({ id: `${s.id}-fila`, recebidoEm: new Date(end), texto: 'T=23.9;U=60.2;bat=91;_idade=600', valores: { T: 23.9, U: 60.2, bat: 91, _idade: 600 } });
    const last = arr.at(-1);
    s.ultima = { ...last.valores }; s.ultimaEm = last.recebidoEm;
    map.set(s.id, arr.reverse().map(enrich));
  });
  stations[1].ultima.T = 27.4; // passa do limite para mostrar o alerta
  return { stations, map };
}

function startDemo() {
  const d = demoData();
  state.stations = d.stations; state.readings = d.map;
  $('demoBadge').hidden = false; $('demoNotice').hidden = false;
  showApp(); setConnection(true, 'Modo demonstração'); render();
}

function stopSubscriptions() { for (const u of state.unsub.values()) u(); state.unsub.clear(); }

function subscribeReadings(id) {
  const since = new Date(cutoff());
  return watchReadings(id, since, rows => { state.readings.set(id, rows.map(enrich)); scheduleRender(); },
    err => console.error('Falha ao acompanhar leituras de', id, err));
}
function resubscribeReadings() {
  for (const [id, u] of state.unsub) if (id !== '_stations') { u(); state.unsub.delete(id); }
  state.readings.clear();
  for (const s of state.stations) state.unsub.set(s.id, subscribeReadings(s.id));
  scheduleRender();
}

function subscribeToData() {
  stopSubscriptions(); state.readings.clear();
  state.unsub.set('_stations', watchStations(stations => {
    state.stations = stations.sort((a, b) => a.id.localeCompare(b.id));
    const ids = new Set(stations.map(s => s.id));
    for (const [id, u] of state.unsub) if (id !== '_stations' && !ids.has(id)) { u(); state.unsub.delete(id); state.readings.delete(id); }
    for (const s of stations) if (!state.unsub.has(s.id)) state.unsub.set(s.id, subscribeReadings(s.id));
    if (state.selected !== 'all' && !ids.has(state.selected)) state.selected = 'all';
    scheduleRender(); setConnection(true, 'Conectado');
  }, err => { console.error(err); setConnection(false, 'Falha na conexão'); }));
}

// ---------- eventos ----------

$('loginForm').addEventListener('submit', async e => {
  e.preventDefault(); $('loginError').textContent = '';
  try { await login($('email').value.trim(), $('password').value); }
  catch (err) { $('loginError').textContent = err.code === 'auth/invalid-credential' ? 'E-mail ou senha incorretos.' : err.message; }
});
$('logoutBtn').addEventListener('click', () => logout().catch(console.error));
$('periodSelect').addEventListener('change', e => { state.period = e.target.value; if (state.demo) render(); else resubscribeReadings(); });
$('stationSelect').addEventListener('change', e => selectStation(e.target.value));
$('tableSearch').addEventListener('input', e => { state.search = e.target.value; renderTable(filteredReadings()); });
$('themeBtn').addEventListener('click', () => document.body.classList.toggle('light'));
$('configBtn').addEventListener('click', openConfig);
$('csvBtn').addEventListener('click', exportCsv);
$('configForm').addEventListener('submit', submitConfig);
$('configCancel').addEventListener('click', () => $('configDialog').close());
$('configClose').addEventListener('click', () => $('configDialog').close());
$('configDialog').addEventListener('close', closeCommands);
document.querySelectorAll('[data-cmd]').forEach(b => b.addEventListener('click', () => issueCommand(b.dataset.cmd)));
$('cmdIntervalBtn').addEventListener('click', () => {
  const n = Number($('cmdInterval').value);
  if (!Number.isInteger(n) || n < 10 || n > 86400) { $('cmdError').textContent = 'O intervalo vai de 10 a 86400 segundos.'; return; }
  issueCommand(`intervalo ${n}`);
});
$('cmdZerarBtn').addEventListener('click', () => {
  if (confirm('Zerar a contagem de cliques do botão desta estação?')) issueCommand('zerar');
});
$('cmdDisplayBtn').addEventListener('click', () => {
  const n = Number($('cmdDisplay').value);
  if (!Number.isInteger(n) || n < 0 || n > 9) { $('cmdError').textContent = 'O display mostra de 0 a 9.'; return; }
  issueCommand(`display ${n}`);
});
// "sem sinal" depende do relógio: redesenha a cada minuto mesmo sem leitura nova
setInterval(() => { if (!$('appView').hidden) scheduleRender(); }, 60e3);

if (state.demo) startDemo();
else if (!isFirebaseConfigured) { showLogin(); $('loginError').textContent = 'Configure as credenciais Firebase em config.js ou abra ?demo para visualizar a demonstração.'; }
else authState(async user => {
  if (!user) { stopSubscriptions(); showLogin(); return; }
  $('loginError').textContent = 'Entrando...';
  try {
    // Banco inexistente faz o Firestore tentar para sempre: desiste em 15 s com uma mensagem.
    const tempo = new Promise((_, falha) => setTimeout(() => falha(Object.assign(new Error('O Firestore não respondeu em 15 s'), { code: 'timeout' })), 15000));
    if (!await Promise.race([isAuthorized(user.uid), tempo])) {
      await logout();
      $('loginError').textContent = `Esta conta não está autorizada (falta o documento admins/${user.uid}).`;
      return;
    }
    $('loginError').textContent = '';
    state.user = user; showApp(); subscribeToData();
  } catch (err) {
    console.error(err);
    const msg = `${err?.code || ''} ${err?.message || err}`;
    $('loginError').textContent = /does not exist|not-found|timeout|offline/i.test(msg)
      ? 'O banco do Firestore não foi encontrado. Confira firestoreDatabaseId em config.js (no rede-lora-443a9 é "(default)").'
      : /permission/i.test(msg)
        ? 'Sem permissão para ler /admins: publique o firestore.rules.'
        : 'Não foi possível validar sua autorização: ' + msg;
    await logout().catch(() => {});
    showLogin();
  }
});
