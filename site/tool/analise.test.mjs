// Testes da análise de dados do site:  node --test site/tool/analise.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { estatistica, perfilPorHora, tempoForaDoLimite, correlacao, descreverCorrelacao, paraCsv } from '../public/analise.js';

const t0 = new Date(2026, 11, 13, 10, 0, 0);
const em = min => new Date(t0.getTime() + min * 60e3);
const p = (min, value) => ({ date: em(min), value });

test('estatística descritiva', () => {
  const s = estatistica([p(20, 30), p(0, 10), p(10, 20)]);
  assert.equal(s.n, 3);
  assert.equal(s.minimo, 10);
  assert.equal(s.maximo, 30);
  assert.equal(s.media, 20);
  assert.equal(s.mediana, 20);
  assert.ok(Math.abs(s.desvio - 10) < 1e-9);
  assert.equal(s.ultimo, 30);
  assert.deepEqual(s.maximoEm, em(20));
});

test('tendência em unidades por hora', () => {
  const s = estatistica([p(0, 10), p(10, 20), p(20, 30)]);
  assert.ok(Math.abs(s.porHora - 60) < 1e-9);
  assert.equal(s.tendencia, 'subindo');
  assert.equal(estatistica([p(0, 30), p(30, 0)]).tendencia, 'caindo');
  assert.equal(estatistica([p(0, 5), p(5, 5)]).tendencia, 'estável');
  assert.equal(estatistica([]), null);
});

test('z do último valor (anomalia)', () => {
  const s = estatistica([p(0, 10), p(1, 10), p(2, 10), p(3, 10), p(4, 50)]);
  assert.ok(s.z > 1.7);
});

test('perfil por hora: pico e vale', () => {
  const r = perfilPorHora([p(0, 10), p(30, 20), p(60, 80), p(120, 5)]);
  assert.equal(r.pico, 11);
  assert.equal(r.vale, 12);
  assert.equal(r.medias[10], 15);
  assert.equal(r.contagem[10], 2);
  assert.equal(r.medias[3], null);
});

test('tempo fora do limite e eventos', () => {
  // 0–10 min dentro, 10–20 fora, 20–30 dentro, 30–40 fora; última leitura não conta duração
  const pts = [p(0, 5), p(10, 50), p(20, 5), p(30, 60), p(40, 5)];
  const r = tempoForaDoLimite(pts, { max: 40 });
  assert.equal(r.fracao, 0.5);
  assert.equal(r.eventos, 2);
  assert.equal(tempoForaDoLimite(pts, {}), null);
  // buraco de 2 h conta só 15 min
  const b = tempoForaDoLimite([p(0, 50), p(120, 5), p(135, 5)], { max: 40 });
  assert.equal(b.fracao, 0.5);
});

test('correlação de Pearson', () => {
  assert.ok(Math.abs(correlacao([[1, 2], [2, 4], [3, 6]]) - 1) < 1e-12);
  assert.ok(Math.abs(correlacao([[1, 6], [2, 4], [3, 2]]) + 1) < 1e-12);
  assert.equal(correlacao([[1, 2], [2, 3]]), null);
  assert.equal(correlacao([[1, 5], [2, 5], [3, 5]]), null);
  assert.equal(descreverCorrelacao(0.85), 'forte positiva');
  assert.equal(descreverCorrelacao(-0.5), 'moderada negativa');
  assert.equal(descreverCorrelacao(0.05), 'sem relação aparente');
});

test('CSV com ; e vírgula decimal', () => {
  const csv = paraCsv([{ a: 1.5, b: 'x;y', c: new Date(Date.UTC(2026, 11, 13)) }, { a: null, b: 'ok' }], ['a', 'b', 'c']);
  assert.equal(csv, 'a;b;c\r\n1,5;"x;y";2026-12-13T00:00:00.000Z\r\n;ok;\r\n');
});
