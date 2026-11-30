// Aparência do aplicativo: cores, avatares e formatação de datas.
import 'package:flutter/material.dart';

const corPrimaria = Color(0xFF0B6E69);
const corDestaque = Color(0xFF19A88B);

ThemeData tema(Brightness brilho) {
  final escuro = brilho == Brightness.dark;
  final esquema = ColorScheme.fromSeed(seedColor: corPrimaria, brightness: brilho).copyWith(
    primary: escuro ? corDestaque : corPrimaria,
    secondary: corDestaque,
    surface: escuro ? const Color(0xFF10191B) : Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    scaffoldBackgroundColor: escuro ? const Color(0xFF0B1214) : const Color(0xFFF4F6F6),
    appBarTheme: AppBarTheme(
      backgroundColor: escuro ? const Color(0xFF14211F) : corPrimaria,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    floatingActionButtonTheme:
        const FloatingActionButtonThemeData(backgroundColor: corDestaque, foregroundColor: Colors.white),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: escuro ? const Color(0xFF1A2729) : Colors.white,
      // Sem linha: o rótulo fica dentro do campo quando ele está preenchido.
      border: UnderlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    ),
    dividerTheme: DividerThemeData(color: escuro ? Colors.white10 : Colors.black12, space: 1, thickness: 0.6),
  );
}

/// Cores da tela de conversa.
class CoresConversa {
  CoresConversa(BuildContext context) : escuro = Theme.of(context).brightness == Brightness.dark;
  final bool escuro;
  Color get fundo => escuro ? const Color(0xFF0B1214) : const Color(0xFFECE7DF);
  Color get minha => escuro ? const Color(0xFF0F5B52) : const Color(0xFFD7F5E3);
  Color get dela => escuro ? const Color(0xFF1C2A2D) : Colors.white;
  Color get texto => escuro ? const Color(0xFFE8EEEE) : const Color(0xFF16201F);
  Color get discreto => escuro ? Colors.white54 : Colors.black45;
  Color get lido => const Color(0xFF2E9BE6);
}

const _coresAvatar = [
  Color(0xFF0B6E69), Color(0xFF3F6BB5), Color(0xFF8A4FB0), Color(0xFFC2573B),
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
