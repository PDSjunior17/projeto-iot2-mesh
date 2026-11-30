// Testes do feed com rede, internet, compressor e servidor falsos.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rede_lora/rede_lora.dart';
import 'package:rede_lora_v2/comum/identidade.dart';
import 'package:rede_lora_v2/feed/externos.dart';
import 'package:rede_lora_v2/feed/modelo.dart';
import 'package:rede_lora_v2/feed/moderacao.dart' show chavePublicaModerador;
import 'package:rede_lora_v2/comum/rede.dart';
import 'package:rede_lora_v2/feed/servico.dart';

class RedeFalsa extends Rede {
  final _mensagens = StreamController<Recebida>.broadcast(sync: true);
  final _aceitas = StreamController<int>.broadcast(sync: true);
  final _entregues = StreamController<int>.broadcast(sync: true);
  final _erros = StreamController<(int, int)>.broadcast(sync: true);
  final _conexao = StreamController<bool>.broadcast(sync: true);
  bool ligado = false;
  int proximoId = 100;
  final enviados = <(int destino, String texto, bool grupo, int msgId)>[];
  final grupos = <int>[];

  @override
  Stream<Recebida> get mensagens => _mensagens.stream;
  @override
  Stream<int> get aceitas => _aceitas.stream;
  @override
  Stream<int> get entregues => _entregues.stream;
  @override
  Stream<(int, int)> get erros => _erros.stream;
  @override
  Stream<bool> get conexao => _conexao.stream;
  @override
  bool get conectado => ligado;
  @override
  String? get nomeDoNo => ligado ? 'RL-TESTE' : null;

  @override
  Future<void> definirIdentidade(ParDeChaves par) async {}
  @override
  Future<void> adicionarContato(List<int> chavePublica) async {}
  @override
  Future<void> entrarEmGrupo(int id) async => grupos.add(id);
  @override
  Future<void> entrarEmGrupoPrivado(GrupoPrivado grupo) async => grupos.add(grupo.id);
  @override
  Future<String?> conectar({String? preferido}) async {
    ligado = true;
    _conexao.add(true);
    return 'RL-TESTE';
  }

  @override
  Future<void> desconectar() async {
    ligado = false;
    _conexao.add(false);
  }

  @override
  Future<int> enviarTexto(int destino, String texto, {bool grupo = false}) async {
    if (!ligado) throw Exception('desconectado');
    final id = proximoId++;
    enviados.add((destino, texto, grupo, id));
    return id;
  }

  @override
  Future<int> enviarArquivo(int destino, ReferenciaArquivo ref, {bool grupo = false}) async {
    if (!ligado) throw Exception('desconectado');
    final id = proximoId++;
    enviados.add((destino, 'arquivo:${ref.nome}', grupo, id));
    return id;
  }

  void chegarTexto(int remetente, String nome, String texto,
          {int msgId = 0, int grupo = idGrupoFeed, int? numero, bool formatoAntigo = false}) =>
      _mensagens.add(Recebida(
          msgId: msgId == 0 ? proximoId++ : msgId,
          remetente: remetente,
          destino: grupo,
          grupo: true,
          dados: Uint8List.fromList(
              utf8.encode(formatoAntigo ? '$nome\u001F$texto' : codificarPost(nome, texto, numero ?? DateTime.now().millisecondsSinceEpoch)))));

  void chegarEvento(int remetente, String corpo, {int msgId = 0}) => _mensagens.add(Recebida(
      msgId: msgId == 0 ? proximoId++ : msgId,
      remetente: remetente,
      destino: idGrupoFeed,
      grupo: true,
      dados: Uint8List.fromList(utf8.encode(corpo))));

  void chegarArquivo(int remetente, ReferenciaArquivo ref, {int msgId = 0}) => _mensagens.add(Recebida(
      msgId: msgId == 0 ? proximoId++ : msgId,
      remetente: remetente,
      destino: idGrupoFeed,
      grupo: true,
      dados: Uint8List(0),
      arquivo: ref));
  void aceitar(int id) => _aceitas.add(id);
}

