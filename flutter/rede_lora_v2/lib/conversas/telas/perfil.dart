// Meu perfil: nome, código de contato (QR) e configurações.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../modelo.dart';
import '../servico.dart';
import '../tema.dart';

class TelaPerfil extends StatefulWidget {
  const TelaPerfil(this.servico, {super.key});
  final Servico servico;

  @override
  State<TelaPerfil> createState() => _TelaPerfilState();
}

class _TelaPerfilState extends State<TelaPerfil> {
  late final _nome = TextEditingController(text: widget.servico.dados.meuNome);
  late final _servidor = TextEditingController(text: widget.servico.dados.servidorArquivos);
  late final _token = TextEditingController(text: widget.servico.dados.tokenArquivos);

  Servico get s => widget.servico;

  @override
  void dispose() {
    _nome.dispose();
    _servidor.dispose();
    _token.dispose();
    super.dispose();
  }

  void _avisar(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final codigo = s.meuCodigo;
          return Scaffold(
            appBar: AppBar(title: const Text('Meu perfil')),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              Center(child: Avatar(nome: s.dados.meuNome.isEmpty ? '?' : s.dados.meuNome, semente: s.meuId, raio: 36)),
              const SizedBox(height: 12),
              TextField(
                controller: _nome,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Meu nome (vai junto no código de contato)'),
                onChanged: (v) => s.salvarPerfil(nome: v),
              ),
              const SizedBox(height: 20),
              Text('Meu código de contato', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              Text('Mostre o QR ou envie o código para quem vai conversar com você. Meu ID na rede: ${hex8(s.meuId)}',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              if (codigo.isNotEmpty)
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                    child: QrImageView(data: codigo, size: 220, backgroundColor: Colors.white),
                  ),
                ),
              const SizedBox(height: 8),
              SelectableText(codigo, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
              const SizedBox(height: 8),
              Center(
                child: FilledButton.icon(
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Copiar código'),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: codigo));
                    _avisar('Código copiado');
                  },
                ),
              ),
              const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Divider()),
              Text('Rede', style: Theme.of(context).textTheme.titleSmall),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(s.conectado ? Icons.cell_tower_rounded : Icons.portable_wifi_off_rounded),
                title: Text(s.conectado ? 'Ligado ao nó ${s.nomeDoNo}' : (s.conectando ? 'Procurando um nó…' : 'Sem nó ao alcance')),
                subtitle: Text(s.dados.ultimoNo == null ? 'Conecta ao nó de melhor sinal' : 'Nó preferido: ${s.dados.ultimoNo}'),
                trailing: TextButton(
                  onPressed: s.conectando ? null : () => s.reconectar(esquecerPreferido: true),
                  child: const Text('TROCAR'),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Só aceitar e enviar mensagens cifradas'),
                subtitle: const Text('Recusa mensagens em claro, cujo remetente pode ser falsificado. Grupos públicos e contatos sem chave deixam de funcionar.'),
                value: s.dados.exigirCriptografia,
                onChanged: (v) => s.salvarPerfil(exigir: v),
              ),
              const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Divider()),
              Text('Arquivos', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              Text('Arquivos vão cifrados para um servidor pela internet; pela rede LoRa segue só o aviso. '
                  'O aplicativo encontra o servidor sozinho: não é preciso digitar nada.',
                  style: Theme.of(context).textTheme.bodySmall),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(s.temServidorDeArquivos ? Icons.check_circle_rounded : Icons.help_outline_rounded,
                    color: s.temServidorDeArquivos ? const Color(0xFF00BA7C) : Theme.of(context).hintColor),
                title: Text(s.temServidorDeArquivos ? 'Servidor encontrado' : 'Procurando o servidor…'),
                subtitle: Text(s.temServidorDeArquivos
                    ? 'Conectado automaticamente.'
                    : 'Precisa de internet. Quando achar, o envio de arquivos libera sozinho.'),
              ),
              const SizedBox(height: 24),
            ]),
          );
        },
      );
}
