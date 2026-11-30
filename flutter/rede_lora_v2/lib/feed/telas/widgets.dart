// Peças usadas em várias telas: foto de perfil e texto com @menções.
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../servico.dart';
import '../tema.dart';

/// Foto de perfil redonda; sem foto, as iniciais sobre a cor do usuário.
class AvatarUsuario extends StatelessWidget {
  const AvatarUsuario({super.key, required this.servico, required this.autor, required this.nome, this.raio = 22, this.aoTocar});
  final ServicoFeed servico;
  final int autor;
  final String nome;
  final double raio;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final foto = servico.caminhoAvatar(autor);
    final partes = nome.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final iniciais = partes.isEmpty
        ? '?'
        : (partes.length == 1 ? partes[0].characters.take(2) : '${partes[0].characters.first}${partes[1].characters.first}')
            .toString()
            .toUpperCase();
    final corpo = foto != null
        ? CircleAvatar(
            radius: raio,
            backgroundColor: corDoUsuario(autor),
            backgroundImage: ResizeImage(FileImage(File(foto)), width: (raio * 6).round()),
            onBackgroundImageError: (_, _) {},
          )
        : CircleAvatar(
            radius: raio,
            backgroundColor: corDoUsuario(autor),
            child: Text(iniciais, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: raio * 0.72)),
          );
    return aoTocar == null ? corpo : GestureDetector(onTap: aoTocar, child: corpo);
  }
}

/// Texto do post com as @menções em azul.
class TextoComMencoes extends StatelessWidget {
  const TextoComMencoes(this.texto, {super.key, this.estilo});
  final String texto;
  final TextStyle? estilo;

  @override
  Widget build(BuildContext context) {
    final base = estilo ?? TextStyle(fontSize: 15.5, height: 1.3, color: CoresX(context).texto);
    final spans = <InlineSpan>[];
    var fim = 0;
    for (final m in RegExp(r'@[A-Za-z0-9_]+').allMatches(texto)) {
      if (m.start > fim) spans.add(TextSpan(text: texto.substring(fim, m.start)));
      spans.add(TextSpan(text: m.group(0), style: const TextStyle(color: azulX), recognizer: TapGestureRecognizer()));
      fim = m.end;
    }
    if (fim < texto.length) spans.add(TextSpan(text: texto.substring(fim)));
    return Text.rich(TextSpan(children: spans, style: base));
  }
}