class InternetFalsa extends Conectividade {
  InternetFalsa(this.tipo);
  TipoInternet tipo;
  final _c = StreamController<TipoInternet>.broadcast(sync: true);
  @override
  Future<TipoInternet> agora() async => tipo;
  @override
  Stream<TipoInternet> get mudancas => _c.stream;
  void mudar(TipoInternet t) {
    tipo = t;
    _c.add(t);
  }
}

class CompressorFalso extends CompressorMidia {
  CompressorFalso(this.pasta);
  final Directory pasta;
  final chamadas = <String>[];

  @override
  Future<MidiaPronta> avatar(String origem) async {
    chamadas.add('avatar:$origem');
    final f = File('${pasta.path}/av${chamadas.length}.jpg')..writeAsBytesSync([0xFF, 0xD8, 0xFF, 7, 7]);
    return MidiaPronta(f.path, 500000, 5);
  }

  @override
  Future<MidiaPronta> comprimir(String origem) async {
    chamadas.add(origem);
    if (!origem.endsWith('.jpg')) throw MidiaRecusada('só fotos');
    final f = File('${pasta.path}/c.jpg')..writeAsBytesSync([0xFF, 0xD8, 0xFF, 1, 2, 3]);
    return MidiaPronta(f.path, 1000000, 6);
  }
}

class DescobertaFalsa extends Descoberta {
  final _c = StreamController<AnuncioServidor>.broadcast(sync: true);
  ConfigMqtt? config;
  @override
  Stream<AnuncioServidor> get anuncios => _c.stream;
  @override
  bool get conectada => config != null;
  @override
  Future<void> iniciar(ConfigMqtt c) async => config = c;
  @override
  Future<void> parar() async => config = null;
  void anunciar(String url, [String token = 't']) => _c.add(AnuncioServidor(url, token));
}

/// Servidor de arquivos na memória; falha enquanto [fora] for true.
class ServidorFalso extends ServidorArquivos {
  ServidorFalso(super.url, this.guardados, this.log, {super.token = ''});
  final Map<String, Uint8List> guardados;
  final List<String> log;
  static bool fora = false;

  @override
  Future<ReferenciaArquivo> enviar(String nome, List<int> dados) async {
    log.add('enviar:$url');
    final mh = Uint8List(34)..[0] = 0x12..[1] = 0x20..[2] = guardados.length + 1;
    guardados[paraHex(mh)] = Uint8List.fromList(dados);
    return ReferenciaArquivo(multihash: mh, semente: Uint8List(16), nome: nome);
  }

  @override
  Future<Uint8List> baixar(ReferenciaArquivo ref) async {
    log.add('baixar:$url');
    if (fora) throw const SocketException('sem rota');
    final d = guardados[ref.multihashHex];
    if (d == null) throw const HttpException('404');
    return d;
  }
}

ReferenciaArquivo referencia(int n, {String nome = 'foto.jpg'}) =>
    ReferenciaArquivo(multihash: Uint8List(34)..[0] = 0x12..[1] = 0x20..[2] = n, semente: Uint8List(16), nome: nome);

class Ambiente {
  late ServicoFeed s;
  late RedeFalsa rede;
  late InternetFalsa internet;
  late DescobertaFalsa descoberta;
  late CompressorFalso compressor;
  late Directory pasta;
  final guardados = <String, Uint8List>{};
  final log = <String>[];
  late ArmazenamentoMemoria arm;
}

