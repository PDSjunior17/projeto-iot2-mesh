// O aplicativo: duas telas principais (Conversas e Feed) com a mesma conexão ao nó.
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'comum/identidade.dart';
import 'comum/rede.dart';
import 'conversas/modelo.dart' as conv;
import 'conversas/servico.dart';
import 'conversas/telas/inicio.dart';
import 'feed/modelo.dart' as fd;
import 'feed/servico.dart';
import 'feed/telas/feed.dart';
import 'feed/tema.dart';

/// Monta os serviços e abre o aplicativo. [admin]: a versão do moderador, que pede a chave de assinatura.
Future<void> iniciarApp({bool admin = false}) async {
  WidgetsFlutterBinding.ensureInitialized();
  // REDE_LORA_DADOS=<pasta> usa outra pasta de dados (dois perfis no mesmo computador).
  final outra = Platform.environment['REDE_LORA_DADOS'];
  final pasta = outra != null && outra.isNotEmpty ? Directory(outra) : await getApplicationSupportDirectory();
  await pasta.create(recursive: true);
  String caminho(String nome) => '${pasta.path}${Platform.pathSeparator}$nome';
  final rede = RedeBle(); // uma só conexão para as duas telas
  final identidade = Identidade(caminho('identidade.json'));
  final feed = ServicoFeed(rede, fd.ArmazenamentoArquivo(caminho('feed.json')), pastaArquivos: caminho('midias'), identidade: identidade);
  final conversas =
      Servico(rede, conv.ArmazenamentoArquivo(caminho('rede_lora.json')), pastaArquivos: caminho('arquivos'), identidade: identidade);
  // As conversas usam o servidor que o feed descobre por MQTT: ninguém digita endereço.
  conversas.servidorAutomatico = () => (feed.dados.servidorArquivos, feed.dados.tokenArquivos);
  runApp(Aplicativo(conversas, feed, admin: admin));
  await feed.iniciar();
  await conversas.iniciar();
}

class Aplicativo extends StatelessWidget {
  const Aplicativo(this.conversas, this.feed, {super.key, this.admin = false});
  final Servico conversas;
  final ServicoFeed feed;
  final bool admin;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: admin ? 'Rede LoRa Admin' : 'Rede LoRa',
        debugShowCheckedModeBanner: false,
        theme: tema(Brightness.light),
        darkTheme: tema(Brightness.dark),
        home: Principal(conversas, feed, admin: admin),
      );
}

/// As duas abas, com o menu de baixo no estilo do X (só ícones).
class Principal extends StatefulWidget {
  const Principal(this.conversas, this.feed, {super.key, this.admin = false});
  final Servico conversas;
  final ServicoFeed feed;
  final bool admin;

  @override
  State<Principal> createState() => _PrincipalState();
}

class _PrincipalState extends State<Principal> {
  int _aba = 1; // abre no feed
  String _ultimoNome = '';

  @override
  void initState() {
    super.initState();
    widget.feed.addListener(_sincronizar);
    widget.conversas.addListener(_sincronizar);
    if (widget.admin) WidgetsBinding.instance.addPostFrameCallback((_) => _pedirChave());
  }

  @override
  void dispose() {
    widget.feed.removeListener(_sincronizar);
    widget.conversas.removeListener(_sincronizar);
    super.dispose();
  }

  /// O nome vale para as duas telas: o que mudou por último vence.
  void _sincronizar() {
    final f = widget.feed, c = widget.conversas;
    if (!f.pronto || !c.pronto) return;
    final nf = f.dados.meuNome, nc = c.dados.meuNome;
    if (nf != nc) {
      if (nf != _ultimoNome) {
        c.salvarPerfil(nome: nf);
      } else {
        f.salvarPerfil(nome: nc);
      }
    }
    _ultimoNome = f.dados.meuNome;
  }

  Future<void> _pedirChave() async {
    // Espera o serviço carregar os dados para saber se já há uma chave.
    while (mounted && !widget.feed.pronto) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    if (!mounted || widget.feed.ehModerador) return;
    String? erro;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Chave do moderador'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Escolha o arquivo com a chave privada de moderação (moderador_semente.hex). '
                'Ele fica guardado neste aparelho; o arquivo escolhido não é alterado.'),
            if (erro != null) ...[
              const SizedBox(height: 12),
              Text(erro!, style: const TextStyle(color: vermelhoX)),
            ],
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Agora não')),
            FilledButton.icon(
              icon: const Icon(Icons.folder_open_rounded, size: 18),
              label: const Text('Escolher arquivo'),
              onPressed: () async {
                final r = await FilePicker.pickFiles();
                if (r.isEmpty) return; // cancelou o explorador
                final arq = r.first;
                String texto = '';
                try {
                  final bytes = await File(arq.path!).readAsBytes();
                  if (bytes.length <= 4096) texto = utf8.decode(bytes, allowMalformed: true);
                } on Object {
                  // arquivo ilegível: cai na mensagem de erro abaixo
                }
                final ok = await widget.feed.definirModerador(texto);
                if (!ctx.mounted) return;
                if (ok) {
                  Navigator.pop(ctx);
                } else {
                  setSt(() => erro = 'Esse arquivo não tem a chave do moderador (ou é de outra chave). Escolha o moderador_semente.hex.');
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cores = CoresX(context);
    Widget icone(IconData normal, IconData cheio, bool ativo, {int? badge}) => Badge(
          isLabelVisible: badge != null && badge > 0,
          label: Text('$badge'),
          child: Icon(ativo ? cheio : normal, size: 27, color: ativo ? cores.texto : cores.discreto),
        );
    return ListenableBuilder(
      listenable: widget.conversas,
      builder: (context, _) {
        final naoLidas = widget.conversas.conversas.fold<int>(0, (a, c) => a + c.naoLidas);
        return Scaffold(
          body: IndexedStack(index: _aba, children: [TelaInicio(widget.conversas), TelaFeed(widget.feed)]),
          bottomNavigationBar: Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: cores.borda))),
            child: NavigationBar(
              height: 56,
              backgroundColor: cores.fundo,
              surfaceTintColor: Colors.transparent,
              indicatorColor: Colors.transparent,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
              selectedIndex: _aba,
              onDestinationSelected: (i) => setState(() => _aba = i),
              destinations: [
                NavigationDestination(
                    tooltip: 'Conversas',
                    icon: icone(Icons.mail_outline_rounded, Icons.mail_rounded, _aba == 0, badge: naoLidas),
                    label: 'Conversas'),
                NavigationDestination(tooltip: 'Feed', icon: icone(Icons.home_outlined, Icons.home_rounded, _aba == 1), label: 'Feed'),
              ],
            ),
          ),
        );
      },
    );
  }
}
