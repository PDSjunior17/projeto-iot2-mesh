// Quem pode ver o site: um documento /admins/<uid> por conta autorizada.
// Usa a chave de serviço do .env (FIREBASE_CHAVE).
//
//   dart run tool/autorizar.dart                       lista as contas e quem está autorizado
//   dart run tool/autorizar.dart <uid ou e-mail>       autoriza a conta a ver o site
//   dart run tool/autorizar.dart --remover <uid ou e-mail>
import 'dart:convert';
import 'dart:io';

import 'package:receptor_rede_lora/config.dart';
import 'package:receptor_rede_lora/firestore.dart';

Future<void> main(List<String> args) async {
  final cfg = Config.carregar();
  if (cfg.firebaseChave.isEmpty) {
    stderr.writeln('falta FIREBASE_CHAVE no .env');
    exit(2);
  }
  final fs = await Firestore.conectar(cfg.firebaseChave, cfg.firebaseBanco, escopos: const [escopoNuvem]);
  try {
    final contas = await _contas(fs);
    final admins = {for (final d in await fs.listar('admins')) (d['name'] as String).split('/').last};

    if (args.isEmpty) {
      stdout.writeln('Contas do Firebase Authentication (projeto ${fs.projeto}):');
      if (contas.isEmpty) stdout.writeln('  nenhuma: crie em Authentication > Usuários (provedor E-mail/senha)');
      for (final c in contas) {
        stdout.writeln('  ${admins.contains(c.uid) ? '[autorizada]' : '[         ]'} ${c.uid}  ${c.email}');
      }
      final orfaos = admins.difference(contas.map((c) => c.uid).toSet());
      for (final uid in orfaos) {
        stdout.writeln('  [autorizada] $uid  (conta não existe mais)');
      }
      return;
    }

    final remover = args.first == '--remover';
    final alvo = remover ? (args.length > 1 ? args[1] : '') : args.first;
    if (alvo.isEmpty) {
      stderr.writeln('uso: dart run tool/autorizar.dart [--remover] <uid ou e-mail>');
      exit(2);
    }
    final achada = contas.where((c) => c.uid == alvo || c.email.toLowerCase() == alvo.toLowerCase()).toList();
    final uid = achada.isNotEmpty ? achada.first.uid : alvo;
    if (achada.isEmpty && !remover) {
      stderr.writeln('conta "$alvo" não encontrada no Authentication. Confira o UID ou o e-mail.');
      exit(1);
    }
    if (remover) {
      await fs.apagar('admins/$uid');
      stdout.writeln('autorização retirada: $uid');
    } else {
      await fs.atualizar('admins/$uid', {'autorizadoEm': DateTime.now()});
      stdout.writeln('autorizada: $uid (${achada.first.email}). Ela já pode entrar no site.');
    }
  } on ErroFirestore catch (e) {
    stderr.writeln('erro: ${e.mensagem}');
    exit(1);
  } finally {
    fs.fechar();
  }
}

class _Conta {
  _Conta(this.uid, this.email);
  final String uid;
  final String email;
}

/// Lista as contas pela API do Identity Toolkit (Firebase Authentication).
Future<List<_Conta>> _contas(Firestore fs) async {
  final saida = <_Conta>[];
  String? pagina;
  do {
    final url = Uri.https('identitytoolkit.googleapis.com', '/v1/projects/${fs.projeto}/accounts:batchGet', {
      'maxResults': '500',
      if (pagina != null) 'nextPageToken': pagina,
    });
    final r = await fs.cliente.get(url);
    if (r.statusCode != 200) throw ErroFirestore(r.statusCode, r.body);
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    for (final u in (j['users'] as List? ?? [])) {
      final m = u as Map<String, dynamic>;
      saida.add(_Conta(m['localId'] as String, (m['email'] as String?) ?? '(sem e-mail)'));
    }
    pagina = j['nextPageToken'] as String?;
  } while (pagina != null && pagina.isNotEmpty);
  return saida;
}
