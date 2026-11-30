// Decide quem fala e quando, sem chamar o modelo nem a rede (assim dá para testar).
//   - pessoa real postou: um agente responde em poucos segundos, e às vezes um segundo reage;
//   - agente falou: outro pode responder, mas a conversa entre agentes esfria depois de alguns turnos;
//   - silêncio: de vez em quando alguém puxa um assunto novo.
import 'dart:math';

import 'feed.dart';
import 'personas.dart';

enum Modo { pessoa, conversa, espontaneo }

class Decisao {
  Decisao(this.persona, this.modo, this.alvo);
  final Persona persona;
  final Modo modo;

  /// A linha a que o agente responde (null no modo espontâneo).
  final Linha? alvo;
}

class Diretor {
  Diretor({
    required this.historico,
    List<Persona>? agentes,
    Random? aleatorio,
    this.intervaloMedio = const Duration(seconds: 75),
    this.intervaloMinimo = const Duration(seconds: 12),
    this.maxTurnosEntreAgentes = 4,
  })  : agentes = agentes ?? personas,
        _r = aleatorio ?? Random();

  final Historico historico;
  final List<Persona> agentes;
  final Random _r;
  final Duration intervaloMedio, intervaloMinimo;
  final int maxTurnosEntreAgentes;

  DateTime? _ultimaFala;
  int? _ultimoAutor;
  DateTime? _proximoEspontaneo;
  int _turnosSeguidos = 0; // falas de agentes desde a última fala de uma pessoa
  int _desdeUltimaMidia = 99;

  /// Quando cada linha deve ser respondida e quantas respostas já teve.
  final _pronta = <String, DateTime>{};
  final _respostas = <String, int>{};
  final _decididaConversa = <String, bool>{};

  Duration _entre(int minS, int maxS) => Duration(milliseconds: (minS + _r.nextDouble() * (maxS - minS)) * 1000 ~/ 1);

  Persona _escolher({Linha? alvo, Set<int> evitar = const {}}) {
    final candidatos = [for (final p in agentes) if (!evitar.contains(p.id) && p.id != alvo?.autor) p];
    if (candidatos.isEmpty) return agentes[_r.nextInt(agentes.length)];
    // Quem foi citado pelo nome tem preferência.
    if (alvo != null) {
      final citados = [for (final p in candidatos) if (alvo.texto.toLowerCase().contains(p.nome.split(' ').first.toLowerCase())) p];
      if (citados.isNotEmpty) return citados[_r.nextInt(citados.length)];
    }
    // Quem falou menos recentemente.
    final recentes = historico.recentes(8).map((l) => l.autor).toList();
    candidatos.sort((a, b) => recentes.where((x) => x == a.id).length.compareTo(recentes.where((x) => x == b.id).length));
    final melhores = candidatos.where((p) => recentes.where((x) => x == p.id).length == recentes.where((x) => x == candidatos.first.id).length).toList();
    return melhores[_r.nextInt(melhores.length)];
  }

