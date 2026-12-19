import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';

class MiniJuegosPage extends StatelessWidget {
  const MiniJuegosPage({super.key});

  static const _juegos = [
    (
      icono: Icons.pets_rounded,
      nombre: 'CRAZYCAT',
      detalle: 'Salas online 4 vs 4. Apunta, dispara y cava el terreno.',
      jugadores: 'Hasta 8 jugadores',
      ruta: '/juegos/crazycat',
    ),
    (
      icono: Icons.quiz_outlined,
      nombre: 'Preguntas relámpago',
      detalle:
          'El anfitrión elige preguntas generales, por idioma o por país.',
      jugadores: 'Hasta 8 jugadores',
      ruta: '/juegos/relampago',
    ),
    (
      icono: Icons.brush_outlined,
      nombre: 'Dibujo rápido',
      detalle: 'El anfitrión elige las rondas. Uno dibuja y el resto adivina.',
      jugadores: 'Hasta 8 jugadores',
      ruta: '/juegos/dibujo',
    ),
    (
      icono: Icons.forum_outlined,
      nombre: 'Verdad o reto',
      detalle: 'Eliges verdad o reto. Texto, audio, foto o video corto.',
      jugadores: 'De 2 a 8 jugadores',
      ruta: '/juegos/verdad',
    ),
    (
      icono: Icons.cruelty_free_rounded,
      nombre: 'Rabbit Panic',
      detalle: 'Traza y revela el picnic. Los gatitos patrullan el tablero.',
      jugadores: 'De 1 a 4 jugadores',
      ruta: '/juegos/rabbit',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Mini juegos')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Espacio.base,
          Espacio.sm,
          Espacio.base,
          Espacio.lg,
        ),
        children: [
          Cristal(
            padding: const EdgeInsets.all(Espacio.lg),
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 32,
                  backgroundColor: Aero.durazno,
                  child: Icon(
                    Icons.sports_esports_rounded,
                    color: Aero.tinta,
                    size: 32,
                  ),
                ),
                const SizedBox(height: Espacio.md),
                Text(
                  'Juega con otras personas',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: Espacio.sm),
                Text(
                  'Crea una sala, invita amigos y juega CRAZYCAT, Preguntas relámpago, Dibujo rápido, Verdad o reto o Rabbit Panic.',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
                ),
              ],
            ),
          ),
          const SizedBox(height: Espacio.lg),
          Text('Disponibles', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: Espacio.md),
          for (final juego in _juegos) ...[
            _TarjetaJuego(
              icono: juego.icono,
              nombre: juego.nombre,
              detalle: juego.detalle,
              jugadores: juego.jugadores,
              estado: 'Disponible',
              accion: 'Jugar',
              onTap: () => context.push(juego.ruta),
            ),
            const SizedBox(height: Espacio.md),
          ],
          const SizedBox(height: Espacio.sm),
          Text('Próximamente', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: Espacio.md),
          _TarjetaJuego(
            icono: Icons.spellcheck_rounded,
            nombre: 'Palabra oculta',
            detalle: 'Adivina la palabra por turnos.',
            jugadores: 'Por turnos',
            estado: 'Próximamente',
            accion: 'Próximamente',
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Palabra oculta estará disponible pronto.'),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _TarjetaJuego extends StatelessWidget {
  const _TarjetaJuego({
    required this.icono,
    required this.nombre,
    required this.detalle,
    required this.jugadores,
    required this.estado,
    required this.accion,
    required this.onTap,
  });

  final IconData icono;
  final String nombre;
  final String detalle;
  final String jugadores;
  final String estado;
  final String accion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final disponible = accion == 'Jugar';
    final boton = disponible
        ? FilledButton(onPressed: onTap, child: Text(accion))
        : OutlinedButton(onPressed: onTap, child: Text(accion));
    return Cristal(
      padding: const EdgeInsets.all(Espacio.base),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: disponible ? Aero.durazno : Aero.reposo,
              borderRadius: Aero.bordesCampo,
            ),
            child: Icon(icono, color: Aero.tinta, size: 36),
          ),
          const SizedBox(width: Espacio.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nombre, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: Espacio.xs),
                Text(
                  detalle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Aero.secundaria),
                ),
                const SizedBox(height: Espacio.sm),
                Text(jugadores, style: Theme.of(context).textTheme.labelSmall),
                Text(
                  estado,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Aero.acento),
                ),
                const SizedBox(height: Espacio.sm),
                Align(alignment: Alignment.centerLeft, child: boton),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
