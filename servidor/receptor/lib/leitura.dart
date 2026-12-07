// Leitura de estação: texto "chave=número" separado por ";", por exemplo
// "T=23.5;U=61.0;bat=87". Qualquer outro texto é uma mensagem comum.
//
// Chaves que começam com "_" são de controle e não viram gráfico no site:
//   _idade=<s>  há quantos segundos a leitura foi feita (vira `medidoEm`)
//   _seq=<n>    número de sequência da leitura

final _parte = RegExp(r'^([A-Za-z_][A-Za-z0-9_]{0,15})\s*=\s*(-?\d+(?:\.\d+)?)$');

class Leitura {
  Leitura(this.texto, this.valores, this.controle);

  final String texto;

  /// Grandezas medidas (T, U, bat...). int quando o texto não tem ponto decimal.
  final Map<String, num> valores;

  /// Chaves de controle (_idade, _seq...).
  final Map<String, num> controle;

  /// Hora em que a leitura foi feita, se a estação mandou `_idade`; senão null.
  DateTime? medidoEm(DateTime recebidoEm) {
    final idade = controle['_idade'];
    if (idade == null || idade < 0 || idade > 30 * 86400) return null;
    return recebidoEm.subtract(Duration(milliseconds: (idade * 1000).round()));
  }

  /// null se o texto não for uma leitura.
  static Leitura? ler(String texto) {
    final t = texto.trim();
    if (t.isEmpty) return null;
    final valores = <String, num>{}, controle = <String, num>{};
    final partes = t.split(';').map((p) => p.trim()).toList();
    if (partes.isNotEmpty && partes.last.isEmpty) partes.removeLast(); // aceita ";" no fim
    if (partes.isEmpty) return null;
    for (final p in partes) {
      final m = _parte.firstMatch(p);
      if (m == null) return null;
      final chave = m.group(1)!, numero = m.group(2)!;
      final num v = numero.contains('.') ? double.parse(numero) : (int.tryParse(numero) ?? double.parse(numero));
      (chave.startsWith('_') ? controle : valores)[chave] = v;
    }
    if (valores.isEmpty) return null; // só controle não é leitura
    return Leitura(t, valores, controle);
  }
}
