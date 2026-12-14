// Aplicativo da estação de monitoramento: mostra as leituras e manda comandos.
// Usa a mesma conta, o mesmo banco e as mesmas regras do site rede-lora.web.app.
//   estação ──BLE──▶ nó ══MQTT══▶ receptor (AWS) ──▶ Firestore ◀──▶ este app
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'analise.dart';
import 'firebase_rest.dart';

void main() => runApp(const AppEstacao());

/// Nome, unidade e casas decimais das variáveis conhecidas (as outras aparecem pelo nome).
const variaveis = {
  'cont': ('Cliques no botão', '', 0),
  'luz': ('Luminosidade', '%', 0),
  'disp': ('Número no display', '', 0),
  'T': ('Temperatura', '°C', 1),
  'U': ('Umidade', '%', 1),
  'bat': ('Bateria', '%', 0),
  'ir': ('Infravermelho', '', 0),
  'det': ('Detecções', '', 0),
};
(String, String, int) infoDe(String k) => variaveis[k] ?? (k, '', 2);
String formatar(String k, double v) => '${v.toStringAsFixed(infoDe(k).$3)}${infoDe(k).$2}';

const estados = {
  'pendente': 'na fila',
  'enviado': 'enviado',
  'entregue': 'entregue',
  'respondido': 'respondido',
  'erro': 'erro',
};

class AppEstacao extends StatelessWidget {
  const AppEstacao({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Estação LoRa',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: const Color(0xFF2E7DD7), useMaterial3: true),
        darkTheme: ThemeData(colorSchemeSeed: const Color(0xFF2E7DD7), brightness: Brightness.dark, useMaterial3: true),
        home: const Inicio(),
      );
}

/// Guarda a sessão num arquivo do app, para não pedir a senha a cada abertura.
class Guardado {
  static Future<File> _arquivo() async => File('${(await getApplicationSupportDirectory()).path}/sessao.json');
  static Future<Sessao?> ler() async {
    try {
      final f = await _arquivo();
      if (!f.existsSync()) return null;
      return Sessao.deJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }

  static Future<void> gravar(Sessao? s) async {
    final f = await _arquivo();
    if (s == null) {
      if (f.existsSync()) await f.delete();
    } else {
      await f.writeAsString(jsonEncode(s.paraJson()));
    }
  }
}

class Inicio extends StatefulWidget {
  const Inicio({super.key});
  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  final fb = FirebaseRest();
  bool carregando = true;

  @override
  void initState() {
    super.initState();
    Guardado.ler().then((s) async {
      fb.sessao = s;
      if (s != null) {
        try {
          if (!await fb.autorizado()) fb.sessao = null;
        } on Object {
          // sem rede: mantém a sessão e o painel mostra o erro
        }
      }
      if (mounted) setState(() => carregando = false);
    });
  }

  Future<void> sair() async {
    fb.sessao = null;
    await Guardado.gravar(null);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (carregando) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (fb.sessao == null) {
      return Login(fb: fb, aoEntrar: () async {
        await Guardado.gravar(fb.sessao);
        setState(() {});
      });
    }
    return Painel(fb: fb, aoSair: sair);
  }
}

// ------------------------------------------------------------ login

class Login extends StatefulWidget {
  const Login({super.key, required this.fb, required this.aoEntrar});
  final FirebaseRest fb;
  final VoidCallback aoEntrar;
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController(), senha = TextEditingController();
  String? erro;
  bool entrando = false;

  Future<void> entrar() async {
    setState(() {
      entrando = true;
      erro = null;
    });
    try {
      await widget.fb.entrar(email.text.trim(), senha.text);
      if (!await widget.fb.autorizado()) {
        widget.fb.sessao = null;
        throw ErroFirebase(403, 'Esta conta não está autorizada a ver as estações.');
      }
      widget.aoEntrar();
    } on Object catch (e) {
      setState(() => erro = e is SocketException ? 'Sem conexão com a internet.' : '$e');
    } finally {
      if (mounted) setState(() => entrando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Icon(Icons.sensors, size: 56),
                const SizedBox(height: 8),
                Text('Estação LoRa', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                const Text('Entre com a mesma conta do site rede-lora.web.app', textAlign: TextAlign.center),
                const SizedBox(height: 24),
                TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(labelText: 'E-mail', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(
                    controller: senha,
                    obscureText: true,
                    onSubmitted: (_) => entrar(),
                    decoration: const InputDecoration(labelText: 'Senha', border: OutlineInputBorder())),
                const SizedBox(height: 16),
                FilledButton(onPressed: entrando ? null : entrar, child: Text(entrando ? 'Entrando...' : 'Entrar')),
                if (erro != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(erro!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
              ]),
            ),
          ),
        ),
      );
}

// ------------------------------------------------------------ painel

class Painel extends StatefulWidget {
  const Painel({super.key, required this.fb, required this.aoSair});
  final FirebaseRest fb;
  final VoidCallback aoSair;
  @override
  State<Painel> createState() => _PainelState();
}

class _PainelState extends State<Painel> {
  List<Estacao> lista = [];
  String? escolhida;
  List<Leitura> leituras = [];
  List<Comando> comandos = [];
  String? erro;
  Duration periodo = const Duration(hours: 1);
  Timer? relogio;
  bool atualizando = false;
  int numeroDisplay = 0;

