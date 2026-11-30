// Chama o Claude pela linha de comando (`claude -p`), uma pergunta de cada vez.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'feed.dart';
import 'personas.dart';

/// O que o agente decidiu fazer.
class Fala {
  Fala(this.texto, this.midia);
  final String texto;
  final String? midia; // id do catálogo
}

abstract class Modelo {
  /// Devolve a fala do agente, ou null se ele preferir ficar quieto ou a chamada falhar.
  Future<Fala?> falar(Persona p, String situacao, List<Linha> contexto,
      {Map<String, String> midias = const {}, String? imagem});
}

String montarPrompt(Persona p, String situacao, List<Linha> contexto,
    {Map<String, String> midias = const {}, String? imagem, bool imagemAnexada = false}) {
  final b = StringBuffer();
  b.writeln('Linha do tempo recente (a mais antiga primeiro):');
  if (contexto.isEmpty) b.writeln('(ainda não há posts)');
  for (final l in contexto) {
    b.writeln(l.paraPrompt());
  }
  b.writeln();
  b.writeln('Você é ${p.nome}. $situacao');
  if (imagem != null) {
    b.writeln(imagemAnexada
        ? 'A pessoa enviou uma imagem, anexada a esta mensagem. Comente o que viu de verdade.'
        : 'A pessoa enviou uma imagem; ela está no arquivo $imagem. Abra com a ferramenta Read e comente o que viu de verdade.');
  }
  if (midias.isNotEmpty) {
    b.writeln();
    b.writeln('Se combinar com o que vai dizer, você pode anexar UMA destas mídias (é opcional; na dúvida, não anexe):');
    midias.forEach((id, desc) => b.writeln('- $id: $desc'));
  }
  b.writeln();
  b.writeln('Responda SOMENTE com JSON: {"texto": "...", "midia": "id ou null"}. '
      'Se não tiver nada natural a dizer, responda {"texto": null}.');
  return b.toString();
}

String montarSistema(Persona p) => 'Você interpreta ${p.nome}, ${p.descricao}\n'
    'Você usa uma rede social só de texto de um campus universitário, que funciona por rádio LoRa: '
    'os posts são curtos, como um tweet. Escreva em português do Brasil, natural, como uma pessoa de verdade, '
    'em no máximo 200 caracteres. No máximo um emoji, só se combinar com você. Não comece com seu próprio nome, '
    'não use hashtags, não repita o que já foi dito, não explique que é uma simulação. '
    'Quando responder a alguém, cite a pessoa pelo @usuário dela, exatamente como aparece na linha do tempo (por exemplo @paulo_ef59). Se for pessoa real quem escreveu, dê atenção a ela.';

/// Interpreta a saída do modelo; null = ficar quieto ou resposta inválida.
Fala? lerFala(String saida, Set<String> idsDeMidia) {
  final j = extrairJson(saida);
  if (j == null) return null;
  final t = j['texto'];
  if (t is! String || t.trim().isEmpty) return null;
  final m = j['midia'];
  return Fala(t.trim(), m is String && idsDeMidia.contains(m) ? m : null);
}

class ClaudeCli extends Modelo {
  ClaudeCli({this.executavel = 'claude', this.modelo = 'haiku', this.pasta, this.timeout = const Duration(seconds: 120)});
  final String executavel, modelo;
  final Duration timeout;

  /// Pasta de trabalho (fora de qualquer projeto) e a única que o Read pode ver.
  final String? pasta;

  @override
  Future<Fala?> falar(Persona p, String situacao, List<Linha> contexto,
      {Map<String, String> midias = const {}, String? imagem}) async {
    final args = [
      '-p',
      '--model', modelo,
      '--no-session-persistence',
      '--disable-slash-commands',
      '--system-prompt', montarSistema(p),
      if (imagem == null) ...['--tools', ''] else ...['--tools', 'Read', '--allowedTools', 'Read', '--add-dir', File(imagem).parent.path],
      '--', // senão o --tools (que aceita vários valores) engole o prompt
      montarPrompt(p, situacao, contexto, midias: midias, imagem: imagem),
    ];
    try {
      final r = await Process.run(executavel, args, workingDirectory: pasta, stdoutEncoding: utf8).timeout(timeout);
      if (r.exitCode != 0) {
        stderr.writeln('claude saiu com ${r.exitCode}: ${(r.stderr as String).trim()}');
        return null;
      }
      return lerFala(r.stdout as String, midias.keys.toSet());
    } on TimeoutException {
      stderr.writeln('claude demorou demais');
      return null;
    } on Object catch (e) {
      stderr.writeln('falha ao chamar o claude: $e');
      return null;
    }
  }
}


// ---------------------------------------------------------------- APIs gratuitas

/// Extrai o texto da resposta de uma API compatível com a da OpenAI.
String? lerRespostaChat(String corpo) {
  try {
    final j = jsonDecode(corpo) as Map<String, dynamic>;
    final c = ((j['choices'] as List).first as Map<String, dynamic>)['message']['content'];
    return c is String ? c : null;
  } on Object {
    return null;
  }
}

/// Configuração de um serviço gratuito (compatível com a API da OpenAI).
class Servico {
  const Servico(this.url, this.modelo, {this.modeloVisao, this.precisaChave = true, this.espacoEntreChamadas = Duration.zero});
  final String url, modelo;
  final String? modeloVisao;
  final bool precisaChave;

