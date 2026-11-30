// Começar uma conversa: contato pelo código (colado ou QR), contato só pelo ID,
// grupo público ou grupo privado.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../modelo.dart';
import '../servico.dart';
import 'conversa.dart';

Future<void> mostrarNovaConversa(BuildContext context, Servico s) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.person_add_alt_1_rounded),
            title: const Text('Novo contato'),
            subtitle: const Text('Pelo código de contato (QR) ou pelo ID'),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.push(context, MaterialPageRoute(builder: (_) => TelaNovoContato(s)));
            },
          ),
          ListTile(
            leading: const Icon(Icons.group_add_rounded),
            title: const Text('Entrar em um grupo'),
            subtitle: const Text('Privado (nome e senha) ou público (ID)'),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.push(context, MaterialPageRoute(builder: (_) => TelaNovoGrupo(s)));
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );

void _abrirConversa(BuildContext context, Servico s, String chave) => Navigator.pushReplacement(
    context, MaterialPageRoute(builder: (_) => TelaConversa(s, chave)));

class TelaNovoContato extends StatefulWidget {
  const TelaNovoContato(this.servico, {super.key});
  final Servico servico;

  @override
  State<TelaNovoContato> createState() => _TelaNovoContatoState();
}

class _TelaNovoContatoState extends State<TelaNovoContato> {
  final _codigo = TextEditingController(), _nome = TextEditingController(), _id = TextEditingController();
  String? _erro;

  @override
  void dispose() {
    _codigo.dispose();
    _nome.dispose();
    _id.dispose();
    super.dispose();
  }

  Future<void> _porCodigo() async {
    final c = await widget.servico.adicionarPorCodigo(_codigo.text, nome: _nome.text);
    if (!mounted) return;
    if (c == null) {
      setState(() => _erro = 'Código inválido. Ele começa com RL1: e tem 64 letras e números.');
    } else {
      _abrirConversa(context, widget.servico, chaveUsuario(c.id));
    }
  }

  Future<void> _porId() async {
    final id = int.tryParse(_id.text.trim(), radix: 16);
    final c = id == null ? null : await widget.servico.adicionarPorId(id, _nome.text);
    if (!mounted) return;
    if (c == null) {
      setState(() => _erro = 'ID inválido. Use até 8 dígitos hexadecimais (ex.: E5).');
    } else {
      _abrirConversa(context, widget.servico, chaveUsuario(c.id));
    }
  }

  Future<void> _lerQr() async {
    final lido = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const _TelaLerQr()));
    if (lido != null) setState(() => _codigo.text = lido);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Novo contato')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _nome, decoration: const InputDecoration(labelText: 'Nome (opcional)'), textCapitalization: TextCapitalization.words),
          const SizedBox(height: 20),
          Text('Com criptografia', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Text('Peça o código de contato da pessoa (ela vê no perfil dela). Com ele as mensagens são cifradas de ponta a ponta.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          TextField(
            controller: _codigo,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: 'Código de contato (RL1:...)',
              suffixIcon: Column(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  tooltip: 'Colar',
                  icon: const Icon(Icons.content_paste_rounded),
                  onPressed: () async {
                    final t = (await Clipboard.getData('text/plain'))?.text;
                    if (t != null) setState(() => _codigo.text = t.trim());
                  },
                ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            if (Platform.isAndroid || Platform.isIOS) ...[
              OutlinedButton.icon(onPressed: _lerQr, icon: const Icon(Icons.qr_code_scanner_rounded), label: const Text('Ler QR')),
              const SizedBox(width: 8),
            ],
            Expanded(child: FilledButton(onPressed: _porCodigo, child: const Text('Adicionar contato'))),
          ]),
          const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Divider()),
          Text('Sem criptografia (só o ID)', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Text('Para dispositivos que não usam chave, como um ESP32 com ID fixo. As mensagens vão em claro.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: _id, decoration: const InputDecoration(labelText: 'ID (hexadecimal)'))),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: _porId, child: const Text('Adicionar')),
          ]),
          if (_erro != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(_erro!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ]),
      );
}

class _TelaLerQr extends StatefulWidget {
  const _TelaLerQr();

  @override
  State<_TelaLerQr> createState() => _TelaLerQrState();
}

class _TelaLerQrState extends State<_TelaLerQr> {
  bool _achou = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Aponte para o QR do contato')),
        body: MobileScanner(onDetect: (captura) {
          final texto = captura.barcodes.map((b) => b.rawValue).whereType<String>().where((t) => t.startsWith('RL1:')).firstOrNull;
          if (texto != null && !_achou) {
            _achou = true;
            Navigator.pop(context, texto);
          }
        }),
      );
}

class TelaNovoGrupo extends StatefulWidget {
  const TelaNovoGrupo(this.servico, {super.key});
  final Servico servico;

  @override
  State<TelaNovoGrupo> createState() => _TelaNovoGrupoState();
}

class _TelaNovoGrupoState extends State<TelaNovoGrupo> {
  final _nome = TextEditingController(), _senha = TextEditingController(), _id = TextEditingController(), _nomePublico = TextEditingController();
  String? _erro;
  bool _ocupado = false;

  @override
  void dispose() {
    for (final c in [_nome, _senha, _id, _nomePublico]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _privado() async {
    setState(() => _ocupado = true);
    final g = await widget.servico.entrarEmGrupoPrivado(_nome.text, _senha.text);
    if (!mounted) return;
    if (g == null) {
      setState(() {
        _ocupado = false;
        _erro = widget.servico.dados.grupos.length >= 8 ? 'Limite de 8 grupos.' : 'Preencha o nome e a senha do grupo.';
      });
    } else {
      _abrirConversa(context, widget.servico, chaveGrupo(g.id));
    }
  }

  Future<void> _publico() async {
    final id = int.tryParse(_id.text.trim(), radix: 16);
    final g = id == null ? null : await widget.servico.entrarEmGrupoPublico(id, _nomePublico.text);
    if (!mounted) return;
    if (g == null) {
      setState(() => _erro = widget.servico.dados.grupos.length >= 8 ? 'Limite de 8 grupos.' : 'ID inválido. Use até 8 dígitos hexadecimais (ex.: 47).');
    } else {
      _abrirConversa(context, widget.servico, chaveGrupo(g.id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Entrar em um grupo')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Grupo privado', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Text('Quem digitar exatamente o mesmo nome e a mesma senha entra no mesmo grupo. As mensagens são cifradas com a senha.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          TextField(controller: _nome, decoration: const InputDecoration(labelText: 'Nome do grupo')),
          const SizedBox(height: 8),
          TextField(controller: _senha, obscureText: true, decoration: const InputDecoration(labelText: 'Senha do grupo')),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _ocupado ? null : _privado,
            child: _ocupado
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Entrar no grupo privado'),
          ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Divider()),
          Text('Grupo público', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Text('Só um número combinado entre as pessoas. Qualquer um que saiba o ID lê as mensagens.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Row(children: [
            SizedBox(width: 130, child: TextField(controller: _id, decoration: const InputDecoration(labelText: 'ID (hex)'))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _nomePublico, decoration: const InputDecoration(labelText: 'Nome (opcional)'))),
          ]),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _publico, child: const Text('Entrar no grupo público')),
          if (_erro != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(_erro!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ]),
      );
}
