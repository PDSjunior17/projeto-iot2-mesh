// Telas da moderação: confirmação de um comando e o painel do moderador.
import 'package:flutter/material.dart';

import '../modelo.dart';
import '../moderacao.dart';
import '../servico.dart';
import '../tema.dart';

/// Pede confirmação e emite o comando assinado.
Future<void> confirmarSancao(BuildContext context, ServicoFeed s, Sancao sancao, String alvo, String pergunta) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Moderação'),
      content: Text('$pergunta\n\nO comando é assinado com a sua chave e vale em todos os aparelhos que o receberem.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: vermelhoX),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Confirmar'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await s.moderar(sancao, alvo);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(s.conectado ? 'Comando enviado.' : 'Comando guardado; sai quando houver um nó.')));
    }
  } on Object catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Não foi possível: $e')));
  }
}

/// Painel do moderador: usuários bloqueados, comandos emitidos e reenvio.
class TelaModeracao extends StatelessWidget {
  const TelaModeracao(this.servico, {super.key});
  final ServicoFeed servico;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: servico,
        builder: (context, _) {
          final s = servico;
          final cores = CoresX(context);
          final bloqueados = [for (final e in s.dados.bloqueios.entries) if (e.value[1] == 1) e.key];
          final emitidas = s.dados.sancoesEmitidas.reversed.toList();
          String rotulo(Map<String, dynamic> c) {
            final sancao = Sancao.daLetra(c['letra'] as String);
            final alvo = c['alvo'] as String;
            return switch (sancao) {
              Sancao.apagarPost => 'Apagou o post $alvo',
              Sancao.apagarComentario => 'Apagou o comentário $alvo',
              Sancao.bloquear => 'Bloqueou ${s.nomeDoAutor(int.parse(alvo, radix: 16))} ($alvo)',
              Sancao.liberar => 'Liberou ${s.nomeDoAutor(int.parse(alvo, radix: 16))} ($alvo)',
              null => alvo,
            };
          }

          return Scaffold(
            appBar: AppBar(title: const Text('Moderação', style: TextStyle(fontWeight: FontWeight.w800)), centerTitle: false),
            body: ListView(children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Segure um post no feed (ou um comentário) para apagar para todos. Para bloquear alguém, '
                  'use o menu do post dela. Aparelhos sem rádio na hora perdem o comando: use "Reenviar".',
                  style: TextStyle(color: cores.discreto),
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text('Usuários bloqueados', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: cores.texto)),
              ),
              if (bloqueados.isEmpty)
                Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: Text('Ninguém bloqueado.', style: TextStyle(color: cores.discreto))),
              for (final id in bloqueados)
                ListTile(
                  title: Text(s.nomeDoAutor(id)),
                  subtitle: Text('ID ${hex8(id)}'),
                  trailing: OutlinedButton(
                    onPressed: () => confirmarSancao(context, s, Sancao.liberar, hex8(id), 'Liberar ${s.nomeDoAutor(id)}?'),
                    child: const Text('Liberar'),
                  ),
                ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(children: [
                  Expanded(child: Text('Comandos emitidos', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: cores.texto))),
                  OutlinedButton(
                    onPressed: emitidas.isEmpty
                        ? null
                        : () async {
                            final m = ScaffoldMessenger.of(context);
                            if (!s.conectado) {
                              m.showSnackBar(const SnackBar(content: Text('Sem nó ao alcance: ligue-se a um nó primeiro.')));
                              return;
                            }
                            final n = await s.reenviarSancoes();
                            m.showSnackBar(SnackBar(content: Text('$n comandos reenviados.')));
                          },
                    child: const Text('Reenviar'),
                  ),
                ]),
              ),
              if (emitidas.isEmpty)
                Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: Text('Nenhum comando ainda.', style: TextStyle(color: cores.discreto))),
              for (final c in emitidas)
                ListTile(
                  dense: true,
                  leading: Icon(c['enviada'] == true ? Icons.check_circle_rounded : Icons.schedule_rounded,
                      color: c['enviada'] == true ? const Color(0xFF00BA7C) : cores.discreto, size: 20),
                  title: Text(rotulo(c)),
                  subtitle: Text(c['enviada'] == true ? 'Enviado ao nó' : 'Esperando um nó'),
                ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.key_off_outlined),
                title: const Text('Remover a chave do moderador deste aparelho'),
                onTap: () async {
                  await s.removerModerador();
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ]),
          );
        },
      );
}
