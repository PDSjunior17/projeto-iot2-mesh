// Estatística simples das leituras de um período: a mesma conta do site
// (site/public/analise.js), para o app e o site mostrarem os mesmos números.
import 'dart:math' as math;

import 'firebase_rest.dart';

class Estatistica {
  Estatistica({
    required this.n,
    required this.minimo,
    required this.maximo,
    required this.media,
    required this.desvio,
    required this.tendenciaPorHora,
    required this.minimoEm,
    required this.maximoEm,
  });
  final int n;
  final double minimo, maximo, media, desvio;

  /// Inclinação da reta de mínimos quadrados, em unidades por hora.
  final double tendenciaPorHora;
  final DateTime minimoEm, maximoEm;

  /// "subindo", "caindo" ou "estável" (variação na hora menor que 5 % da faixa ou de 1 unidade).
  String get tendencia {
    final limiar = math.max(1.0, 0.05 * (maximo - minimo));
    if (tendenciaPorHora > limiar) return 'subindo';
    if (tendenciaPorHora < -limiar) return 'caindo';
    return 'estável';
  }
}

/// Estatística da variável [chave] nas [leituras] (qualquer ordem). Null se não houver pontos.
Estatistica? estatistica(List<Leitura> leituras, String chave) {
  final pts = [
    for (final l in leituras)
      if (l.valores[chave] != null) (l.em, l.valores[chave]!)
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  if (pts.isEmpty) return null;
  var minI = 0, maxI = 0;
  var soma = 0.0;
  for (var i = 0; i < pts.length; i++) {
    soma += pts[i].$2;
    if (pts[i].$2 < pts[minI].$2) minI = i;
    if (pts[i].$2 > pts[maxI].$2) maxI = i;
  }
  final media = soma / pts.length;
  var quad = 0.0;
  for (final p in pts) {
    quad += (p.$2 - media) * (p.$2 - media);
  }
  final desvio = pts.length > 1 ? math.sqrt(quad / (pts.length - 1)) : 0.0;

  // Regressão linear valor x tempo (horas desde o primeiro ponto).
  var inclinacao = 0.0;
  if (pts.length > 1) {
    final t0 = pts.first.$1;
    final xs = [for (final p in pts) p.$1.difference(t0).inMilliseconds / 3.6e6];
    final mx = xs.reduce((a, b) => a + b) / xs.length;
    var sxy = 0.0, sxx = 0.0;
    for (var i = 0; i < pts.length; i++) {
      sxy += (xs[i] - mx) * (pts[i].$2 - media);
      sxx += (xs[i] - mx) * (xs[i] - mx);
    }
    if (sxx > 0) inclinacao = sxy / sxx;
  }
  return Estatistica(
    n: pts.length,
    minimo: pts[minI].$2,
    maximo: pts[maxI].$2,
    media: media,
    desvio: desvio,
    tendenciaPorHora: inclinacao,
    minimoEm: pts[minI].$1,
    maximoEm: pts[maxI].$1,
  );
}
