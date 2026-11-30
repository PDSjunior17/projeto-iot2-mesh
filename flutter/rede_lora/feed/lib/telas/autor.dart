// Perfil de outro usuário: foto, nome, @usuário e os posts dele.
import 'package:flutter/material.dart';

import '../modelo.dart';
import '../servico.dart';
import '../tema.dart';
import 'feed.dart';
import 'widgets.dart';

/// Faixa colorida do topo do perfil, derivada do ID.
class FaixaPerfil extends StatelessWidget {
  const FaixaPerfil({super.key, required this.autor, required this.altura});
  final int autor;
  final double altura;

  @override
  Widget build(BuildContext context) {
    final c = corDoUsuario(autor);
    return Container(
      height: altura,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c, Color.lerp(c, Colors.black, 0.35)!],
        ),
      ),
    );
  }
}

class TelaAutor extends StatelessWidget {
  const TelaAutor(this.servico, this.autor, {super.key});
  final ServicoFeed servico;
  final int autor;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: servico,
        builder: (context, _) {
          final s = servico;
          final cores = CoresX(context);
          final nome = s.nomeDoAutor(autor);
          final posts = [for (final p in s.feed) if (p.autor == autor) p];
          final oculto = s.dados.ocultos.contains(autor);
          return Scaffold(
            appBar: AppBar(
              title: Text(nome, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              centerTitle: false,
            ),
            body: ListView(padding: EdgeInsets.zero, children: [
              Stack(clipBehavior: Clip.none, children: [
                FaixaPerfil(autor: autor, altura: 110),
                Positioned(
                  left: 16,
                  bottom: -40,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: cores.fundo, shape: BoxShape.circle),
                    child: AvatarUsuario(servico: s, autor: autor, nome: nome, raio: 38),
                  ),
                ),
              ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    OutlinedButton(
                      onPressed: () => oculto ? s.mostrarAutor(autor) : s.ocultarAutor(autor),
                      child: Text(oculto ? 'Mostrar posts' : 'Ocultar'),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text(nome, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: cores.texto)),
                  Text(arroba(nome, autor), style: TextStyle(fontSize: 15, color: cores.discreto)),
                  const SizedBox(height: 8),
                  Text('ID na rede: ${hex8(autor)}', style: TextStyle(fontSize: 13, color: cores.discreto)),
                ]),
              ),
              const Divider(),
              if (oculto)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(child: Text('Os posts desta pessoa estão ocultos neste aparelho.', style: TextStyle(color: cores.discreto))),
                )
              else if (posts.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(child: Text('Nenhum post guardado desta pessoa.', style: TextStyle(color: cores.discreto))),
                )
              else
                for (final p in posts) ...[CartaoPost(s, p, semAbrirAutor: true), const Divider()],
              const SizedBox(height: 40),
            ]),
          );
        },
      );
}
