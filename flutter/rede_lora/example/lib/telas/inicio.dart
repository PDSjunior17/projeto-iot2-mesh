// Tela inicial: estado da conexão e lista de conversas.
import 'package:flutter/material.dart';

import '../modelo.dart';
import '../servico.dart';
import '../tema.dart';
import 'conversa.dart';
import 'novo.dart';
import 'perfil.dart';

class TelaInicio extends StatelessWidget {
  const TelaInicio(this.servico, {super.key});
  final Servico servico;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: servico,
        builder: (context, _) {
          final conversas = servico.conversas;
          return Scaffold(
            appBar: AppBar(
              title: const Text('Rede LoRa'),
              actions: [
                IconButton(
                  tooltip: 'Meu perfil e configurações',
                  icon: const Icon(Icons.account_circle_outlined),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TelaPerfil(servico))),
                ),
              ],
            ),
            body: Column(children: [
              FaixaDeConexao(servico),
              Expanded(
                child: !servico.pronto
                    ? const Center(child: CircularProgressIndicator())
                    : conversas.isEmpty
                        ? const _SemConversas()
                        : ListView.separated(
                            itemCount: conversas.length,
                            separatorBuilder: (_, _) => const Divider(indent: 76),
                            itemBuilder: (context, i) => _ItemConversa(servico, conversas[i]),
                          ),
              ),
            ]),
            floatingActionButton: FloatingActionButton(
              tooltip: 'Nova conversa',
              onPressed: () => mostrarNovaConversa(context, servico),
              child: const Icon(Icons.chat_rounded),
            ),
          );
        },
      );
}

/// Faixa no topo: com quem estou ligado, ou o que está acontecendo.
class FaixaDeConexao extends StatelessWidget {
  const FaixaDeConexao(this.servico, {super.key});
  final Servico servico;

  @override
  Widget build(BuildContext context) {
    final conectado = servico.conectado;
    final naFila = servico.dados.mensagens.where((m) => m.minha && m.estado == Estado.fila).length;
    final cor = conectado ? const Color(0xFF1F8A5B) : (servico.conectando ? const Color(0xFF9A7B1F) : const Color(0xFF8A3B32));
    final texto = conectado
        ? 'Ligado ao nó ${servico.nomeDoNo ?? ''}'
        : servico.conectando
            ? 'Procurando um nó por perto…'
            : 'Sem nó ao alcance';
    return Material(
      color: cor,
      child: InkWell(
        onTap: conectado || servico.conectando ? null : servico.reconectar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          child: Row(children: [
            Icon(conectado ? Icons.cell_tower_rounded : Icons.portable_wifi_off_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                naFila > 0 && !conectado ? '$texto · $naFila na fila' : texto,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (servico.conectando)
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            else if (!conectado)
              const Text('TENTAR', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }
}

class _SemConversas extends StatelessWidget {
  const _SemConversas();

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.forum_outlined, size: 72, color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text('Nenhuma conversa ainda', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Toque no botão abaixo para adicionar um contato pelo código dele ou entrar num grupo. '
              'As mensagens viajam por rádio de nó em nó e são guardadas até o destinatário aparecer.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).hintColor),
            ),
          ]),
        ),
      );
}

class _ItemConversa extends StatelessWidget {
  const _ItemConversa(this.servico, this.c);
  final Servico servico;
  final Conversa c;

  @override
  Widget build(BuildContext context) {
    final u = c.ultima;
    final discreto = Theme.of(context).hintColor;
    String previa = 'Toque para escrever';
    if (u != null) {
      previa = u.ilegivel ? 'Mensagem cifrada (sem a chave)' : (u.ehArquivo ? '📎 ${u.texto}' : u.texto);
      if (c.grupo && !u.minha) previa = '${servico.nomeDe(u.remetente)}: $previa';
    }
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Avatar(nome: c.titulo, semente: c.chave.hashCode, grupo: c.grupo),
      title: Row(children: [
        Flexible(child: Text(c.titulo, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
        if (c.cifrada) ...[const SizedBox(width: 4), Icon(Icons.lock_rounded, size: 13, color: discreto)],
      ]),
      subtitle: Row(children: [
        if (u != null && u.minha) ...[IconeEstado(u.estado, tamanho: 15), const SizedBox(width: 3)],
        Expanded(child: Text(previa.replaceAll('\n', ' '), maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]),
      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        if (u != null)
          Text(quandoCurto(u.quando),
              style: TextStyle(fontSize: 12, color: c.naoLidas > 0 ? corDestaque : discreto)),
        const SizedBox(height: 4),
        if (c.naoLidas > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(color: corDestaque, borderRadius: BorderRadius.circular(12)),
            child: Text('${c.naoLidas}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          )
        else
          const SizedBox(height: 18),
      ]),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TelaConversa(servico, c.chave))),
    );
  }
}

/// Relógio (na fila), ✓ (o nó vai transmitir), ✓✓ (o destinatário recebeu).
class IconeEstado extends StatelessWidget {
  const IconeEstado(this.estado, {super.key, this.tamanho = 16, this.cor});
  final Estado estado;
  final double tamanho;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final base = cor ?? Theme.of(context).hintColor;
    final (icone, c, dica) = switch (estado) {
      Estado.fila => (Icons.schedule_rounded, base, 'Esperando um nó'),
      Estado.enviada => (Icons.schedule_send_rounded, base, 'Entregue ao nó'),
      Estado.aceita => (Icons.check_rounded, base, 'A caminho pela rede'),
      Estado.entregue => (Icons.done_all_rounded, const Color(0xFF2E9BE6), 'Entregue'),
      Estado.erro => (Icons.error_outline_rounded, const Color(0xFFD9534F), 'Não foi enviada'),
    };
    return Tooltip(message: dica, child: Icon(icone, size: tamanho, color: c));
  }
}