  @override
  void initState() {
    super.initState();
    atualizar();
    // Sem tempo real pelo REST: consulta a cada 5 s (o receptor grava em segundos).
    relogio = Timer.periodic(const Duration(seconds: 5), (_) => atualizar());
  }

  @override
  void dispose() {
    relogio?.cancel();
    super.dispose();
  }

  Estacao? get estacao => lista.where((e) => e.id == escolhida).firstOrNull;

  Future<void> atualizar() async {
    if (atualizando) return;
    atualizando = true;
    try {
      final es = await widget.fb.estacoes();
      es.sort((a, b) => (b.vistoEm ?? DateTime(0)).compareTo(a.vistoEm ?? DateTime(0)));
      final id = escolhida ?? (es.isNotEmpty ? es.first.id : null);
      List<Leitura> ls = [];
      List<Comando> cs = [];
      if (id != null) {
        final r = await Future.wait([
          widget.fb.leituras(id, DateTime.now().subtract(periodo)),
          widget.fb.comandos(id),
        ]);
        ls = r[0] as List<Leitura>;
        cs = r[1] as List<Comando>;
      }
      if (!mounted) return;
      setState(() {
        lista = es;
        escolhida = id;
        leituras = ls;
        comandos = cs;
        erro = null;
      });
    } on Object catch (e) {
      if (mounted) setState(() => erro = e is SocketException ? 'Sem conexão com a internet.' : '$e');
    } finally {
      atualizando = false;
    }
  }

  Future<void> comandar(String texto) async {
    final id = escolhida;
    if (id == null) return;
    try {
      await widget.fb.enviarComando(id, texto);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Comando "$texto" enviado. Chega à estação em ~15–25 s.')));
      }
      await atualizar();
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Não foi possível: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = estacao;
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Estação LoRa'),
        actions: [
          IconButton(tooltip: 'Atualizar', icon: const Icon(Icons.refresh), onPressed: atualizar),
          IconButton(tooltip: 'Sair', icon: const Icon(Icons.logout), onPressed: widget.aoSair),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: atualizar,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (erro != null) Card(color: tema.colorScheme.errorContainer, child: ListTile(title: Text(erro!))),
          if (lista.isEmpty && erro == null) const ListTile(title: Text('Nenhuma estação ainda.')),
          if (lista.length > 1)
            DropdownButtonFormField<String>(
              initialValue: escolhida,
              decoration: const InputDecoration(labelText: 'Estação', border: OutlineInputBorder()),
              items: [for (final s in lista) DropdownMenuItem(value: s.id, child: Text(s.nome))],
              onChanged: (v) {
                setState(() {
                  escolhida = v;
                  leituras = [];
                  comandos = [];
                });
                atualizar();
              },
            ),
          if (e != null) ...[
            const SizedBox(height: 12),
            _cabecalho(e, tema),
            const SizedBox(height: 12),
            _valores(e, tema),
            const SizedBox(height: 16),
            _comandos(tema),
            const SizedBox(height: 16),
            _analise(tema),
            const SizedBox(height: 16),
            _historico(tema),
          ],
        ]),
      ),
    );
  }

  Widget _cabecalho(Estacao e, ThemeData tema) {
    final visto = e.vistoEm;
    final online = visto != null && DateTime.now().difference(visto) < const Duration(minutes: 3);
    return Row(children: [
      Icon(Icons.circle, size: 12, color: online ? Colors.green : Colors.grey),
      const SizedBox(width: 8),
      Expanded(child: Text(e.nome, style: tema.textTheme.titleLarge)),
      Text(visto == null ? 'sem leituras' : 'visto ${_ha(visto)}', style: tema.textTheme.bodySmall),
    ]);
  }