  /// Intervalo mínimo entre duas chamadas (os serviços gratuitos limitam).
  final Duration espacoEntreChamadas;
}

const servicos = <String, Servico>{
  // Sem cadastro nem chave (camada anônima; limite de uma chamada a cada poucos segundos).
  'pollinations': Servico('https://text.pollinations.ai/openai', 'openai',
      precisaChave: false, espacoEntreChamadas: Duration(seconds: 46)),
  // Com chave gratuita (sem cartão): https://console.groq.com/keys
  'groq': Servico('https://api.groq.com/openai/v1/chat/completions', 'llama-3.3-70b-versatile',
      modeloVisao: 'meta-llama/llama-4-scout-17b-16e-instruct'),
  // Com chave gratuita: https://aistudio.google.com/apikey
  'gemini': Servico('https://generativelanguage.googleapis.com/v1beta/openai/chat/completions', 'gemini-2.5-flash-lite',
      modeloVisao: 'gemini-2.5-flash-lite'),
  // Com chave gratuita: https://openrouter.ai/keys
  'openrouter': Servico('https://openrouter.ai/api/v1/chat/completions', 'meta-llama/llama-3.3-70b-instruct:free'),
};

class ModeloHttp extends Modelo {
  ModeloHttp(this.servico, {this.chave = '', String? modelo, this.timeout = const Duration(seconds: 60)})
      : modelo = modelo ?? servico.modelo;
  final Servico servico;
  final String chave, modelo;
  final Duration timeout;

  @override
  Future<Fala?> falar(Persona p, String situacao, List<Linha> contexto,
      {Map<String, String> midias = const {}, String? imagem}) async {
    final ids = midias.keys.toSet();
    // Com imagem: tenta olhar; se o serviço não aceitar, responde só pelo texto.
    if (imagem != null) {
      final r = await _chamar(p, situacao, contexto, midias, imagem, ids);
      if (r.$1) return r.$2;
    }
    return (await _chamar(p, situacao, contexto, midias, null, ids)).$2;
  }

  DateTime _livreEm = DateTime.fromMillisecondsSinceEpoch(0);

  /// Espera a vez (respeitando o limite do serviço) e faz a chamada; se o serviço mandar esperar, espera e tenta uma vez mais.
  Future<(bool, Fala?)> _chamar(Persona p, String situacao, List<Linha> contexto, Map<String, String> midias,
      String? imagem, Set<String> ids) async {
    for (var tentativa = 0; tentativa < 2; tentativa++) {
      final espera = _livreEm.difference(DateTime.now());
      if (!espera.isNegative) await Future<void>.delayed(espera);
      final r = await _uma(p, situacao, contexto, midias, imagem, ids);
      _livreEm = DateTime.now().add(servico.espacoEntreChamadas);
      final seg = _esperar;
      _esperar = null;
      if (seg == null) return r;
      stderr.writeln('serviço de IA pediu para esperar ${seg}s');
      _livreEm = DateTime.now().add(Duration(seconds: seg + 1));
    }
    return (false, null);
  }

  int? _esperar;

  /// (aceitou, fala)
  Future<(bool, Fala?)> _uma(Persona p, String situacao, List<Linha> contexto, Map<String, String> midias,
      String? imagem, Set<String> ids) async {
    final texto = montarPrompt(p, situacao, contexto, midias: midias, imagem: imagem, imagemAnexada: true);
    Object conteudo = texto;
    if (imagem != null) {
      final bytes = await File(imagem).readAsBytes();
      final mime = imagem.endsWith('.png') ? 'image/png' : 'image/jpeg';
      conteudo = [
        {'type': 'text', 'text': texto},
        {'type': 'image_url', 'image_url': {'url': 'data:$mime;base64,${base64Encode(bytes)}'}},
      ];
    }
    final corpo = jsonEncode({
      'model': imagem != null ? (servico.modeloVisao ?? modelo) : modelo,
      'messages': [
        {'role': 'system', 'content': montarSistema(p)},
        {'role': 'user', 'content': conteudo},
      ],
      'max_tokens': 400,
      'temperature': 0.9,
    });
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await http.postUrl(Uri.parse(servico.url));
      req.headers.contentType = ContentType.json;
      if (chave.isNotEmpty) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $chave');
      req.add(utf8.encode(corpo));
      final resp = await req.close().timeout(timeout);
      final txt = await utf8.decodeStream(resp).timeout(timeout);
      if (resp.statusCode == 402 || resp.statusCode == 429) {
        final m = RegExp(r'[Rr]etry after (\d+)').firstMatch(txt) ?? RegExp(r'"retry[^0-9]*(\d+)').firstMatch(txt);
        _esperar = m == null ? 50 : int.parse(m.group(1)!);
        return (false, null);
      }
      if (resp.statusCode != 200) {
        stderr.writeln('serviço de IA respondeu ${resp.statusCode}: ${txt.length > 160 ? txt.substring(0, 160) : txt}');
        return (false, null); // 429 (limite) ou imagem não aceita: quem chamou decide
      }
      final saida = lerRespostaChat(txt);
      return (true, saida == null ? null : lerFala(saida, ids));
    } on Object catch (e) {
      stderr.writeln('falha ao chamar o serviço de IA: $e');
      return (false, null);
    } finally {
      http.close(force: true);
    }
  }
}
