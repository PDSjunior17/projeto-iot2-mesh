// Meu perfil: foto, nome e configurações (rádio, servidor de arquivos, descoberta).
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../externos.dart';
import '../modelo.dart';
import '../servico.dart';
import '../tema.dart';
import 'autor.dart';
import 'widgets.dart';

class TelaPerfil extends StatefulWidget {
  const TelaPerfil(this.servico, {super.key, this.nasConfiguracoes = false});
  final ServicoFeed servico;

  /// Abre já rolado para as configurações.
  final bool nasConfiguracoes;

  @override
  State<TelaPerfil> createState() => _TelaPerfilState();
}

class _TelaPerfilState extends State<TelaPerfil> {
  ServicoFeed get s => widget.servico;
  late final _nome = TextEditingController(text: s.dados.meuNome);
  late final _servidor = TextEditingController(text: s.dados.servidorArquivos);
  late final _token = TextEditingController(text: s.dados.tokenArquivos);
  late final _mqttHost = TextEditingController(text: s.dados.mqttServidor);
  late final _mqttUsuario = TextEditingController(text: s.dados.mqttUsuario);
  late final _mqttSenha = TextEditingController(text: s.dados.mqttSenha);
  late final _rede = TextEditingController(text: s.dados.redeNome);
  final _chaveConfig = GlobalKey();
  bool _trocando = false;

