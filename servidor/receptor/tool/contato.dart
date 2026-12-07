// Mostra o ID e o código de contato do receptor (criptografia nível 1).
// O código vai em CONTATO_CENTRAL nas estações (estacao_sensor.ino).
//
//   dart run tool/contato.dart
import 'dart:io';

import 'package:receptor_rede_lora/config.dart';
import 'package:receptor_rede_lora/identidade.dart';
import 'package:receptor_rede_lora/nucleo.dart' show hex8;

Future<void> main() async {
  final cfg = Config.carregar();
  final arquivo = cfg.arquivoChave;
  if (arquivo == null) {
    stdout.writeln('Sem criptografia: ARQUIVO_CHAVE não está no .env.');
    stdout.writeln('ID do receptor: ${hex8(cfg.idReceptor)} (use como ID_CENTRAL na estação).');
    stdout.writeln('Para ligar o nível 1: ARQUIVO_CHAVE=estado/chave.hex no .env e rode de novo.');
    return;
  }
  final par = await carregarOuCriarChave(arquivo, log: stdout.writeln);
  stdout.writeln('ID do receptor (vem da chave): ${hex8(par.id)}');
  stdout.writeln('Código de contato (CONTATO_CENTRAL nas estações):');
  stdout.writeln(par.codigo('receptor'));
  final contatos = await lerContatos(cfg.contatos, log: stdout.writeln);
  stdout.writeln('Estações em CONTATOS: ${contatos.isEmpty ? 'nenhuma' : contatos.keys.map(hex8).join(', ')}');
  exit(0);
}