Future<Ambiente> criar({
  TipoInternet internet = TipoInternet.wifi,
  bool ligado = true,
  String servidor = 'https://arquivos.exemplo',
  String nome = 'Ana',
  ArmazenamentoMemoria? arm,
  bool Function()? servidorOk,
  String? chaveModerador,
}) async {
  final a = Ambiente();
  a.pasta = await Directory.systemTemp.createTemp('feed_test');
  a.rede = RedeFalsa()..ligado = ligado;
  a.internet = InternetFalsa(internet);
  a.descoberta = DescobertaFalsa();
  a.compressor = CompressorFalso(a.pasta);
  a.arm = arm ?? ArmazenamentoMemoria();
  if (arm == null) {
    final d = Dados()
      ..meuNome = nome
      ..servidorArquivos = servidor
      ..tokenArquivos = 'tk';
    a.arm.texto = jsonEncode(d.paraJson());
  }
  a.s = ServicoFeed(
    a.rede,
    a.arm,
    pastaArquivos: '${a.pasta.path}/midias',
    identidade: Identidade(null),
    conectividade: a.internet,
    compressor: a.compressor,
    descoberta: a.descoberta,
    fabricaServidor: (url, token) => ServidorFalso(url, a.guardados, a.log, token: token),
    verificarServidor: (url) async => servidorOk?.call() ?? true,
    chaveModerador: chaveModerador ?? chavePublicaModerador,
  );
  await a.s.iniciar(conectarSozinho: false);
  return a;
}

Future<void> esperar() => Future<void>.delayed(const Duration(milliseconds: 50));

