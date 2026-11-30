// Aparência no estilo do Twitter/X: fundo liso, azul de destaque, linhas finas, tema claro e "dim".
import 'package:flutter/material.dart';

const azulX = Color(0xFF1D9BF0);
const vermelhoX = Color(0xFFF4212E);
const amareloX = Color(0xFFFFD400);

/// Cores que o ThemeData não cobre.
class CoresX {
  CoresX(BuildContext context) : escuro = Theme.of(context).brightness == Brightness.dark;
  final bool escuro;
  Color get fundo => escuro ? const Color(0xFF15202B) : Colors.white;
  Color get texto => escuro ? const Color(0xFFF7F9F9) : const Color(0xFF0F1419);
  Color get discreto => escuro ? const Color(0xFF8B98A5) : const Color(0xFF536471);
  Color get borda => escuro ? const Color(0xFF38444D) : const Color(0xFFEFF3F4);
  Color get superficie => escuro ? const Color(0xFF1E2732) : const Color(0xFFF7F9F9);
  Color get destaque => azulX;
}

ThemeData tema(Brightness brilho) {
  final escuro = brilho == Brightness.dark;
  final c = escuro
      ? (fundo: const Color(0xFF15202B), texto: const Color(0xFFF7F9F9), borda: const Color(0xFF38444D))
      : (fundo: Colors.white, texto: const Color(0xFF0F1419), borda: const Color(0xFFEFF3F4));
  final esquema = ColorScheme.fromSeed(seedColor: azulX, brightness: brilho).copyWith(
    primary: azulX,
    secondary: azulX,
    surface: c.fundo,
    onSurface: c.texto,
    error: vermelhoX,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    scaffoldBackgroundColor: c.fundo,
    canvasColor: c.fundo,
    appBarTheme: AppBarTheme(
      backgroundColor: c.fundo,
      foregroundColor: c.texto,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: true,
    ),
    drawerTheme: DrawerThemeData(backgroundColor: c.fundo, surfaceTintColor: Colors.transparent),
    dividerTheme: DividerThemeData(color: c.borda, space: 1, thickness: 0.8),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: azulX,
      foregroundColor: Colors.white,
      elevation: 3,
      shape: CircleBorder(),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: azulX,
        foregroundColor: Colors.white,
        disabledBackgroundColor: azulX.withValues(alpha: 0.45),
        disabledForegroundColor: Colors.white70,
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.texto,
        side: BorderSide(color: c.borda.withValues(alpha: 1)),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: azulX)),
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: c.borda)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: c.borda)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: azulX, width: 1.6)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((e) => e.contains(WidgetState.selected) ? azulX : const Color(0xFF8B98A5)),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: azulX,
      contentTextStyle: const TextStyle(color: Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
  );
}

const _coresAvatar = [
  Color(0xFF1D9BF0), Color(0xFF7856FF), Color(0xFF00BA7C), Color(0xFFF91880),
  Color(0xFFFF7A00), Color(0xFF794BC4), Color(0xFF17BF63), Color(0xFFE0245E),
];

Color corDoUsuario(int id) => _coresAvatar[id.abs() % _coresAvatar.length];

String _dois(int v) => v.toString().padLeft(2, '0');
String hora(DateTime d) => '${_dois(d.hour)}:${_dois(d.minute)}';

const _meses = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

/// Como o Twitter: "agora", "5 min", "3 h", "19 nov" ou "19 nov 2025".
String tempoRelativo(DateTime d, {DateTime? agora}) {
  final hoje = agora ?? DateTime.now();
  final dif = hoje.difference(d);
  if (dif.inSeconds < 45) return 'agora';
  if (dif.inMinutes < 60) return '${dif.inMinutes < 1 ? 1 : dif.inMinutes} min';
  if (dif.inHours < 24) return '${dif.inHours} h';
  final dia = '${d.day} ${_meses[d.month - 1]}';
  return d.year == hoje.year ? dia : '$dia ${d.year}';
}

/// Data e hora completas (para o toque longo e o visualizador).
String dataCompleta(DateTime d) => '${hora(d)} · ${d.day} ${_meses[d.month - 1]} ${d.year}';
