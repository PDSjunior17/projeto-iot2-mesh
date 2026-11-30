// Usuários simulados do feed público. Ficam rodando até alguém parar (parar.sh).
//   - leem o grupo do feed pelo MQTT (como um nó de internet);
//   - conversam entre si e respondem a quem for pessoa real, usando o Claude;
//   - de vez em quando mandam foto ou vídeo de teste.
import 'dart:async';
import 'dart:io';

import 'package:agentes_rede_lora/diretor.dart';
import 'package:agentes_rede_lora/feed.dart';
import 'package:agentes_rede_lora/llm.dart';
import 'package:agentes_rede_lora/midia.dart';
import 'package:agentes_rede_lora/personas.dart';
import 'package:agentes_rede_lora/rede_mqtt.dart';
import 'package:rede_lora/src/arquivo.dart' show ReferenciaArquivo;

void log(String m) => stdout.writeln('${DateTime.now().toIso8601String().substring(0, 19)} $m');

Future<void> main() async {
  final c = Platform.environment;
  for (final k in ['MQTT_SERVIDOR', 'MQTT_USUARIO', 'MQTT_SENHA']) {
    if ((c[k] ?? '').isEmpty) {
      stderr.writeln('falta $k (veja exemplo.env)');
      exit(2);
    }
  }
  final pasta = Directory.current.path;
  final catalogo = Catalogo.ler(c['MIDIAS'] ?? '$pasta/midias');
  final estado = Directory(c['ESTADO'] ?? '$pasta/estado')..createSync(recursive: true);
  final trabalho = Directory('${estado.path}/claude')..createSync(recursive: true); // fora de qualquer projeto
  final recebidas = '${estado.path}/recebidas';

  final rede = RedeMqtt(
    servidor: c['MQTT_SERVIDOR']!,
    porta: int.parse(c['MQTT_PORTA'] ?? '8883'),
    usuario: c['MQTT_USUARIO']!,
    senha: c['MQTT_SENHA']!,
    rede: c['REDE'] ?? 'campus',
  );
  final nomeLlm = c['LLM'] ?? 'pollinations';
  final Modelo modelo;
  if (nomeLlm == 'claude') {
    modelo = ClaudeCli(executavel: c['CLAUDE'] ?? 'claude', modelo: c['LLM_MODELO'] ?? 'haiku', pasta: trabalho.path);
  } else {
    final sv = servicos[nomeLlm];
    if (sv == null) {
      stderr.writeln('LLM desconhecido: $nomeLlm (use ${servicos.keys.join(', ')} ou claude)');
      exit(2);
    }
    final chave = c['LLM_CHAVE'] ?? '';
    if (sv.precisaChave && chave.isEmpty) {
      stderr.writeln('LLM=$nomeLlm precisa de LLM_CHAVE (chave gratuita; veja exemplo.env)');
      exit(2);
    }
    modelo = ModeloHttp(sv, chave: chave, modelo: c['LLM_MODELO']);
  }
  log('IA: $nomeLlm');
  final historico = Historico();
  final relogio = RelogioLogico();
  final diretor = Diretor(
    historico: historico,
    intervaloMedio: Duration(seconds: int.parse(c['INTERVALO'] ?? '75')),
  );
  final agentes = diretor.agentes;
  AnuncioServidor? servidor;

  rede.anuncios.listen((a) {
    if (servidor?.url != a.url) log('servidor de arquivos: ${a.url}');
    servidor = a;
  });

  rede.posts.listen((p) async {
    final propria = personaPorId(p.autor) != null;
    if (propria) return; // o que os agentes mesmos publicaram (já está no histórico)
    if (p.avatar) return; // foto de perfil de uma pessoa: não é post
    if (historico.conhece(p.chave)) return;
    final quando = p.numero ?? DateTime.now().millisecondsSinceEpoch;
    relogio.ver(quando); // o que os agentes publicarem agora fica depois deste post
    final nome = p.nome.isNotEmpty ? p.nome : 'ID ${hex8(p.autor).substring(4)}';
    if (p.arquivo == null) {
      historico.adicionar(p.chave, Linha(autor: p.autor, nome: nome, texto: p.texto, quando: DateTime.fromMillisecondsSinceEpoch(quando), humano: true));
      log('PESSOA $nome: ${p.texto}');
      return;
    }
    final l = Linha(autor: p.autor, nome: nome, texto: '', quando: DateTime.fromMillisecondsSinceEpoch(quando), humano: true, midia: 'imagem ou vídeo enviado', aguardandoMidia: true);
    historico.adicionar(p.chave, l);
    log('PESSOA $nome enviou uma mídia; baixando para os agentes verem');
    try {
      for (var i = 0; i < 6 && servidor == null; i++) {
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      final s = servidor;
      final r = s == null ? null : await baixarMidia(p.arquivo!, s.url, recebidas);
      if (r != null) {
        l.caminhoMidia = r.$1;
        l.tipoMidia = r.$2;
        l.midia = r.$2 == 'video' ? 'vídeo curto (não dá para ver o conteúdo)' : 'imagem; os agentes podem olhá-la';
        if (r.$2 == 'video') l.caminhoMidia = null;
      }
    } finally {
      l.aguardandoMidia = false;
    }
  });

  await rede.conectar();
  log('conectado ao MQTT; ${agentes.length} agentes, ${catalogo.itens.length} mídias de teste');
  for (final a in agentes) {
    log('  ${a.nome} (${hex8(a.id)})');
  }

  var parar = false;
  for (final s in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
    s.watch().listen((_) {
      log('parando...');
      parar = true;
    });
  }

  // Fotos de perfil dos agentes: enviadas ao servidor uma vez e anunciadas no grupo de tempos em tempos
  // (os nós guardam as mensagens por um tempo limitado, como o aplicativo faz a cada 6 horas).
  final avatares = <int, ReferenciaArquivo>{}; // id da persona -> referência no servidor
  final avatarAnunciadoEm = <int, DateTime>{};
  var avatarOcupado = false;
  Future<void> cuidarDosAvatares() async {
    if (avatarOcupado || servidor == null) return;
    avatarOcupado = true;
    try {
      for (final a in agentes) {
        final arq = '${catalogo.pasta}/avatar_${numeroDoAvatar(a)}.jpg';
        if (!File(arq).existsSync()) continue;
        final desde = avatarAnunciadoEm[a.id];
        if (desde != null && DateTime.now().difference(desde) < const Duration(hours: 2)) continue;
        try {
          avatares[a.id] ??= await enviarArquivoAoServidor(arq, servidor!.url, servidor!.token);
          final ref = comNome(avatares[a.id]!, nomeDeAvatar(relogio.proximo()));
          await rede.publicarArquivo(a, ref);
          avatarAnunciadoEm[a.id] = DateTime.now();
          log('foto de perfil anunciada: ${a.nome}');
        } on Object catch (e) {
          log('falha na foto de perfil de ${a.nome}: $e');
          avatares.remove(a.id);
        }
        await Future<void>.delayed(const Duration(seconds: 3));
      }
    } finally {
      avatarOcupado = false;
    }
  }

  var ocupado = false;
  Future<void> turno(Decisao d) async {
    final agora = DateTime.now();
    final podeMidia = servidor != null && catalogo.itens.isNotEmpty && diretor.permitirMidia();
    // Olhar a imagem de uma pessoa só vale para fotos já baixadas.
    final imagem = d.alvo?.caminhoMidia;
    final fala = await modelo.falar(d.persona, diretor.situacao(d), historico.recentes(14),
        midias: podeMidia ? catalogo.descricoes : const {}, imagem: imagem);
    if (fala == null) {
      log('${d.persona.nome} ficou quieto(a) (${d.modo.name})');
      diretor.feito(d, DateTime.now(), falou: false);
      return;
    }
    final item = fala.midia == null ? null : catalogo.porId(fala.midia!);
    final hTexto = relogio.proximo();
    final id = await rede.publicarTexto(d.persona, fala.texto, hTexto);
    historico.adicionar('${hex8(d.persona.id)}:${hex8(id)}',
        Linha(autor: d.persona.id, nome: d.persona.nome, texto: fala.texto, quando: DateTime.fromMillisecondsSinceEpoch(hTexto), humano: false));
    log('${d.persona.nome} [${d.modo.name}]: ${fala.texto}');
    var enviouMidia = false;
    if (item != null && servidor != null) {
      try {
        final base = await enviarArquivoAoServidor(item.caminho, servidor!.url, servidor!.token);
        await Future<void>.delayed(const Duration(seconds: 2));
        final hMidia = relogio.proximo(); // tirado depois do envio, para não ficar "no passado"
        final ref = comNome(base, nomeDeMidia(hMidia, item.tipo == 'video' ? 'mp4' : 'jpg'));
        final mid = await rede.publicarArquivo(d.persona, ref);
        historico.adicionar('${hex8(d.persona.id)}:${hex8(mid)}',
            Linha(autor: d.persona.id, nome: d.persona.nome, texto: '', quando: DateTime.fromMillisecondsSinceEpoch(hMidia), humano: false, midia: item.descricao, tipoMidia: item.tipo));
        log('${d.persona.nome} anexou ${item.tipo}: ${item.id}');
        enviouMidia = true;
      } on Object catch (e) {
        log('falha ao enviar a mídia ${item.id}: $e');
      }
    }
    diretor.feito(d, agora, falou: true, comMidia: enviouMidia);
  }

  var ultimaRodadaDeAvatares = DateTime.fromMillisecondsSinceEpoch(0);
  while (!parar) {
    await Future<void>.delayed(const Duration(seconds: 2));
    if (servidor != null && DateTime.now().difference(ultimaRodadaDeAvatares) > const Duration(minutes: 5)) {
      ultimaRodadaDeAvatares = DateTime.now();
      unawaited(cuidarDosAvatares());
    }
    if (ocupado) continue;
    final d = diretor.decidir(DateTime.now());
    if (d == null) continue;
    ocupado = true;
    try {
      await turno(d);
    } on Object catch (e) {
      log('erro no turno: $e');
      diretor.feito(d, DateTime.now(), falou: false);
    } finally {
      ocupado = false;
    }
  }
  rede.desconectar();
  log('parado');
  exit(0);
}
