// Feed público da rede LoRa.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'modelo.dart';
import 'rede.dart';
import 'servico.dart';
import 'telas/feed.dart';
import 'tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final pasta = await getApplicationSupportDirectory();
  await pasta.create(recursive: true);
  final servico = ServicoFeed(
    RedeBle(),
    ArmazenamentoArquivo('${pasta.path}${Platform.pathSeparator}feed.json'),
    pastaArquivos: '${pasta.path}${Platform.pathSeparator}midias',
  );
  runApp(Aplicativo(servico));
  await servico.iniciar();
}

class Aplicativo extends StatelessWidget {
  const Aplicativo(this.servico, {super.key});
  final ServicoFeed servico;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Rede LoRa Feed',
        debugShowCheckedModeBanner: false,
        theme: tema(Brightness.light),
        darkTheme: tema(Brightness.dark),
        home: TelaFeed(servico),
      );
}
