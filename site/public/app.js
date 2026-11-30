// Painel das estações: login, lista de estações, valores atuais e gráficos em tempo real.
import { abrir, modoDemo } from './dados.js';
import { desenhar, formatarNumero } from './grafico.js';

const VARIAVEIS = {
  T: { nome: 'Temperatura', unidade: '°C', decimais: 1, slot: 2 },
  U: { nome: 'Umidade', unidade: '%', decimais: 1, slot: 1 },
  bat: { nome: 'Bateria', unidade: '%', decimais: 0, slot: 3 },
  P: { nome: 'Pressão', unidade: 'hPa', decimais: 1, slot: 7 },
};
const ORDEM_CONHECIDAS = ['T', 'U', 'P', 'bat'];
const SLOTS_LIVRES = [4, 5, 6, 8];
const FAIXAS = [
  { rotulo: '6 h', horas: 6 },
  { rotulo: '24 h', horas: 24 },
  { rotulo: '7 dias', horas: 24 * 7 },
  { rotulo: '30 dias', horas: 24 * 30 },
];
const SEM_SINAL_MS = 30 * 60000;

// Redesenha um gráfico quando a largura do cartão muda (rotação da tela, janela, barra de rolagem).
const redesenhar = new Map();
const larguras = new Map();
const observador = new ResizeObserver((entradas) => {
  for (const e of entradas) {
    const a = e.target;
    if (!redesenhar.has(a) || Math.abs(a.clientWidth - larguras.get(a)) < 2) continue;
    larguras.set(a, a.clientWidth);
    redesenhar.get(a)();
  }
});

const slotsExtras = new Map();
function infoVariavel(chave) {
  if (VARIAVEIS[chave]) return VARIAVEIS[chave];
  if (!slotsExtras.has(chave)) {
    slotsExtras.set(chave, { nome: chave, unidade: '', decimais: 1, slot: SLOTS_LIVRES[slotsExtras.size % SLOTS_LIVRES.length] });
  }
  return slotsExtras.get(chave);
}
const corDe = (info) => `var(--s${info.slot})`;

// ---------- utilidades ----------
function h(tag, props = {}, ...filhos) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (k === 'class') e.className = v;
    else if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
    else if (v === true) e.setAttribute(k, '');
    else if (v !== false && v != null) e.setAttribute(k, v);
  }
  for (const f of filhos.flat()) if (f != null && f !== false) e.append(f);
  return e;
}
const $ = (id) => document.getElementById(id);

function haQuanto(data, agora = Date.now()) {
  if (!data) return 'sem registro';
  const s = Math.max(0, (agora - data.getTime()) / 1000);
  if (s < 60) return 'agora';
  if (s < 3600) return `há ${Math.floor(s / 60)} min`;
  if (s < 86400) return `há ${Math.floor(s / 3600)} h`;
  return `há ${Math.floor(s / 86400)} d`;
}

function valoresEmTexto(ultima) {
  const chaves = ORDEM_CONHECIDAS.filter((k) => k in ultima).concat(Object.keys(ultima).filter((k) => !ORDEM_CONHECIDAS.includes(k)).sort());
  return chaves.map((k) => {
    const i = infoVariavel(k);
    return `${k} ${formatarNumero(ultima[k], i.decimais)}${i.unidade ? ' ' + i.unidade : ''}`;
  }).join(' · ');
}

function chavesDe(pontos, ultima) {
  const todas = new Set(Object.keys(ultima || {}));
  for (const p of pontos) for (const k of Object.keys(p.valores)) todas.add(k);
  return ORDEM_CONHECIDAS.filter((k) => todas.has(k)).concat([...todas].filter((k) => !ORDEM_CONHECIDAS.includes(k)).sort());
}

// ---------- estado ----------
const estado = {
  estacoes: [],
  selecionada: null,
  horas: 24,
  tabela: false,
  pontos: [],
  carregando: false,
  erro: '',
};
let dados, pararEstacoes = () => {}, pararLeituras = () => {};

// ---------- telas ----------
function mostrarTela(nome) {
  $('carregando').hidden = true;
  $('tela-entrar').hidden = nome !== 'entrar';
  $('tela-painel').hidden = nome !== 'painel';
}

function mensagemDeErro(e) {
  const c = e?.code || '';
  if (c.includes('permission-denied')) return 'Esta conta não tem permissão para ver os dados. Peça acesso ao responsável pelo projeto.';
  if (c.includes('invalid-credential') || c.includes('wrong-password') || c.includes('user-not-found') || c.includes('invalid-email')) return 'E-mail ou senha incorretos.';
  if (c.includes('too-many-requests')) return 'Muitas tentativas. Espere alguns minutos e tente de novo.';
  if (c.includes('network')) return 'Sem conexão com a internet.';
  return 'Não foi possível concluir. Tente de novo.';
}

