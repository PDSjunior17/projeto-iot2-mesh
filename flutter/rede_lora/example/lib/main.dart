// Aplicativo de mensagens da rede LoRa.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'modelo.dart';
import 'rede.dart';
import 'servico.dart';
import 'telas/inicio.dart';
import 'tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // REDE_LORA_DADOS=<pasta> usa outra pasta de dados: permite abrir dois perfis
  // no mesmo computador (por exemplo, para testar uma conversa entre eles).
  final outra = Platform.environment['REDE_LORA_DADOS'];
  final pasta = outra != null && outra.isNotEmpty ? Directory(outra) : await getApplicationSupportDirectory();
  await pasta.create(recursive: true);
  final servico = Servico(
    RedeBle(),
    ArmazenamentoArquivo('${pasta.path}${Platform.pathSeparator}rede_lora.json'),
    pastaArquivos: '${pasta.path}${Platform.pathSeparator}arquivos',
  );
  runApp(Aplicativo(servico));
  await servico.iniciar();
}

class Aplicativo extends StatelessWidget {
  const Aplicativo(this.servico, {super.key});
  final Servico servico;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Rede LoRa',
        debugShowCheckedModeBanner: false,
        theme: tema(Brightness.light),
        darkTheme: tema(Brightness.dark),
        home: TelaInicio(servico),
      );
}