void main() {
  setUp(() => ServidorFalso.fora = false);

  group('formato do post', () {
    test('nome e texto ida e volta, com acentos e emoji', () {
      final (n, t, _) = lerPost(codificarPost('José', 'olá 🌎 mundo', 1795092755000))!;
      expect(n, 'José');
      expect(t, 'olá 🌎 mundo');
    });
    test('corta nome e texto nos limites', () {
      final (n, t, _) = lerPost(codificarPost('n' * 50, 'x' * 500, 1795092755000))!;
      expect(n.length, maxNomeAutor);
      expect(t.length, maxTextoPost);
    });
    test('mensagem sem separador vira texto sem nome', () {
      expect(lerPost('oi'), ('', 'oi', null));
    });
    test('um post de 280 caracteres cabe na mensagem', () {
      expect(utf8.encode(codificarPost('n' * maxNomeAutor, 'ç' * maxTextoPost, 1795092755000)).length, lessThan(maxMensagem));
    });
  });

  group('ordem dos posts (relógio lógico)', () {
    test('número de ordem ida e volta em base 36, com 8 caracteres', () {
      const ms = 1795092755123;
      expect(hlcParaTexto(ms).length, 8);
      expect(hlcDeTexto(hlcParaTexto(ms)), ms);
      expect(hlcDeTexto('abc'), isNull); // curto demais
      expect(hlcDeTexto('000001'), isNull); // antes de 2024: não é hora
    });

    test('formato antigo em segundos (6 caracteres) ainda é lido', () {
      final seg = 1795092755;
      expect(hlcDeTexto(seg.toRadixString(36)), seg * 1000);
    });

    test('número adiantado demais é limitado ao momento atual', () {
      final agora = 1795092755000;
      final futuro = agora + const Duration(days: 3).inMilliseconds;
      expect(hlcDeTexto(hlcParaTexto(futuro), agoraMs: agora), agora);
    });

    test('o relógio nunca repete nem volta, mesmo com o relógio do aparelho parado ou atrasado', () {
      final r = RelogioLogico();
      final a = r.proximo(agoraMs: 1795092755000);
      final b = r.proximo(agoraMs: 1795092755000); // mesmo milissegundo
      final c = r.proximo(agoraMs: 1795092754000); // relógio voltou 1 s
      expect(b, greaterThan(a));
      expect(c, greaterThan(b));
    });

    test('depois de ver um post "do futuro", o meu vem depois dele', () {
      final r = RelogioLogico();
      r.ver(1795092800000); // alguém com relógio 45 s adiantado
      expect(r.proximo(agoraMs: 1795092755000), greaterThan(1795092800000));
    });

    test('nome do arquivo carrega o número; avatar e nomes comuns não se confundem', () {
      const ms = 1795092755123;
      final nome = nomeDeMidia(ms, 'jpg');
      expect(utf8.encode(nome).length, lessThanOrEqualTo(15));
      expect(hlcDoNomeDeMidia(nome), ms);
      expect(hlcDoNomeDeMidia('foto.jpg'), isNull);
      expect(hlcDoNomeDeMidia('img-123456.jpg'), isNull);
      final av = nomeDeAvatar(ms);
      expect(utf8.encode(av).length, lessThanOrEqualTo(15));
      expect(hlcDoNomeDeAvatar(av), ms);
      expect(hlcDoNomeDeAvatar(nome), isNull);
    });

    test('formato sem número (`nome␟texto`) ainda é lido', () {
      expect(lerPost('Ana\u001Folá'), ('Ana', 'olá', null));
    });

    test('@usuário: sem acento, minúsculo, com o fim do ID', () {
      expect(arroba('José da Silva', 0xA6E00001), '@jose_0001');
      expect(arroba('', 0xEF59), '@usuario_ef59');
    });

    test('uma resposta fica depois do que ela responde, mesmo com o relógio atrasado', () async {
      final a = await criar();
      final agora = DateTime.now().millisecondsSinceEpoch;
      // O post de Bia vem com o relógio dela 1 minuto adiantado.
      a.rede.chegarTexto(0xBB, 'Bia', 'pergunta', numero: agora + 60000);
      await a.s.publicar('resposta'); // o relógio deste aparelho está 1 minuto atrás
      expect([for (final p in a.s.feed) p.texto], ['resposta', 'pergunta']);
    });

    test('vários posts no mesmo instante mantêm uma ordem estável e igual em todos os aparelhos', () async {
      final a = await criar();
      final b = await criar();
      final t = DateTime.now().millisecondsSinceEpoch;
      for (final x in [a, b]) {
        // a mesma coleção chegando em ordens diferentes
        final ordem = identical(x, a) ? [1, 2, 3, 4] : [4, 2, 1, 3];
        for (final i in ordem) {
          x.rede.chegarTexto(0xB0 + i, 'U$i', 'post $i', numero: t, msgId: i);
        }
      }
      expect([for (final p in a.s.feed) p.texto], [for (final p in b.s.feed) p.texto]);
    });

    test('aparelho novo recebe o histórico de uma vez e mostra cada post na sua hora', () async {
      final a = await criar();
      final agora = DateTime.now().millisecondsSinceEpoch;
      a.rede.chegarTexto(0xBB, 'Bia', 'meio', numero: agora - const Duration(hours: 2).inMilliseconds);
      a.rede.chegarTexto(0xBB, 'Bia', 'mais novo', numero: agora - const Duration(minutes: 5).inMilliseconds);
      a.rede.chegarTexto(0xCC, 'Cai', 'mais antigo', numero: agora - const Duration(days: 1).inMilliseconds);
      a.rede.chegarTexto(0xDD, 'Dan', 'sem número', formatoAntigo: true); // vale a chegada
      expect([for (final p in a.s.feed) p.texto], ['sem número', 'mais novo', 'meio', 'mais antigo']);
      expect(DateTime.now().difference(a.s.feed.last.quando).inHours, inInclusiveRange(23, 24));
    });

    test('o relógio lógico é guardado e continua depois de reabrir o aplicativo', () async {
      final a = await criar();
      a.rede.chegarTexto(0xBB, 'Bia', 'adiantado', numero: DateTime.now().millisecondsSinceEpoch + 90000);
      await a.s.publicar('meu');
      final b = await criar(arm: a.arm);
      await b.s.publicar('depois');
      expect([for (final p in b.s.feed) p.texto], ['depois', 'meu', 'adiantado']);
    });

    test('a mídia mostra a hora do remetente', () async {
      final a = await criar();
      final quando = DateTime.now().millisecondsSinceEpoch - const Duration(hours: 3).inMilliseconds;
      final ref = referencia(9, nome: nomeDeMidia(quando, 'jpg'));
      a.guardados[ref.multihashHex] = Uint8List.fromList([0xFF, 0xD8, 0xFF, 1]);
      a.rede.chegarArquivo(0xBB, ref, msgId: 5);
      await esperar();
      expect(a.s.feed.single.hlc, quando);
    });
  });

  group('foto de perfil', () {
    final conteudo = Uint8List.fromList([0xFF, 0xD8, 0xFF, 5, 5, 5]);

    test('aviso de foto não vira post; a foto é baixada e fica ligada ao autor', () async {
      final a = await criar();
      final ref = referencia(20, nome: nomeDeAvatar(DateTime.now().millisecondsSinceEpoch));
      a.guardados[ref.multihashHex] = conteudo;
      a.rede.chegarArquivo(0xBB, ref, msgId: 3);
      await esperar();
      expect(a.s.feed, isEmpty);
      final caminho = a.s.caminhoAvatar(0xBB);
      expect(caminho, isNotNull);
      expect(File(caminho!).readAsBytesSync(), conteudo);
    });

    test('repetição do aviso (mesmo arquivo) não baixa de novo; foto nova substitui a antiga', () async {
      final a = await criar();
      final t = DateTime.now().millisecondsSinceEpoch;
      final r1 = referencia(21, nome: nomeDeAvatar(t));
      final r2 = referencia(22, nome: nomeDeAvatar(t + 1000));
      a.guardados[r1.multihashHex] = conteudo;
      a.guardados[r2.multihashHex] = Uint8List.fromList([0xFF, 0xD8, 0xFF, 6]);
      a.rede.chegarArquivo(0xBB, r1, msgId: 1);
      await esperar();
      final antigo = a.s.caminhoAvatar(0xBB)!;
      final baixou = a.log.where((l) => l.startsWith('baixar')).length;
      a.rede.chegarArquivo(0xBB, referencia(21, nome: nomeDeAvatar(t + 500)), msgId: 2); // reanúncio
      await esperar();
      expect(a.log.where((l) => l.startsWith('baixar')).length, baixou);
      a.rede.chegarArquivo(0xBB, r2, msgId: 3); // outra foto
      await esperar();
      final novo = a.s.caminhoAvatar(0xBB)!;
      expect(novo, isNot(antigo));
      expect(File(antigo).existsSync(), isFalse);
    });

    test('aviso mais antigo não substitui a foto que já tenho', () async {
      final a = await criar();
      final t = DateTime.now().millisecondsSinceEpoch;
      final nova = referencia(23, nome: nomeDeAvatar(t));
      final velha = referencia(24, nome: nomeDeAvatar(t - 60000));
      a.guardados[nova.multihashHex] = conteudo;
      a.guardados[velha.multihashHex] = conteudo;
      a.rede.chegarArquivo(0xBB, nova, msgId: 1);
      await esperar();
      final c = a.s.caminhoAvatar(0xBB);
      a.rede.chegarArquivo(0xBB, velha, msgId: 2); // chegou atrasado
      await esperar();
      expect(a.s.caminhoAvatar(0xBB), c);
    });

    test('minha foto: comprime, sobe ao servidor e avisa o grupo com nome de avatar', () async {
      final a = await criar();
      final origem = File('${a.pasta.path}/eu.jpg')..writeAsBytesSync(List.filled(50, 1));
      await a.s.trocarAvatar(origem.path);
      expect(a.compressor.chamadas, contains('avatar:${origem.path}'));
      expect(a.log, contains('enviar:https://arquivos.exemplo'));
      expect(a.s.caminhoAvatar(a.s.meuId), isNotNull);
      final aviso = a.rede.enviados.single;
      expect(aviso.$1, idGrupoFeed);
      expect(aviso.$3, isTrue);
      expect(aviso.$2, startsWith('arquivo:a')); // nome de avatar
      expect(a.s.feed, isEmpty); // não é post
    });

    test('sem internet a foto fica guardada e sobe quando a internet volta', () async {
      final a = await criar(internet: TipoInternet.nenhuma);
      final origem = File('${a.pasta.path}/eu.jpg')..writeAsBytesSync(List.filled(50, 1));
      await a.s.trocarAvatar(origem.path);
      expect(a.s.dados.meuAvatar, isNotNull);
      expect(a.s.dados.meuAvatarRef, isNull);
      expect(a.rede.enviados, isEmpty);
      a.internet.mudar(TipoInternet.wifi);
      await a.s.atualizar();
      expect(a.s.dados.meuAvatarRef, isNotNull);
      expect(a.rede.enviados.length, 1);
    });

    test('o aviso da minha foto é repetido só depois de 6 horas', () async {
      final a = await criar();
      final origem = File('${a.pasta.path}/eu.jpg')..writeAsBytesSync(List.filled(50, 1));
      await a.s.trocarAvatar(origem.path);
      await a.s.atualizar();
      expect(a.rede.enviados.length, 1);
      a.s.dados.meuAvatarAnunciadoEm = DateTime.now().subtract(const Duration(hours: 7)).millisecondsSinceEpoch;
      await a.s.atualizar();
      expect(a.rede.enviados.length, 2);
    });
  });

  group('grupo e publicação de texto', () {
    test('entra sozinho no grupo público ao abrir', () async {
      final a = await criar();
      expect(a.rede.grupos, [idGrupoFeed]);
    });

    test('sem nó fica na fila; ao conectar sai no grupo e depois é aceito', () async {
      final a = await criar(ligado: false);
      await a.s.publicar('olá rede');
      expect(a.s.feed.single.estado, Estado.fila);
      expect(a.rede.enviados, isEmpty);
      await a.rede.conectar();
      await esperar();
      expect(a.rede.enviados.single.$1, idGrupoFeed);
      expect(a.rede.enviados.single.$3, isTrue);
      final (n, t, h) = lerPost(a.rede.enviados.single.$2)!;
      expect((n, t), ('Ana', 'olá rede'));
      expect(h, isNotNull);
      expect(a.s.feed.single.estado, Estado.enviada);
      a.rede.aceitar(a.rede.enviados.single.$4);
      expect(a.s.feed.single.estado, Estado.aceita);
    });

    test('exige um nome antes de publicar', () async {
      final a = await criar(nome: '');
      expect(() => a.s.publicar('oi'), throwsStateError);
    });

    test('mantém os posts depois de reabrir', () async {
      final a = await criar();
      await a.s.publicar('guardado');
      final b = await criar(arm: a.arm);
      expect(b.s.feed.single.texto, 'guardado');
    });
  });

  group('receber', () {
    test('post de outro usuário aparece com o nome; repetido é ignorado', () async {
      final a = await criar();
      a.rede.chegarTexto(0xBB, 'Bia', 'bom dia', msgId: 7);
      a.rede.chegarTexto(0xBB, 'Bia', 'bom dia', msgId: 7);
      expect(a.s.feed.length, 1);
      expect(a.s.nomeDe(a.s.feed.single), 'Bia');
    });

    test('ignora outros grupos e o que eu mesmo mandei', () async {
      final a = await criar();
      a.rede.chegarTexto(0xBB, 'Bia', 'em outro grupo', grupo: 0x99);
      a.rede.chegarTexto(a.s.meuId, 'Ana', 'eco');
      expect(a.s.feed, isEmpty);
    });

    test('ocultar um autor esconde os posts dele, e dá para desfazer', () async {
      final a = await criar();
      a.rede.chegarTexto(0xBB, 'Bia', 'spam');
      await a.s.ocultarAutor(0xBB);
      expect(a.s.feed, isEmpty);
      await a.s.mostrarAutor(0xBB);
      expect(a.s.feed.length, 1);
    });

    test('guarda só os posts mais recentes', () async {
      final a = await criar();
      for (var i = 1; i <= maxPostsGuardados + 20; i++) {
        a.rede.chegarTexto(0xBB, 'Bia', 'post $i', msgId: i);
      }
      expect(a.s.dados.posts.length, maxPostsGuardados);
    });
  });

  group('foto e vídeo: enviar', () {
    test('comprime, sobe ao servidor e manda legenda + aviso pelo grupo', () async {
      final a = await criar();
      final foto = File('${a.pasta.path}/original.jpg')..writeAsBytesSync(List.filled(100, 7));
      final midia = await a.s.publicar('minha foto', anexo: foto.path);
      expect(a.compressor.chamadas, [foto.path]);
      expect(midia!.tamanhoFinal, lessThan(midia.tamanhoOriginal));
      expect(a.log, ['enviar:https://arquivos.exemplo']);
      expect(a.rede.enviados.length, 2);
      final leg = lerEvento(a.rede.enviados[0].$2)!;
      expect(leg.tipo, TipoEvento.legenda);
      expect(leg.texto, 'minha foto');
      expect(hlcDoNomeDeMidia(ReferenciaArquivo.ler(deHex(a.s.feed.firstWhere((p) => p.temMidia).arquivo!))!.nome), isNotNull);
      expect(a.rede.enviados[1].$2, startsWith('arquivo:'));
      expect(a.rede.enviados[1].$3, isTrue);
      final post = a.s.feed.firstWhere((p) => p.temMidia);
      expect(a.s.midiaDisponivel(post), isTrue); // minha foto já está no aparelho
    });

    test('sem internet não deixa enviar mídia', () async {
      final a = await criar(internet: TipoInternet.nenhuma);
      expect(() => a.s.publicar('x', anexo: '/tmp/a.jpg'), throwsStateError);
    });

    test('sem servidor não deixa enviar mídia', () async {
      final a = await criar(servidor: '');
      expect(() => a.s.publicar('x', anexo: '/tmp/a.jpg'), throwsStateError);
    });

    test('arquivo recusado pelo compressor não publica nada', () async {
      final a = await criar();
      await expectLater(a.s.publicar('x', anexo: '/tmp/a.pdf'), throwsA(isA<MidiaRecusada>()));
      expect(a.s.feed, isEmpty);
    });
  });

  group('foto e vídeo: baixar sozinho', () {
    final conteudo = Uint8List.fromList([0xFF, 0xD8, 0xFF, 9, 9, 9]);

    test('com internet, baixa assim que o aviso chega', () async {
      final a = await criar();
      final ref = referencia(1);
      a.guardados[ref.multihashHex] = conteudo;
      a.rede.chegarArquivo(0xBB, ref, msgId: 5);
      await esperar();
      final p = a.s.feed.single;
      expect(p.midia, Midia.pronta);
      expect(File(p.caminhoArquivo!).readAsBytesSync(), conteudo);
      expect(a.s.midiaDisponivel(p), isTrue);
    });

    test('sem internet espera; quando a internet volta, baixa sozinho', () async {
      final a = await criar(internet: TipoInternet.nenhuma);
      final ref = referencia(2);
      a.guardados[ref.multihashHex] = conteudo;
      a.rede.chegarArquivo(0xBB, ref, msgId: 5);
      await esperar();
      expect(a.s.feed.single.midia, Midia.pendente);
      expect(a.log, isEmpty);
      a.internet.mudar(TipoInternet.celular);
      await esperar();
      expect(a.s.feed.single.midia, Midia.pronta);
    });

    test('com falha tenta de novo depois, com espera crescente', () async {
      final a = await criar();
      final ref = referencia(3);
      a.guardados[ref.multihashHex] = conteudo;
      ServidorFalso.fora = true;
      a.rede.chegarArquivo(0xBB, ref, msgId: 5);
      await esperar();
      final p = a.s.feed.single;
      expect(p.midia, Midia.erro);
      expect(p.tentativas, 1);
      expect(p.proximaTentativa!.isAfter(DateTime.now()), isTrue);
      ServidorFalso.fora = false;
      await a.s.baixarAgora(p);
      expect(p.midia, Midia.pronta);
      expect(p.tentativas, 0);
    });

    test('a espera cresce e para em 30 minutos', () {
      expect(ServicoFeed.esperaDaTentativa(1), const Duration(seconds: 15));
      expect(ServicoFeed.esperaDaTentativa(2), const Duration(seconds: 30));
      expect(ServicoFeed.esperaDaTentativa(30), const Duration(minutes: 30));
    });

    test('"só no Wi-Fi": não baixa no celular, baixa no Wi-Fi', () async {
      final a = await criar(internet: TipoInternet.celular);
      await a.s.salvarPerfil(somenteWifi: true);
      final ref = referencia(4);
      a.guardados[ref.multihashHex] = conteudo;
      a.rede.chegarArquivo(0xBB, ref, msgId: 5);
      await esperar();
      expect(a.s.feed.single.midia, Midia.pendente);
      a.internet.mudar(TipoInternet.wifi);
      await esperar();
      expect(a.s.feed.single.midia, Midia.pronta);
    });

    test('sem servidor, baixa assim que a descoberta anuncia o endereço', () async {
      final a = await criar(servidor: '');
      final ref = referencia(5);
      a.guardados[ref.multihashHex] = conteudo;
      a.rede.chegarArquivo(0xBB, ref, msgId: 5);
      await esperar();
      expect(a.s.feed.single.midia, Midia.pendente);
      a.descoberta.anunciar('https://novo.exemplo', 'segredo');
      await esperar();
      expect(a.s.dados.servidorArquivos, 'https://novo.exemplo');
      expect(a.s.dados.tokenArquivos, 'segredo');
      expect(a.s.feed.single.midia, Midia.pronta);
    });

    test('anúncio de servidor que não responde é ignorado', () async {
      final a = await criar(servidor: '', servidorOk: () => false);
      a.descoberta.anunciar('https://morto.exemplo');
      await esperar();
      expect(a.s.dados.servidorArquivos, '');
      expect(a.s.avisoDescoberta, contains('não respondeu'));
    });

    test('mídia que ficou "baixando" ao fechar o app volta para a fila', () async {
      final a = await criar(internet: TipoInternet.nenhuma);
      a.rede.chegarArquivo(0xBB, referencia(6), msgId: 5);
      a.s.dados.posts.single.midia = Midia.baixando;
      final b = await criar(arm: a.arm, internet: TipoInternet.nenhuma);
      expect(b.s.feed.single.midia, Midia.pendente);
    });
  });

  group('descoberta', () {
    test('lê o anúncio JSON e recusa lixo', () {
      final a = AnuncioServidor.ler(utf8.encode('{"url":"https://x.exemplo/","token":"abc"}'))!;
      expect(a.url, 'https://x.exemplo');
      expect(a.token, 'abc');
      expect(AnuncioServidor.ler(utf8.encode('não é json')), isNull);
      expect(AnuncioServidor.ler(utf8.encode('{"url":"ftp://x"}')), isNull);
      expect(AnuncioServidor.ler(utf8.encode('{"url":""}')), isNull);
    });

    test('só liga a descoberta com usuário preenchido e internet', () async {
      final a = await criar();
      expect(a.descoberta.config, isNull);
      await a.s.salvarMqtt(usuario: 'app', senha: 's');
      expect(a.descoberta.config!.topico, 'redelora/campus/arquivos');
    });
  });
}