// ---------- lista de estações ----------
function renderLista() {
  const lista = $('estacoes');
  lista.replaceChildren();
  if (estado.erro) {
    lista.append(h('p', { class: 'vazio' }, estado.erro));
    return;
  }
  if (!estado.estacoes.length) {
    lista.append(h('p', { class: 'vazio' }, 'Nenhuma estação enviou leituras ainda.'));
    return;
  }
  const agora = Date.now();
  for (const e of estado.estacoes) {
    const ativa = e.vistoEm && agora - e.vistoEm.getTime() < SEM_SINAL_MS;
    lista.append(h('button', {
      class: 'cartao-estacao',
      type: 'button',
      'aria-current': e.id === estado.selecionada ? 'true' : 'false',
      onclick: () => selecionar(e.id),
    },
    h('span', { class: 'linha' }, h('span', { class: 'nome' }, e.nome || e.id), h('span', { class: `estado ${ativa ? 'ativa' : 'parada'}` }, ativa ? 'ativa' : 'sem sinal')),
    h('span', { class: 'resumo' }, valoresEmTexto(e.ultima) || 'sem leituras'),
    h('span', { class: 'visto' }, `visto ${haQuanto(e.vistoEm, agora)}`)));
  }
}

function ordenar(estacoes) {
  return [...estacoes].sort((a, b) => (b.vistoEm?.getTime() ?? 0) - (a.vistoEm?.getTime() ?? 0));
}

// ---------- detalhe ----------
function selecionar(id) {
  if (estado.selecionada === id) return;
  estado.selecionada = id;
  estado.pontos = [];
  assinarLeituras();
  renderLista();
  renderDetalhe();
}

function assinarLeituras() {
  pararLeituras();
  pararLeituras = () => {};
  if (!estado.selecionada) return;
  estado.carregando = true;
  const desde = new Date(Date.now() - estado.horas * 3600000);
  const alvo = estado.selecionada;
  pararLeituras = dados.ouvirLeituras(alvo, desde, (pontos) => {
    if (alvo !== estado.selecionada) return;
    estado.pontos = pontos;
    estado.carregando = false;
    estado.erro = '';
    atualizarDados();
  }, (e) => {
    estado.carregando = false;
    estado.erro = mensagemDeErro(e);
    renderLista();
    atualizarDados();
  });
}

function renderDetalhe() {
  const caixa = $('detalhe');
  caixa.replaceChildren();
  const est = estado.estacoes.find((e) => e.id === estado.selecionada);
  if (!est) {
    caixa.append(h('p', { class: 'vazio' }, estado.estacoes.length ? 'Escolha uma estação.' : ''));
    return;
  }
  caixa.append(
    h('div', { class: 'cabeca' },
      h('div', {}, h('h2', {}, est.nome || est.id), h('div', { class: 'sub' }, `ID ${est.id}`)),
    ),
    h('div', { class: 'filtros', role: 'group', 'aria-label': 'Período' },
      FAIXAS.map((f) => h('button', {
        type: 'button',
        'aria-pressed': String(f.horas === estado.horas),
        onclick: () => { estado.horas = f.horas; estado.pontos = []; assinarLeituras(); renderDetalhe(); },
      }, f.rotulo)),
      h('span', { class: 'espaco' }),
      h('button', { type: 'button', 'aria-pressed': String(estado.tabela), onclick: () => { estado.tabela = !estado.tabela; renderDetalhe(); } }, 'Tabela')),
    h('div', { class: 'valores', id: 'valores' }),
    h('div', { class: 'graficos', id: 'graficos', hidden: estado.tabela }),
    h('div', { class: 'tabela-caixa', id: 'tabela', hidden: !estado.tabela }),
    h('p', { class: 'nota' }, 'O horário é o da chegada ao receptor: leituras que a rede entregou com atraso aparecem na hora em que chegaram.'),
  );
  atualizarDados();
}

