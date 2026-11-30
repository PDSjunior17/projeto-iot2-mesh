// Uma conversa: balões, estado de cada mensagem e a caixa de texto.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rede_lora/rede_lora.dart' show lerCodigoDeContato;

import '../arquivos.dart';
import '../modelo.dart';
import '../servico.dart';
import '../tema.dart';
import 'arquivo.dart';
import 'inicio.dart';

class TelaConversa extends StatefulWidget {
  const TelaConversa(this.servico, this.conversa, {super.key});
  final Servico servico;
  final String conversa;

  @override
  State<TelaConversa> createState() => _TelaConversaState();
}

class _TelaConversaState extends State<TelaConversa> {
  final _texto = TextEditingController();
  final _foco = FocusNode();
  bool _ocupado = false;

  Servico get s => widget.servico;
  bool get _grupo => widget.conversa.startsWith('g:');
  int get _id => int.parse(widget.conversa.substring(2), radix: 16);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => s.abrir(widget.conversa));
  }

  @override
  void dispose() {
    _texto.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _avisar(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _enviar() async {
    final t = _texto.text;
    if (t.trim().isEmpty) return;
    _texto.clear();
    _foco.requestFocus();
    await s.enviarTexto(widget.conversa, t);
  }

  Future<void> _anexar() async {
    if (!s.temServidorDeArquivos) {
      _avisar('Configure o servidor de arquivos no seu perfil para enviar arquivos.');
      return;
    }
    final escolha = await FilePicker.pickFiles();
    final caminho = escolha.isEmpty ? null : escolha.first.path;
    if (caminho == null) return;
    setState(() => _ocupado = true);
    try {
      await s.enviarArquivo(widget.conversa, caminho);
    } on Object catch (e) {
      if (mounted) _avisar('Não foi possível enviar o arquivo: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// Baixa o arquivo (se ainda não estiver no aparelho) e mostra na tela.
  Future<void> _abrirArquivo(Mensagem m) async {
    var caminho = m.caminhoArquivo;
    if (caminho == null || !File(caminho).existsSync()) {
      if (!s.temServidorDeArquivos) {
        _avisar('Configure o servidor de arquivos no seu perfil para baixar.');
        return;
      }
      setState(() => _ocupado = true);
      try {
        caminho = await s.baixarArquivo(m);
      } on Object catch (e) {
        if (mounted) _avisar('Não foi possível baixar: $e');
        return;
      } finally {
        if (mounted) setState(() => _ocupado = false);
      }
    }
    if (!mounted) return;
    await Navigator.push(
        context, MaterialPageRoute<void>(builder: (_) => TelaArquivo(caminho: caminho!, nome: m.nomeArquivo ?? m.texto)));
  }

  Future<void> _menu(String acao) async {
    if (acao == 'renomear') {
      final c = TextEditingController(text: s.dados.contatos[_id]?.nome ?? '');
      final nome = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Nome do contato'),
          content: TextField(controller: c, autofocus: true, onSubmitted: (v) => Navigator.pop(ctx, v)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Salvar')),
          ],
        ),
      );
      if (nome != null) await s.renomearContato(_id, nome);
    } else if (acao == 'apagar') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_grupo ? 'Sair do grupo?' : 'Apagar a conversa?'),
          content: Text(_grupo
              ? 'As mensagens deste grupo serão apagadas deste aparelho.'
              : 'O contato e as mensagens serão apagados deste aparelho.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_grupo ? 'Sair' : 'Apagar')),
          ],
        ),
      );
      if (ok == true && mounted) {
        s.abrir(null);
        Navigator.pop(context);
        await s.apagarConversa(widget.conversa);
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final cores = CoresConversa(context);
          final contato = _grupo ? null : s.dados.contatos[_id];
          final grupo = _grupo ? s.dados.grupos[_id] : null;
          final titulo = grupo?.nome ?? contato?.nome ?? 'ID ${hex8(_id)}';
          final cifrada = grupo?.privado ?? contato?.cifrado ?? false;
          final sub = _grupo
              ? (cifrada ? 'Grupo privado · cifrado' : 'Grupo público · sem criptografia')
              : (cifrada ? 'Cifrada de ponta a ponta' : 'Sem criptografia · ID ${hex8(_id)}');
          final msgs = s.mensagensDe(widget.conversa);
          return PopScope(
            onPopInvokedWithResult: (_, _) => s.abrir(null),
            child: Scaffold(
              backgroundColor: cores.fundo,
              appBar: AppBar(
                titleSpacing: 0,
                title: Row(children: [
                  Avatar(nome: titulo, semente: widget.conversa.hashCode, grupo: _grupo, raio: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(titulo, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      Row(children: [
                        Icon(cifrada ? Icons.lock_rounded : Icons.lock_open_rounded, size: 11, color: Colors.white70),
                        const SizedBox(width: 3),
                        Flexible(
                            child: Text(sub, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.white70))),
                      ]),
                    ]),
                  ),
                ]),
                actions: [
                  PopupMenuButton<String>(
                    onSelected: _menu,
                    itemBuilder: (_) => [
                      if (!_grupo) const PopupMenuItem(value: 'renomear', child: Text('Renomear contato')),
                      PopupMenuItem(value: 'apagar', child: Text(_grupo ? 'Sair do grupo' : 'Apagar conversa')),
                    ],
                  ),
                ],
              ),
              body: Column(children: [
                if (!s.conectado) FaixaDeConexao(s),
                if (_ocupado) const LinearProgressIndicator(minHeight: 2),
                Expanded(
                  child: msgs.isEmpty
                      ? Center(
                          child: _Aviso(cifrada
                              ? 'As mensagens desta conversa são cifradas de ponta a ponta: só vocês leem.'
                              : _grupo
                                  ? 'Grupo público: qualquer pessoa com o ID do grupo lê as mensagens.'
                                  : 'Este contato não tem chave: as mensagens vão sem criptografia.'))
                      : ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          itemCount: msgs.length,
                          itemBuilder: (context, i) {
                            final m = msgs[msgs.length - 1 - i];
                            final anterior = i + 1 < msgs.length ? msgs[msgs.length - 2 - i] : null;
                            final novoDia = anterior == null || dia(anterior.quando) != dia(m.quando);
                            return Column(children: [
                              if (novoDia) _Aviso(dia(m.quando)),
                              _Balao(
                                s,
                                m,
                                mostrarNome: _grupo && !m.minha && (novoDia || anterior.remetente != m.remetente || anterior.minha),
                                aoTocarArquivo: () => _abrirArquivo(m),
                              ),
                            ]);
                          },
                        ),
                ),
                _Compositor(texto: _texto, foco: _foco, aoEnviar: _enviar, aoAnexar: _ocupado ? null : _anexar),
              ]),
            ),
          );
        },
      );
}

