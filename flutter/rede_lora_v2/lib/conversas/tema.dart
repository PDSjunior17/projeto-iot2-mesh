// Aparência do aplicativo: cores, avatares e formatação de datas.
import 'package:flutter/material.dart';

/// Mesmo azul do feed: o aplicativo todo segue o estilo do X.
const corPrimaria = Color(0xFF1D9BF0);
const corDestaque = Color(0xFF1D9BF0);

/// Cores da tela de conversa (balões no estilo das mensagens diretas do X).
class CoresConversa {
  CoresConversa(BuildContext context) : escuro = Theme.of(context).brightness == Brightness.dark;
  final bool escuro;
  Color get fundo => escuro ? const Color(0xFF15202B) : Colors.white;
  Color get minha => escuro ? const Color(0xFF1B5C8C) : const Color(0xFFCFE9FB);
  Color get dela => escuro ? const Color(0xFF1E2732) : const Color(0xFFEFF3F4);
  Color get texto => escuro ? const Color(0xFFF7F9F9) : const Color(0xFF0F1419);
  Color get discreto => escuro ? const Color(0xFF8B98A5) : const Color(0xFF536471);
  Color get lido => const Color(0xFF1D9BF0);
}

const _coresAvatar = [
  Color(0xFF1D9BF0), Color(0xFF3F6BB5), Color(0xFF8A4FB0), Color(0xFFC2573B),
  Color(0xFF2E8B57), Color(0xFFB5892F), Color(0xFF4A6572), Color(0xFFB0476B),
];

/// Círculo com as iniciais, na cor derivada do ID.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.nome, required this.semente, this.grupo = false, this.raio = 24});
  final String nome;
  final int semente;
  final bool grupo;
  final double raio;

  @override
  Widget build(BuildContext context) {
    final partes = nome.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final iniciais = partes.isEmpty
        ? '?'
        : (partes.length == 1 ? partes[0].characters.take(2) : '${partes[0].characters.first}${partes[1].characters.first}')
            .toString()
            .toUpperCase();
    return CircleAvatar(
      radius: raio,
      backgroundColor: _coresAvatar[semente.abs() % _coresAvatar.length],
      child: grupo
          ? Icon(Icons.groups_rounded, color: Colors.white, size: raio)
          : Text(iniciais, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: raio * 0.7)),
    );
  }
}

String _dois(int v) => v.toString().padLeft(2, '0');
String hora(DateTime d) => '${_dois(d.hour)}:${_dois(d.minute)}';

/// "Hoje", "Ontem" ou a data.
String dia(DateTime d, {DateTime? agora}) {
  final hoje = agora ?? DateTime.now();
  final a = DateTime(hoje.year, hoje.month, hoje.day), b = DateTime(d.year, d.month, d.day);
  final dif = a.difference(b).inDays;
  if (dif == 0) return 'Hoje';
  if (dif == 1) return 'Ontem';
  return '${_dois(d.day)}/${_dois(d.month)}/${d.year}';
}

/// Para a lista de conversas: a hora se for de hoje, senão o dia.
String quandoCurto(DateTime d, {DateTime? agora}) {
  final t = dia(d, agora: agora);
  return t == 'Hoje' ? hora(d) : (t == 'Ontem' ? t : '${_dois(d.day)}/${_dois(d.month)}');
}