  /// O que fazer agora? null = ainda não é hora.
  Decisao? decidir(DateTime agora) {
    if (_ultimaFala != null && agora.difference(_ultimaFala!) < intervaloMinimo) return null;
    _proximoEspontaneo ??= agora.add(_entre(10, 25)); // o primeiro post sai logo depois de ligar

    // 1. Pessoas reais: a mais recente que ainda não teve resposta (ou teve só uma).
    final pessoas = historico.linhas.where((l) => l.humano).toList();
    if (pessoas.isNotEmpty) {
      final l = pessoas.last;
      final n = _respostas[l.chave] ?? 0;
      if (l.aguardandoMidia && agora.difference(l.quando) < const Duration(seconds: 40)) return null;
      if (n < 2 && !l.aguardandoMidia) {
        final pronta = _pronta.putIfAbsent(l.chave, () => agora.add(_entre(6, 14)));
        final ate = n == 0 ? pronta : pronta.add(_entre(15, 40));
        if (!agora.isBefore(ate) && (n == 0 || _r.nextDouble() < 0.7)) {
          final evitar = {?_ultimoAutor};
          return Decisao(_escolher(alvo: l, evitar: n == 0 ? const {} : evitar), Modo.pessoa, l);
        }
        if (n == 1 && !agora.isBefore(ate)) _respostas[l.chave] = 2; // desistiu da segunda resposta
        if (n == 0) return null; // ainda esperando o prazo da primeira
      }
    }

    // 2. Um agente responde a outro (a conversa esfria depois de alguns turnos).
    final ultima = historico.linhas.isEmpty ? null : historico.linhas.last;
    if (ultima != null && !ultima.humano && _turnosSeguidos < maxTurnosEntreAgentes && ultima.texto.isNotEmpty) {
      final quer = _decididaConversa.putIfAbsent(ultima.chave, () => _r.nextDouble() < 0.65);
      final espera = _pronta.putIfAbsent(ultima.chave, () => ultima.quando.add(_entre(15, 45)));
      if (quer && !agora.isBefore(espera)) {
        return Decisao(_escolher(alvo: ultima, evitar: {ultima.autor}), Modo.conversa, ultima);
      }
    }

    // 3. Silêncio: puxa assunto.
    if (!agora.isBefore(_proximoEspontaneo!)) {
      return Decisao(_escolher(evitar: {?_ultimoAutor}), Modo.espontaneo, null);
    }
    return null;
  }

  /// Registra que a fala saiu (ou que o agente preferiu calar: [falou] false).
  void feito(Decisao d, DateTime agora, {required bool falou, bool comMidia = false}) {
    _ultimaFala = agora;
    if (falou) {
      _ultimoAutor = d.persona.id;
      _turnosSeguidos = d.modo == Modo.pessoa ? 1 : _turnosSeguidos + 1;
      _desdeUltimaMidia = comMidia ? 0 : _desdeUltimaMidia + 1;
    }
    if (d.alvo != null) {
      _respostas[d.alvo!.chave] = (_respostas[d.alvo!.chave] ?? 0) + 1;
      _decididaConversa[d.alvo!.chave] = false;
    }
    if (d.modo == Modo.espontaneo || !falou) {
      _turnosSeguidos = d.modo == Modo.espontaneo && falou ? 1 : _turnosSeguidos;
    }
    _proximoEspontaneo = agora.add(Duration(milliseconds: (intervaloMedio.inMilliseconds * (0.6 + _r.nextDouble() * 0.8)).round()));
  }

  /// Só de vez em quando uma fala leva foto ou vídeo.
  bool permitirMidia() => _desdeUltimaMidia >= 5 && _r.nextDouble() < 0.4;

  /// Texto da situação para o modelo.
  String situacao(Decisao d) {
    final a = d.alvo;
    switch (d.modo) {
      case Modo.pessoa:
        final ja = (_respostas[a!.chave] ?? 0) > 0;
        return ja
            ? '${a.nome} (pessoa real) postou há pouco: «${a.texto}». Outras pessoas já responderam (veja a linha do tempo). '
                'Continue a conversa de um jeito diferente, sem repetir o que já foi dito.'
            : '${a.nome} (pessoa real) acabou de postar: «${a.texto}». Responda a ${a.nome.split(' ').first} diretamente, com a sua personalidade.';
      case Modo.conversa:
        return 'Reaja ao post de ${a!.nome}: «${a.texto}». Responda a ${a.nome.split(' ').first}, concorde, discorde, brinque ou pergunte algo, e traga algo novo.';
      case Modo.espontaneo:
        return 'Faz um tempo que ninguém fala. Poste algo seu, espontâneo, sobre o seu dia no campus (aula, comida, clima, laboratório, a própria rede LoRa...). '
            'Mude de assunto em relação ao que já foi dito.';
    }
  }
}
