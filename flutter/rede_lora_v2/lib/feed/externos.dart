// Tudo que depende do aparelho ou da internet fica atrás destas interfaces,
// para os testes trocarem por versões falsas.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_compress/video_compress.dart';

import '../comum/arquivos.dart';

// ------------------------------------------------------------ conectividade

enum TipoInternet { nenhuma, wifi, celular }

abstract class Conectividade {
  Future<TipoInternet> agora();
  Stream<TipoInternet> get mudancas;
}

class ConectividadeReal extends Conectividade {
  static TipoInternet _tipo(List<ConnectivityResult> r) {
    if (r.contains(ConnectivityResult.wifi) || r.contains(ConnectivityResult.ethernet)) return TipoInternet.wifi;
    if (r.contains(ConnectivityResult.mobile) || r.contains(ConnectivityResult.vpn) || r.contains(ConnectivityResult.other)) {
      return TipoInternet.celular;
    }
    return TipoInternet.nenhuma;
  }

  @override
  Future<TipoInternet> agora() async => _tipo(await Connectivity().checkConnectivity());
  @override
  Stream<TipoInternet> get mudancas => Connectivity().onConnectivityChanged.map(_tipo);
}

// ------------------------------------------------------------------ compressão

/// Limites das mídias do feed. Ajuste aqui depois de testar no aparelho.
class LimitesMidia {
  static const int ladoMaximoImagem = 1280; // pixels no lado maior
  static const int qualidadeImagem = 70; // JPEG, 0 a 100
  static const int duracaoMaximaVideo = 30; // segundos
  static const int ladoAvatar = 256; // pixels no lado menor
  static const int tamanhoMaximoFinal = 12 * 1024 * 1024; // bytes, depois de comprimir
}

class MidiaRecusada implements Exception {
  MidiaRecusada(this.motivo);
  final String motivo;
  @override
  String toString() => motivo;
}

/// Resultado: o arquivo já comprimido e os tamanhos, para mostrar a economia.
class MidiaPronta {
  MidiaPronta(this.caminho, this.tamanhoOriginal, this.tamanhoFinal);
  final String caminho;
  final int tamanhoOriginal, tamanhoFinal;
}

abstract class CompressorMidia {
  /// Reduz a foto/vídeo [origem]. Lança [MidiaRecusada] se não servir para o feed.
  Future<MidiaPronta> comprimir(String origem);

  /// Reduz uma foto de perfil (lado menor de 256 px, JPEG).
  Future<MidiaPronta> avatar(String origem);
}

class CompressorReal extends CompressorMidia {
  @override
  Future<MidiaPronta> avatar(String origem) async {
    if (tipoDe(origem) != TipoArquivo.imagem) throw MidiaRecusada('A foto de perfil precisa ser uma imagem.');
    final tam = await File(origem).length();
    final saida = '${(await getTemporaryDirectory()).path}/avatar-${DateTime.now().microsecondsSinceEpoch}.jpg';
    final r = await FlutterImageCompress.compressAndGetFile(
      origem,
      saida,
      minWidth: LimitesMidia.ladoAvatar,
      minHeight: LimitesMidia.ladoAvatar,
      quality: 75,
      format: CompressFormat.jpeg,
      keepExif: false,
    );
    if (r == null) throw MidiaRecusada('Não foi possível reduzir a foto.');
    return MidiaPronta(r.path, tam, await File(r.path).length());
  }

