// Lógica do receptor, sem rede: recebe os pacotes que os nós de internet
// publicam, monta as mensagens endereçadas a ele e devolve a confirmação (ACK).
import 'dart:convert';
import 'dart:typed_data';

import 'package:rede_lora/src/compressao.dart';
import 'package:rede_lora/src/cripto.dart';
import 'package:rede_lora/src/fragmentacao.dart';
import 'package:rede_lora/src/protocolo.dart';

/// Uma mensagem recebida de uma estação.
class Recebida {
  Recebida({required this.msgId, required this.remetente, required this.texto, required this.cifrada, required this.ilegivel})
      : valores = ilegivel ? const {} : lerValores(texto);
  final int msgId;
  final int remetente;
  final String texto;
  final bool cifrada;
  final bool ilegivel;

  /// Preenchido quando o texto é uma leitura ("T=23.5;U=61.0").
  final Map<String, double> valores;
  bool get ehLeitura => valores.isNotEmpty;
}

/// O que fazer com um pacote: gravar [nova] (se houver) e publicar [ack] (se houver).
class Resultado {
  const Resultado({this.nova, this.ack});
  final Recebida? nova;
  final Uint8List? ack;
}

/// "T=23.5;U=61.0" -> {T: 23.5, U: 61.0}. Devolve vazio se alguma parte não for chave=número.
Map<String, double> lerValores(String texto) {
  final saida = <String, double>{};
  for (final parte in texto.trim().split(';')) {
    final i = parte.indexOf('=');
    if (i <= 0) return const {};
    final chave = parte.substring(0, i).trim();
    final valor = double.tryParse(parte.substring(i + 1).trim());
    if (valor == null || !valor.isFinite || !RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,15}$').hasMatch(chave)) return const {};
    saida[chave] = valor;
  }
  return saida;
}

String hex8(int v) => v.toRadixString(16).toUpperCase().padLeft(8, '0');

/// No servidor MQTT cada publicação é `id_do_no(4) pacote`.
Uint8List envelopar(int idNo, List<int> pacote) =>
    Uint8List.fromList([idNo & 0xFF, (idNo >> 8) & 0xFF, (idNo >> 16) & 0xFF, (idNo >> 24) & 0xFF, ...pacote]);

class Receptor {
  Receptor({required this.id, this.identidade, Map<int, List<int>>? contatos, this.exigirCriptografia = false})
      : contatos = contatos ?? {};

  /// ID de usuário do receptor na rede.
  final int id;
  final ParDeChaves? identidade;

  /// Chave pública de cada estação (ID -> chave), para decifrar e autenticar.
  final Map<int, List<int>> contatos;
  final bool exigirCriptografia;

  final _remontador = Remontador();
  final _vistas = <int>[];

  /// Faz a mensagem ser tratada como nova de novo (a gravação falhou).
  void esquecer(int msgId) => _vistas.remove(msgId);

  /// Trata um pacote da rede (já sem os 4 bytes do ID do nó).
  Future<Resultado> tratar(List<int> bruto, [DateTime? agora]) async {
    final p = Pacote.decodificar(bruto);
    if (p == null) return const Resultado();
    _remontador.limpar(const Duration(minutes: 10), agora);
    final mc = _remontador.alimentar(p, agora);
    if (mc == null) return const Resultado();
    final env = mc.env;
    // Só o que é para este receptor. Grupos não têm confirmação.
    if (env.destino != id || env.flags & Flags.grupo != 0) return const Resultado();

    final ack = Pacote(idi: Idi.ack, msgId: env.msgId).codificar();
    // Repetida (reenvio do nó): só confirma de novo.
    if (_vistas.contains(env.msgId)) return Resultado(ack: ack);

    final cifrada = env.flags & Flags.nivel1 != 0;
    Uint8List? dados = mc.dados;
    if (cifrada) {
      final chave = contatos[env.remetente];
      dados = identidade == null || chave == null
          ? null
          : await decifrar(identidade!, chave, env.remetente, env.destino, env.flags, mc.dados);
    }
    if (dados != null && env.flags & Flags.comprimido != 0) {
      try {
        dados = descomprimir(dados);
      } on FormatException {
        return const Resultado(); // não confirma: o nó reenvia depois
      }
    }
    _vistas.add(env.msgId);
    if (_vistas.length > 512) _vistas.removeAt(0);
    // Em claro com a criptografia exigida: confirma (reenviar não adianta) e descarta.
    if (exigirCriptografia && !cifrada) return Resultado(ack: ack);
    // Aviso de arquivo (IDI 3) não é leitura: confirma e ignora.
    if (mc.idi == Idi.ipfs) return Resultado(ack: ack);

    return Resultado(
      ack: ack,
      nova: Recebida(
        msgId: env.msgId,
        remetente: env.remetente,
        texto: dados == null ? '' : utf8.decode(dados, allowMalformed: true),
        cifrada: cifrada,
        ilegivel: dados == null,
      ),
    );
  }
}
