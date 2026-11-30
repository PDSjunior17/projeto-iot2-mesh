// Os agentes falam com a rede como se fossem um nó de internet: publicam e
// leem os pacotes em redelora/<rede>/p (conteúdo = id do nó (4) + pacote).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:rede_lora/src/arquivo.dart';
import 'package:rede_lora/src/compressao.dart';
import 'package:rede_lora/src/fragmentacao.dart';
import 'package:rede_lora/src/protocolo.dart';

import 'feed.dart';
import 'personas.dart';

/// Algo que chegou ao grupo do feed.
class PostRecebido {
  PostRecebido(this.autor, this.msgId, {this.nome = '', this.texto = '', this.arquivo, this.numero, this.avatar = false});
  final int autor, msgId;

  /// Número de ordem (relógio lógico) do post, se ele trouxer.
  final int? numero;

  /// É o aviso de uma foto de perfil, não um post.
  final bool avatar;
  final String nome, texto;
  final ReferenciaArquivo? arquivo;
  String get chave => '${hex8(autor)}:${hex8(msgId)}';
}

class AnuncioServidor {
  AnuncioServidor(this.url, this.token);
  final String url, token;
  static AnuncioServidor? ler(List<int> carga) {
    try {
      final j = jsonDecode(utf8.decode(carga));
      if (j is! Map || j['url'] is! String || (j['url'] as String).isEmpty) return null;
      return AnuncioServidor((j['url'] as String).replaceAll(RegExp(r'/+$'), ''), (j['token'] as String?) ?? '');
    } on Object {
      return null;
    }
  }
}

Uint8List envelopar(int idNo, List<int> pacote) =>
    Uint8List.fromList([idNo & 0xFF, (idNo >> 8) & 0xFF, (idNo >> 16) & 0xFF, (idNo >> 24) & 0xFF, ...pacote]);

/// Transforma pacotes recebidos em posts do grupo do feed.
class Decodificador {
  final _remontador = Remontador();

  PostRecebido? tratar(List<int> bruto) {
    final p = Pacote.decodificar(bruto);
    if (p == null) return null;
    _remontador.limpar(const Duration(minutes: 10));
    final mc = _remontador.alimentar(p);
    if (mc == null) return null;
    final env = mc.env;
    if (env.destino != idGrupoFeed || env.flags & Flags.grupo == 0 || env.flags & Flags.nivel1 != 0) return null;
    if (mc.idi == Idi.ipfs) {
      final ref = ReferenciaArquivo.ler(mc.dados);
      if (ref == null) return null;
      if (ehNomeDeAvatar(ref.nome)) return PostRecebido(env.remetente, env.msgId, arquivo: ref, avatar: true);
      return PostRecebido(env.remetente, env.msgId, arquivo: ref, numero: hlcDoNomeDeMidia(ref.nome));
    }
    var dados = mc.dados;
    if (env.flags & Flags.comprimido != 0) {
      try {
        dados = descomprimir(dados);
      } on FormatException {
        return null;
      }
    }
    final (nome, texto, numero) = lerPost(utf8.decode(dados, allowMalformed: true));
    return texto.isEmpty ? null : PostRecebido(env.remetente, env.msgId, nome: nome, texto: texto, numero: numero);
  }
}

/// Monta os pacotes de um post de texto (já com compressão, como o aplicativo faz).
List<Uint8List> pacotesDeTexto(int msgId, int remetente, String nome, String texto, int hlc) {
  var dados = Uint8List.fromList(utf8.encode(codificarPost(nome, texto, hlc)));
  var flags = Flags.grupo;
  final c = comprimir(dados);
  if (c.length < dados.length) {
    flags |= Flags.comprimido;
    dados = c;
  }
  return fragmentar(Envelope(msgId: msgId, destino: idGrupoFeed, remetente: remetente, flags: flags), dados);
}

Uint8List pacoteDeArquivo(int msgId, int remetente, ReferenciaArquivo ref) =>
    Pacote(idi: Idi.ipfs, msgId: msgId, flags: Flags.grupo, destino: idGrupoFeed, remetente: remetente, dados: ref.codificar())
        .codificar();

class RedeMqtt {
  RedeMqtt({required this.servidor, required this.porta, required this.usuario, required this.senha, required this.rede});
  final String servidor, usuario, senha, rede;
  final int porta;
  final _posts = StreamController<PostRecebido>.broadcast();
  final _anuncios = StreamController<AnuncioServidor>.broadcast();
  final _decodificador = Decodificador();
  final _aleatorio = Random.secure();
  late final MqttServerClient _c;

  String get topicoPacotes => 'redelora/$rede/p';
  String get topicoArquivos => 'redelora/$rede/arquivos';
  Stream<PostRecebido> get posts => _posts.stream;
  Stream<AnuncioServidor> get anuncios => _anuncios.stream;

  int novoMsgId() => 1 + _aleatorio.nextInt(0xFFFFFFFE);

  Future<void> conectar() async {
    _c = MqttServerClient.withPort(servidor, 'rl-agentes-${DateTime.now().millisecondsSinceEpoch}', porta)
      ..secure = true
      ..securityContext = SecurityContext.defaultContext
      ..keepAlivePeriod = 30
      ..autoReconnect = true
      ..resubscribeOnAutoReconnect = true
      ..logging(on: false)
      ..setProtocolV311();
    _c.onAutoReconnect = () => stdout.writeln('${DateTime.now().toIso8601String()} MQTT caiu; reconectando...');
    _c.onAutoReconnected = () => stdout.writeln('${DateTime.now().toIso8601String()} MQTT reconectado');
    await _c.connect(usuario, senha);
    _c.updates!.listen((lote) {
      for (final m in lote) {
        final carga = List<int>.of((m.payload as MqttPublishMessage).payload.message);
        if (m.topic == topicoArquivos) {
          final a = AnuncioServidor.ler(carga);
          if (a != null) _anuncios.add(a);
        } else if (m.topic == topicoPacotes && carga.length > 4) {
          final p = _decodificador.tratar(carga.sublist(4));
          if (p != null) _posts.add(p);
        }
      }
    });
    _c.subscribe(topicoPacotes, MqttQos.atMostOnce);
    _c.subscribe(topicoArquivos, MqttQos.atLeastOnce);
  }

  void desconectar() => _c.disconnect();

  Future<void> _publicar(List<Uint8List> pacotes) async {
    for (final p in pacotes) {
      final b = MqttClientPayloadBuilder();
      envelopar(idNoAgentes, p).forEach(b.addByte);
      _c.publishMessage(topicoPacotes, MqttQos.atMostOnce, b.payload!);
      await Future<void>.delayed(const Duration(milliseconds: 300)); // não despeja tudo de uma vez nos nós
    }
  }

  /// Publica um post de texto; devolve o msgId.
  Future<int> publicarTexto(Persona p, String texto, int hlc) async {
    final id = novoMsgId();
    await _publicar(pacotesDeTexto(id, p.id, p.nome, texto, hlc));
    return id;
  }

  Future<int> publicarArquivo(Persona p, ReferenciaArquivo ref) async {
    final id = novoMsgId();
    await _publicar([pacoteDeArquivo(id, p.id, ref)]);
    return id;
  }
}