  @override
  Future<MidiaPronta> comprimir(String origem) async {
    final tipo = tipoDe(origem);
    final tam = await File(origem).length();
    final tmp = (await getTemporaryDirectory()).path;
    final id = DateTime.now().microsecondsSinceEpoch;
    String saida;
    switch (tipo) {
      case TipoArquivo.imagem:
        saida = '$tmp/img-$id.jpg';
        final r = await FlutterImageCompress.compressAndGetFile(
          origem,
          saida,
          minWidth: LimitesMidia.ladoMaximoImagem,
          minHeight: LimitesMidia.ladoMaximoImagem,
          quality: LimitesMidia.qualidadeImagem,
          format: CompressFormat.jpeg,
          keepExif: false,
        );
        if (r == null) throw MidiaRecusada('Não foi possível comprimir a imagem.');
        saida = r.path;
      case TipoArquivo.video:
        final info = await VideoCompress.getMediaInfo(origem);
        final duracao = (info.duration ?? 0) / 1000;
        if (duracao > LimitesMidia.duracaoMaximaVideo) {
          throw MidiaRecusada('O vídeo tem ${duracao.round()} s; o limite é ${LimitesMidia.duracaoMaximaVideo} s.');
        }
        final r = await VideoCompress.compressVideo(
          origem,
          quality: VideoQuality.Res960x540Quality,
          frameRate: 24,
          includeAudio: true,
          deleteOrigin: false,
        );
        if (r?.path == null) throw MidiaRecusada('Não foi possível comprimir o vídeo.');
        saida = r!.path!;
      case TipoArquivo.outro:
        throw MidiaRecusada('O feed aceita só fotos e vídeos curtos.');
    }
    final fim = await File(saida).length();
    if (fim > LimitesMidia.tamanhoMaximoFinal) {
      throw MidiaRecusada('Mesmo comprimido, o arquivo tem ${(fim / 1048576).toStringAsFixed(1)} MB (limite 12 MB).');
    }
    // Se a "compressão" não ajudou (foto já pequena), manda a original.
    if (tipo == TipoArquivo.imagem && fim >= tam) return MidiaPronta(origem, tam, tam);
    return MidiaPronta(saida, tam, fim);
  }
}

// ------------------------------------------------------------------ descoberta

/// Endereço do servidor de arquivos, anunciado por MQTT (mensagem retida).
class AnuncioServidor {
  AnuncioServidor(this.url, this.token);
  final String url, token;

  static AnuncioServidor? ler(List<int> carga) {
    try {
      final j = jsonDecode(utf8.decode(carga));
      if (j is! Map || j['url'] is! String || (j['url'] as String).isEmpty) return null;
      final url = (j['url'] as String).trim().replaceAll(RegExp(r'/+$'), '');
      if (!url.startsWith('http://') && !url.startsWith('https://')) return null;
      return AnuncioServidor(url, (j['token'] as String?) ?? '');
    } on Object {
      return null;
    }
  }
}

class ConfigMqtt {
  const ConfigMqtt(this.servidor, this.porta, this.usuario, this.senha, this.rede);
  final String servidor, usuario, senha, rede;
  final int porta;
  bool get completa => servidor.isNotEmpty && usuario.isNotEmpty;
  String get topico => 'redelora/$rede/arquivos';
}

abstract class Descoberta {
  /// Começa a escutar o anúncio; cada novo endereço sai em [anuncios].
  Future<void> iniciar(ConfigMqtt config);
  Future<void> parar();
  Stream<AnuncioServidor> get anuncios;
  bool get conectada;
}

class DescobertaMqtt extends Descoberta {
  final _saida = StreamController<AnuncioServidor>.broadcast();
  MqttServerClient? _cliente;
  StreamSubscription? _sub;

  @override
  Stream<AnuncioServidor> get anuncios => _saida.stream;
  @override
  bool get conectada => _cliente?.connectionStatus?.state == MqttConnectionState.connected;

  @override
  Future<void> iniciar(ConfigMqtt config) async {
    await parar();
    if (!config.completa) return;
    final c = MqttServerClient.withPort(config.servidor, 'rl-feed-${DateTime.now().microsecondsSinceEpoch}', config.porta)
      ..secure = true
      ..securityContext = SecurityContext.defaultContext
      ..keepAlivePeriod = 30
      ..autoReconnect = true
      ..resubscribeOnAutoReconnect = true
      ..logging(on: false)
      ..setProtocolV311();
    _cliente = c;
    try {
      await c.connect(config.usuario, config.senha);
    } on Object {
      c.disconnect();
      _cliente = null;
      rethrow;
    }
    _sub = c.updates?.listen((lote) {
      for (final m in lote) {
        final a = AnuncioServidor.ler((m.payload as MqttPublishMessage).payload.message);
        if (a != null) _saida.add(a);
      }
    });
    c.subscribe(config.topico, MqttQos.atLeastOnce);
  }

  @override
  Future<void> parar() async {
    await _sub?.cancel();
    _sub = null;
    _cliente?.disconnect();
    _cliente = null;
  }
}

/// Testa se o servidor responde (GET /saude) antes de adotar o endereço.
Future<bool> servidorResponde(String url) async {
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final req = await http.getUrl(Uri.parse('$url/saude'));
    final resp = await req.close().timeout(const Duration(seconds: 8));
    await resp.drain<void>();
    return resp.statusCode == 200;
  } on Object {
    return false;
  } finally {
    http.close(force: true);
  }
}