  @override
  void initState() {
    super.initState();
    if (widget.nasConfiguracoes) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _chaveConfig.currentContext;
        if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 300));
      });
    }
  }

  @override
  void dispose() {
    for (final c in [_nome, _servidor, _token, _mqttHost, _mqttUsuario, _mqttSenha, _rede]) {
      c.dispose();
    }
    super.dispose();
  }

  void _avisar(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _trocarFoto() async {
    final r = await FilePicker.pickFiles(type: FileType.image);
    final caminho = r.isEmpty ? null : r.first.path;
    if (caminho == null) return;
    setState(() => _trocando = true);
    try {
      await s.trocarAvatar(caminho);
      if (!mounted) return;
      _avisar(s.temServidor && s.temInternet
          ? 'Foto atualizada. Os outros usuários recebem pelo rádio e baixam com internet.'
          : 'Foto salva. Ela será enviada assim que houver internet e servidor.');
    } on MidiaRecusada catch (e) {
      if (mounted) _avisar(e.motivo);
    } on Object catch (e) {
      if (mounted) _avisar('Não foi possível trocar a foto: $e');
    } finally {
      if (mounted) setState(() => _trocando = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final cores = CoresX(context);
          final nome = s.dados.meuNome.isEmpty ? 'Sem nome' : s.dados.meuNome;
          final titulo = TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: cores.texto);
          final nota = TextStyle(fontSize: 13, color: cores.discreto);
          return Scaffold(
            appBar: AppBar(title: const Text('Perfil', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)), centerTitle: false),
            body: ListView(padding: EdgeInsets.zero, children: [
              Stack(clipBehavior: Clip.none, children: [
                FaixaPerfil(autor: s.meuId, altura: 120),
                Positioned(
                  left: 16,
                  bottom: -46,
                  child: GestureDetector(
                    onTap: _trocando ? null : _trocarFoto,
                    child: Stack(alignment: Alignment.center, children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: cores.fundo, shape: BoxShape.circle),
                        child: AvatarUsuario(servico: s, autor: s.meuId, nome: nome, raio: 42),
                      ),
                      Container(
                        width: 84,
                        height: 84,
                        decoration: const BoxDecoration(color: Colors.black38, shape: BoxShape.circle),
                        child: _trocando
                            ? const Padding(padding: EdgeInsets.all(28), child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                            : const Icon(Icons.photo_camera_outlined, color: Colors.white, size: 28),
                      ),
                    ]),
                  ),
                ),
              ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
                    if (s.dados.meuAvatar != null)
                      OutlinedButton(onPressed: _trocando ? null : s.removerAvatar, child: const Text('Remover foto')),
                    FilledButton(onPressed: _trocando ? null : _trocarFoto, child: const Text('Trocar foto')),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nome, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: cores.texto)),
                  Text(arroba(s.dados.meuNome, s.meuId), style: TextStyle(fontSize: 15, color: cores.discreto)),
                  const SizedBox(height: 4),
                  Text('ID na rede: ${hex8(s.meuId)}', style: nota),
                  if (s.dados.meuAvatar != null && s.dados.meuAvatarRef == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('Foto ainda não enviada: espera internet e servidor.', style: nota),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: TextField(
                  controller: _nome,
                  maxLength: maxNomeAutor,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nome (aparece nos posts)'),
                  onChanged: (v) => s.salvarPerfil(nome: v),
                ),
              ),
              const Divider(),
              Padding(
                key: _chaveConfig,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Text('Rádio', style: titulo),
              ),
              ListTile(
                leading: Icon(s.conectado ? Icons.cell_tower_rounded : Icons.portable_wifi_off_rounded, color: cores.texto),
                title: Text(s.conectado ? 'Ligado ao nó ${s.nomeDoNo}' : (s.conectando ? 'Procurando um nó…' : 'Sem nó ao alcance')),
                subtitle: Text(s.dados.ultimoNo == null ? 'Conecta ao nó de melhor sinal' : 'Nó preferido: ${s.dados.ultimoNo}'),
                trailing: TextButton(
                  onPressed: s.conectando ? null : () => s.reconectar(esquecerPreferido: true),
                  child: const Text('TROCAR'),
                ),
              ),
              const Divider(),
              Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: Text('Fotos e vídeos', style: titulo)),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(
                    'O aplicativo descobre sozinho o endereço do servidor de arquivos e baixa as mídias quando há internet. Sem internet, os posts de texto continuam chegando pelo rádio.',
                    style: nota),
              ),
              SwitchListTile(
                title: const Text('Baixar só no Wi-Fi'),
                value: s.dados.somenteWifi,
                onChanged: (v) => s.salvarPerfil(somenteWifi: v),
              ),
              ListTile(
                leading: Icon(s.temServidor ? Icons.check_circle_rounded : Icons.help_outline_rounded,
                    color: s.temServidor ? const Color(0xFF00BA7C) : cores.discreto),
                title: Text(s.temServidor ? 'Servidor encontrado' : 'Servidor ainda não descoberto'),
                subtitle: Text(s.avisoDescoberta ??
                    (s.descobertaLigada ? 'Descoberta ligada' : (s.temInternet ? 'Descoberta desligada (veja usuário e senha)' : 'Sem internet')) +
                        (s.temServidor ? '\n${s.dados.servidorArquivos}' : '')),
              ),
              ExpansionTile(
                title: Text('Avançado', style: TextStyle(fontWeight: FontWeight.w700, color: cores.texto)),
                shape: const Border(),
                collapsedShape: const Border(),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Align(alignment: Alignment.centerLeft, child: Text('Servidor de descoberta (MQTT)', style: titulo)),
                  const SizedBox(height: 8),
                  TextField(controller: _mqttHost, decoration: const InputDecoration(labelText: 'Servidor MQTT')),
                  const SizedBox(height: 8),
                  TextField(controller: _mqttUsuario, decoration: const InputDecoration(labelText: 'Usuário')),
                  const SizedBox(height: 8),
                  TextField(controller: _mqttSenha, obscureText: true, decoration: const InputDecoration(labelText: 'Senha')),
                  const SizedBox(height: 8),
                  TextField(controller: _rede, decoration: const InputDecoration(labelText: 'Nome da rede (ex.: campus)')),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton(
                      onPressed: () => s.salvarMqtt(
                          servidor: _mqttHost.text, usuario: _mqttUsuario.text, senha: _mqttSenha.text, rede: _rede.text),
                      child: const Text('Salvar e conectar'),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Align(alignment: Alignment.centerLeft, child: Text('Manual (se a descoberta não funcionar)', style: titulo)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _servidor,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(labelText: 'Servidor de arquivos (https://...)'),
                    onChanged: (v) => s.salvarPerfil(servidor: v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _token,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Token de envio'),
                    onChanged: (v) => s.salvarPerfil(token: v),
                  ),
                ],
              ),
              if (s.dados.ocultos.isNotEmpty) ...[
                const Divider(),
                Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: Text('Autores ocultos', style: titulo)),
                for (final id in s.dados.ocultos.toList())
                  ListTile(
                    leading: AvatarUsuario(servico: s, autor: id, nome: s.nomeDoAutor(id), raio: 18),
                    title: Text(s.nomeDoAutor(id)),
                    trailing: TextButton(onPressed: () => s.mostrarAutor(id), child: const Text('MOSTRAR')),
                  ),
              ],
              const SizedBox(height: 40),
            ]),
          );
        },
      );
}