class _Aviso extends StatelessWidget {
  const _Aviso(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) {
    final cores = CoresConversa(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 32),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: cores.escuro ? const Color(0xFF1C2A2D) : const Color(0xFFFFF6D6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(texto, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: cores.texto.withValues(alpha: 0.75))),
    );
  }
}

class _Balao extends StatelessWidget {
  const _Balao(this.s, this.m, {required this.mostrarNome, required this.aoTocarArquivo});
  final Servico s;
  final Mensagem m;
  final bool mostrarNome;
  final VoidCallback aoTocarArquivo;

  @override
  Widget build(BuildContext context) {
    final cores = CoresConversa(context);
    final codigo = !m.minha && !m.ilegivel ? lerCodigoDeContato(m.texto) : null;
    final raio = const Radius.circular(14), ponta = const Radius.circular(3);
    Widget corpo;
    if (m.ilegivel) {
      corpo = Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.lock_rounded, size: 16, color: cores.discreto),
        const SizedBox(width: 6),
        Flexible(
          child: Text('Mensagem cifrada. Adicione o código de contato de quem enviou para ler as próximas.',
              style: TextStyle(color: cores.discreto, fontStyle: FontStyle.italic, fontSize: 14)),
        ),
      ]);
    } else if (m.ehArquivo) {
      final baixado = m.caminhoArquivo != null;
      final noAparelho = baixado && File(m.caminhoArquivo!).existsSync();
      final miniatura = noAparelho && tipoDe(m.caminhoArquivo!) == TipoArquivo.imagem;
      corpo = InkWell(
        onTap: aoTocarArquivo,
        child: miniatura
            ? ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(File(m.caminhoArquivo!),
                    width: 220, height: 160, fit: BoxFit.cover, cacheWidth: 440,
                    errorBuilder: (_, _, _) => const SizedBox(width: 220, height: 60, child: Center(child: Icon(Icons.broken_image_rounded)))),
              )
            : Row(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: corDestaque,
            child: Icon(m.minha || baixado ? Icons.insert_drive_file_rounded : Icons.download_rounded, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.texto.isEmpty ? 'Arquivo' : m.texto, style: TextStyle(color: cores.texto, fontWeight: FontWeight.w600)),
              Text(m.minha ? 'Arquivo enviado' : (baixado ? 'Toque para abrir' : 'Toque para baixar'),
                  style: TextStyle(color: cores.discreto, fontSize: 12)),
            ]),
          ),
        ]),
      );
    } else if (codigo != null) {
      corpo = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.qr_code_2_rounded, size: 18, color: corDestaque),
          const SizedBox(width: 6),
          Flexible(child: Text('Código de contato${codigo.nome.isEmpty ? '' : ' de ${codigo.nome}'}', style: TextStyle(color: cores.texto, fontWeight: FontWeight.w600))),
        ]),
        TextButton(
          onPressed: () async {
            final c = await s.adicionarPorCodigo(m.texto);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(c == null ? 'Código inválido' : 'Conversa com ${c.nome} agora é cifrada')));
            }
          },
          child: const Text('SALVAR CHAVE E CIFRAR A CONVERSA'),
        ),
      ]);
    } else {
      corpo = SelectableText(m.texto, style: TextStyle(color: cores.texto, fontSize: 15.5, height: 1.3));
    }
    return Align(
      alignment: m.minha ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () async {
          if (m.minha && m.estado == Estado.erro) {
            await s.reenviar(m);
          } else if (m.texto.isNotEmpty) {
            await Clipboard.setData(ClipboardData(text: m.texto));
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copiado')));
          }
        },
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 5),
          decoration: BoxDecoration(
            color: m.minha ? cores.minha : cores.dela,
            borderRadius: BorderRadius.only(
                topLeft: raio, topRight: raio, bottomLeft: m.minha ? raio : ponta, bottomRight: m.minha ? ponta : raio),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 1, offset: const Offset(0, 1))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            if (mostrarNome)
              Align(
                alignment: Alignment.centerLeft,
                widthFactor: 1,
                child: Text(s.nomeDe(m.remetente),
                    style: const TextStyle(color: corDestaque, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            Align(alignment: Alignment.centerLeft, widthFactor: 1, child: corpo),
            const SizedBox(height: 2),
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (m.cifrada && !m.ilegivel) ...[Icon(Icons.lock_rounded, size: 10, color: cores.discreto), const SizedBox(width: 3)],
              Text(hora(m.quando), style: TextStyle(fontSize: 11, color: cores.discreto)),
              if (m.minha) ...[const SizedBox(width: 4), IconeEstado(m.estado, tamanho: 15, cor: cores.discreto)],
            ]),
            if (m.minha && m.estado == Estado.erro)
              Text('Não enviada. Segure para tentar de novo.', style: TextStyle(fontSize: 11, color: Colors.red.shade400)),
          ]),
        ),
      ),
    );
  }
}

class _Compositor extends StatelessWidget {
  const _Compositor({required this.texto, required this.foco, required this.aoEnviar, required this.aoAnexar});
  final TextEditingController texto;
  final FocusNode foco;
  final VoidCallback aoEnviar;
  final VoidCallback? aoAnexar;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: TextField(
                controller: texto,
                focusNode: foco,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => aoEnviar(),
                decoration: InputDecoration(
                  hintText: 'Mensagem',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  suffixIcon: IconButton(tooltip: 'Enviar arquivo', icon: const Icon(Icons.attach_file_rounded), onPressed: aoAnexar),
                ),
              ),
            ),
            const SizedBox(width: 6),
            FloatingActionButton(mini: true, elevation: 1, tooltip: 'Enviar', onPressed: aoEnviar, child: const Icon(Icons.send_rounded, size: 20)),
          ]),
        ),
      );
}