  Widget _valores(Estacao e, ThemeData tema) {
    final u = e.ultima;
    final chaves = [...variaveis.keys.where(u.containsKey), ...u.keys.where((k) => !variaveis.containsKey(k))];
    return Wrap(spacing: 12, runSpacing: 12, children: [
      for (final k in chaves)
        SizedBox(
          width: 160,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(infoDe(k).$1, style: tema.textTheme.labelMedium),
                Text(formatar(k, u[k]!), style: tema.textTheme.headlineMedium),
              ]),
            ),
          ),
        ),
    ]);
  }

  Widget _comandos(ThemeData tema) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Comandos', style: tema.textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(children: [
              const Text('Display:'),
              const SizedBox(width: 8),
              DropdownButton<int>(
                value: numeroDisplay,
                items: [for (var i = 0; i <= 9; i++) DropdownMenuItem(value: i, child: Text('$i'))],
                onChanged: (v) => setState(() => numeroDisplay = v ?? 0),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: () => comandar('display $numeroDisplay'), child: const Text('Mostrar')),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.restart_alt),
                label: const Text('Zerar cliques'),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      content: const Text('Zerar a contagem de cliques do botão?'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
                        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Zerar')),
                      ],
                    ),
                  );
                  if (ok == true) comandar('zerar');
                },
              ),
              OutlinedButton(onPressed: () => comandar('ler'), child: const Text('Ler agora')),
              OutlinedButton(onPressed: () => comandar('led on'), child: const Text('LED ligar')),
              OutlinedButton(onPressed: () => comandar('led off'), child: const Text('LED desligar')),
              OutlinedButton(onPressed: () => comandar('status'), child: const Text('Status')),
            ]),
            if (comandos.isNotEmpty) ...[
              const Divider(height: 24),
              for (final c in comandos.take(5))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(c.texto),
                  subtitle: c.resposta == null ? null : Text(c.resposta!),
                  trailing: Text(estados[c.estado] ?? c.estado),
                ),
            ],
          ]),
        ),
      );

  Widget _analise(ThemeData tema) {
    final chaves = <String>{for (final l in leituras) ...l.valores.keys}.toList()
      ..sort((a, b) => _ordem(a).compareTo(_ordem(b)));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Análise do período', style: tema.textTheme.titleMedium)),
            DropdownButton<Duration>(
              value: periodo,
              items: const [
                DropdownMenuItem(value: Duration(hours: 1), child: Text('1 h')),
                DropdownMenuItem(value: Duration(hours: 6), child: Text('6 h')),
                DropdownMenuItem(value: Duration(hours: 24), child: Text('24 h')),
                DropdownMenuItem(value: Duration(days: 7), child: Text('7 dias')),
              ],
              onChanged: (v) {
                setState(() => periodo = v ?? periodo);
                atualizar();
              },
            ),
          ]),
          Text('${leituras.length} leituras', style: tema.textTheme.bodySmall),
          for (final k in chaves.where((k) => k != 'disp')) _linhaAnalise(k, tema),
        ]),
      ),
    );
  }

  Widget _linhaAnalise(String k, ThemeData tema) {
    final s = estatistica(leituras, k);
    if (s == null) return const SizedBox.shrink();
    final pontos = [
      for (final l in leituras.reversed)
        if (l.valores[k] != null) l.valores[k]!
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${infoDe(k).$1} — ${s.tendencia}', style: tema.textTheme.labelLarge),
        const SizedBox(height: 4),
        SizedBox(height: 48, width: double.infinity, child: CustomPaint(painter: Grafico(pontos, tema.colorScheme.primary))),
        const SizedBox(height: 4),
        Text('mín ${formatar(k, s.minimo)} · máx ${formatar(k, s.maximo)} · '
            'média ${formatar(k, s.media)} · desvio ${s.desvio.toStringAsFixed(1)}'),
      ]),
    );
  }

  Widget _historico(ThemeData tema) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Últimas leituras', style: tema.textTheme.titleMedium),
            for (final l in leituras.take(8))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(l.valores.entries.map((e) => '${infoDe(e.key).$1}: ${formatar(e.key, e.value)}').join('  ·  ')),
                subtitle: Text(_hora(l.em)),
              ),
          ]),
        ),
      );

  static int _ordem(String k) {
    final i = variaveis.keys.toList().indexOf(k);
    return i < 0 ? 1000 : i;
  }

  static String _ha(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inSeconds < 60) return 'há ${math.max(0, d.inSeconds)} s';
    if (d.inMinutes < 60) return 'há ${d.inMinutes} min';
    if (d.inHours < 24) return 'há ${d.inHours} h';
    return 'há ${d.inDays} d';
  }

  static String _hora(DateTime t) {
    final l = t.toLocal();
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dois(l.day)}/${dois(l.month)} ${dois(l.hour)}:${dois(l.minute)}:${dois(l.second)}';
  }
}

/// Gráfico de linha simples (sem biblioteca).
class Grafico extends CustomPainter {
  Grafico(this.pontos, this.cor);
  final List<double> pontos;
  final Color cor;

  @override
  void paint(Canvas canvas, Size size) {
    if (pontos.length < 2) return;
    final mn = pontos.reduce(math.min), mx = pontos.reduce(math.max);
    final faixa = mx - mn == 0 ? 1 : mx - mn;
    final p = Path();
    for (var i = 0; i < pontos.length; i++) {
      final x = size.width * i / (pontos.length - 1);
      final y = size.height - size.height * (pontos[i] - mn) / faixa;
      i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
    }
    canvas.drawPath(p, Paint()
      ..color = cor
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(Grafico old) => old.pontos != pontos || old.cor != cor;
}