function atualizarDados() {
  const est = estado.estacoes.find((e) => e.id === estado.selecionada);
  if (!est || !$('valores')) return;
  const agora = Date.now();
  const de = agora - estado.horas * 3600000;
  const pontos = estado.pontos.filter((p) => p.t >= de);
  const chaves = chavesDe(pontos, est.ultima);

  // valores atuais
  const ultimo = estado.pontos.at(-1);
  const atuais = ultimo ? ultimo.valores : est.ultima;
  const quando = ultimo ? new Date(ultimo.t) : est.ultimaEm;
  const vals = $('valores');
  vals.replaceChildren();
  const todas = chavesDe(estado.pontos, est.ultima);
  for (const k of todas) {
    if (!(k in atuais) && !(k in est.ultima)) continue;
    const v = k in atuais ? atuais[k] : est.ultima[k];
    const i = infoVariavel(k);
    vals.append(h('div', { class: 'valor' },
      h('div', { class: 'rotulo' }, h('span', { class: 'chave', style: `background:${corDe(i)}` }), i.nome),
      h('div', { class: 'numero' }, formatarNumero(v, i.decimais), i.unidade ? h('small', {}, i.unidade) : null),
      h('div', { class: 'quando' }, haQuanto(quando, agora))));
  }
  if (!todas.length) vals.append(h('p', { class: 'vazio legenda-vazia' }, estado.erro || 'Esta estação ainda não enviou leituras.'));

  // gráficos
  const gr = $('graficos');
  gr.replaceChildren();
  observador.disconnect();
  redesenhar.clear();
  larguras.clear();
  const desenhos = [];
  // primeiro a grade inteira, depois os desenhos: a largura só é conhecida com todos os cartões no lugar
  for (const k of chaves) {
    const i = infoVariavel(k);
    const area = h('div', { class: 'area' });
    gr.append(h('div', { class: `grafico${estado.carregando ? ' carregando' : ''}` },
      h('h3', {}, h('span', { class: 'chave', style: `background:${corDe(i)}` }), `${i.nome}${i.unidade ? ` (${i.unidade})` : ''}`), area));
    desenhos.push(() => desenhar(area, pontos.filter((p) => k in p.valores).map((p) => ({ t: p.t, v: p.valores[k] })), de, agora, {
      nome: i.nome, unidade: i.unidade, decimais: i.decimais, cor: corDe(i),
    }));
    redesenhar.set(area, desenhos.at(-1));
    larguras.set(area, 0);
  }
  for (const d of desenhos) d();
  for (const a of redesenhar.keys()) { larguras.set(a, a.clientWidth); observador.observe(a); }

  // tabela
  const tab = $('tabela');
  tab.replaceChildren();
  const fmt = new Intl.DateTimeFormat('pt-BR', { day: '2-digit', month: '2-digit', year: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit' });
  tab.append(h('table', {},
    h('thead', {}, h('tr', {}, h('th', {}, 'Chegada'), chaves.map((k) => h('th', {}, `${infoVariavel(k).nome}${infoVariavel(k).unidade ? ` (${infoVariavel(k).unidade})` : ''}`)))),
    h('tbody', {}, pontos.slice(-200).reverse().map((p) => h('tr', {}, h('td', {}, fmt.format(p.t)),
      chaves.map((k) => h('td', {}, k in p.valores ? formatarNumero(p.valores[k], infoVariavel(k).decimais) : '–')))))));
}

// ---------- início ----------
async function iniciar() {
  $('aviso-demo').hidden = !modoDemo;
  try {
    dados = await abrir();
  } catch (e) {
    $('carregando').textContent = 'Não foi possível carregar o painel. Verifique a conexão e recarregue a página.';
    return;
  }

  $('form-entrar').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    $('erro-entrar').textContent = '';
    $('botao-entrar').disabled = true;
    try {
      await dados.entrar($('email').value.trim(), $('senha').value);
    } catch (e) {
      $('erro-entrar').textContent = mensagemDeErro(e);
    } finally {
      $('botao-entrar').disabled = false;
    }
  });
  $('botao-sair').addEventListener('click', () => dados.sair());

  dados.aoMudarUsuario((usuario) => {
    pararEstacoes();
    pararLeituras();
    pararEstacoes = pararLeituras = () => {};
    estado.estacoes = [];
    estado.selecionada = null;
    estado.pontos = [];
    estado.erro = '';
    if (!usuario) {
      $('senha').value = '';
      mostrarTela('entrar');
      return;
    }
    $('quem').textContent = usuario.email || '';
    mostrarTela('painel');
    renderLista();
    renderDetalhe();
    pararEstacoes = dados.ouvirEstacoes((lista) => {
      estado.estacoes = ordenar(lista);
      estado.erro = '';
      if (!estado.estacoes.some((e) => e.id === estado.selecionada)) {
        estado.selecionada = estado.estacoes[0]?.id ?? null;
        estado.pontos = [];
        assinarLeituras();
        renderLista();
        renderDetalhe();
      } else {
        renderLista();
        const est = estado.estacoes.find((e) => e.id === estado.selecionada);
        if (est) atualizarDados();
      }
    }, (e) => {
      estado.erro = mensagemDeErro(e);
      renderLista();
    });
  });

  // o tempo passa: "há 5 min" e a janela dos gráficos andam sozinhos
  setInterval(() => { if (!$('tela-painel').hidden) { renderLista(); atualizarDados(); } }, 60000);
}

iniciar();
