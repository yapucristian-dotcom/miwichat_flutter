import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';

/// Una fila de la tabla de resultados. Los números salen de la partida.
class FilaResultado {
  const FilaResultado({
    required this.nombre,
    required this.equipo,
    required this.dano,
    required this.aciertos,
    required this.disparos,
    required this.oro,
    required this.xp,
    this.foto,
    this.mvp = false,
  });

  final String nombre;
  final int equipo;
  final int dano;
  final int aciertos;
  final int disparos;
  final int oro;
  final int xp;
  final String? foto;
  final bool mvp;
}

/// Tarjeta de fin de partida: trofeo, marcador y recompensas de quien juega.
class CrazycatResultadoDialog extends StatelessWidget {
  const CrazycatResultadoDialog({
    super.key,
    required this.titulo,
    required this.subtitulo,
    required this.colorEquipo,
    required this.filas,
    required this.mvp,
    required this.oro,
    required this.xp,
    required this.nivel,
    required this.progreso,
    required this.faltaXp,
    required this.alCerrar,
    this.alVolverAJugar,
    this.alSalir,
  });

  final String titulo;
  final String subtitulo;
  final Color colorEquipo;
  final List<FilaResultado> filas;
  final String? mvp;
  final int oro;
  final int xp;
  final int nivel;
  final double progreso;
  final int faltaXp;
  final VoidCallback alCerrar;
  final VoidCallback? alVolverAJugar;
  final VoidCallback? alSalir;

  static const _tinta = Color(0xFF2A3358);
  static const _suave = Color(0xFF8B93A7);

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 34),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFFFFBF6), Color(0xFFFFF3E8)],
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 28,
                        offset: Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 52, 16, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          titulo,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: _tinta,
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            height: 1,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          subtitulo,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colorEquipo,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (mvp != null) ...[
                          const SizedBox(height: 10),
                          _PastillaMvp(nombre: mvp!, color: colorEquipo),
                        ],
                        const SizedBox(height: 14),
                        _Tabla(filas: filas),
                        const SizedBox(height: 14),
                        const Row(
                          children: [
                            Icon(Icons.star_rounded, color: Color(0xFFFFC94D), size: 18),
                            SizedBox(width: 4),
                            Text(
                              'TUS RECOMPENSAS',
                              style: TextStyle(
                                color: _tinta,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _Recompensas(oro: oro, xp: xp, nivel: nivel),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: progreso,
                            minHeight: 8,
                            backgroundColor: const Color(0xFFFFE4CC),
                            color: const Color(0xFFFF8A3D),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Siguiente nivel en: $faltaXp xp',
                          style: const TextStyle(color: _suave, fontSize: 12),
                        ),
                        const SizedBox(height: 12),
                        const _AvisoServidor(),
                        const SizedBox(height: 14),
                        _BotonJugar(alCerrar: alVolverAJugar ?? alCerrar),
                        TextButton.icon(
                          onPressed: alSalir ?? alCerrar,
                          icon: const Icon(Icons.home_rounded, size: 18, color: _tinta),
                          label: const Text(
                            'Salir a la sala',
                            style: TextStyle(
                              color: _tinta,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Center(child: _Trofeo()),
              ),
              Positioned(
                top: 42,
                right: 8,
                child: IconButton(
                  onPressed: alCerrar,
                  icon: const Icon(Icons.close_rounded, color: _suave),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PastillaMvp extends StatelessWidget {
  const _PastillaMvp({required this.nombre, required this.color});

  final String nombre;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star_rounded, size: 16, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                'MVP $nombre',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tabla extends StatelessWidget {
  const _Tabla({required this.filas});

  final List<FilaResultado> filas;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              SizedBox(width: 40),
              Expanded(
                flex: 5,
                child: Text(
                  'JUGADOR',
                  style: TextStyle(
                    color: CrazycatResultadoDialog._suave,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _Cabeza('DAÑO'),
              _Cabeza('ACIERTOS'),
              _Cabeza('ORO'),
              _Cabeza('XP'),
            ],
          ),
        ),
        const SizedBox(height: 4),
        for (final fila in filas) _Fila(fila: fila),
      ],
    );
  }
}

class _Cabeza extends StatelessWidget {
  const _Cabeza(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: 3,
      child: Text(
        texto,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: CrazycatResultadoDialog._suave,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({required this.fila});

  final FilaResultado fila;

  @override
  Widget build(BuildContext context) {
    final azul = fila.equipo == 1;
    final tinta = azul ? const Color(0xFF3D8BFF) : const Color(0xFFF58B56);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fila.mvp ? tinta.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              UserAvatar(url: fila.foto, nombre: fila.nombre, radio: 14),
              const SizedBox(width: 6),
              Expanded(
                flex: 5,
                child: Text(
                  fila.nombre,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: CrazycatResultadoDialog._tinta,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              _Numero('${fila.dano}'),
              _Numero('${fila.aciertos}/${fila.disparos}'),
              _Numero('${fila.oro}'),
              _Numero('${fila.xp}'),
            ],
          ),
        ),
      ),
    );
  }
}

class _Numero extends StatelessWidget {
  const _Numero(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: 3,
      child: Text(
        texto,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: CrazycatResultadoDialog._tinta,
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
      ),
    );
  }
}

class _Recompensas extends StatelessWidget {
  const _Recompensas({
    required this.oro,
    required this.xp,
    required this.nivel,
  });

  final int oro;
  final int xp;
  final int nivel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _Premio(
          icono: const _Moneda(),
          etiqueta: 'Oro',
          valor: '$oro',
        ),
        const SizedBox(width: 8),
        _Premio(
          icono: const _InsigniaXp(),
          etiqueta: 'XP',
          valor: '$xp',
        ),
        const SizedBox(width: 8),
        _Premio(
          icono: const _FlechaNivel(),
          etiqueta: 'Nivel',
          valor: '$nivel',
        ),
      ],
    );
  }
}

class _Premio extends StatelessWidget {
  const _Premio({
    required this.icono,
    required this.etiqueta,
    required this.valor,
  });

  final Widget icono;
  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              icono,
              const SizedBox(height: 4),
              Text(
                etiqueta,
                style: const TextStyle(
                  color: CrazycatResultadoDialog._suave,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                valor,
                style: const TextStyle(
                  color: CrazycatResultadoDialog._tinta,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InsigniaXp extends StatelessWidget {
  const _InsigniaXp();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFF7C6BF2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text(
        'XP',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _Moneda extends StatelessWidget {
  const _Moneda();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE08A), Color(0xFFF0B429)],
        ),
      ),
      child: const Text(
        '\$',
        style: TextStyle(
          color: Color(0xFF8A5A10),
          fontWeight: FontWeight.w900,
          fontSize: 16,
        ),
      ),
    );
  }
}

class _FlechaNivel extends StatelessWidget {
  const _FlechaNivel();

  @override
  Widget build(BuildContext context) {
    return const Icon(Icons.arrow_upward_rounded, color: Color(0xFFFF8A3D), size: 28);
  }
}

class _AvisoServidor extends StatelessWidget {
  const _AvisoServidor();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6EE),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.verified_user_rounded, color: Color(0xFF3D8BFF), size: 22),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'El servidor guarda estos números al cerrar la partida.',
                style: TextStyle(
                  color: CrazycatResultadoDialog._suave,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BotonJugar extends StatelessWidget {
  const _BotonJugar({required this.alCerrar});

  final VoidCallback alCerrar;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: Aero.degradadoBoton,
        ),
        child: TextButton.icon(
          onPressed: alCerrar,
          icon: const Icon(Icons.sports_esports_rounded, color: Colors.white, size: 20),
          label: const Text(
            'Volver a jugar',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
      ),
    );
  }
}

class _Trofeo extends StatelessWidget {
  const _Trofeo();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 92,
      height: 78,
      child: CustomPaint(painter: _PintorTrofeo()),
    );
  }
}

class _PintorTrofeo extends CustomPainter {
  const _PintorTrofeo();

  @override
  void paint(Canvas canvas, Size size) {
    final centro = Offset(size.width / 2, 30);
    canvas.drawCircle(
      centro,
      28,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFFFF3C4), Color(0x00FFF3C4)],
        ).createShader(Rect.fromCircle(center: centro, radius: 28)),
    );
    _confeti(canvas, size);

    final oro = Paint()..color = const Color(0xFFFFC94D);
    final sombra = Paint()..color = const Color(0xFFE09A1A);
    final copa = Path()
      ..moveTo(30, 16)
      ..lineTo(62, 16)
      ..lineTo(56, 40)
      ..quadraticBezierTo(46, 50, 36, 40)
      ..close();
    canvas.drawPath(copa, oro);
    canvas.drawPath(
      Path()
        ..moveTo(46, 18)
        ..lineTo(58, 18)
        ..lineTo(54, 38)
        ..quadraticBezierTo(48, 44, 46, 36)
        ..close(),
      sombra,
    );
    canvas.drawArc(
      const Rect.fromLTWH(16, 16, 18, 20),
      math.pi * 0.1,
      math.pi * 1.1,
      false,
      Paint()
        ..color = const Color(0xFFFFC94D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawArc(
      const Rect.fromLTWH(58, 16, 18, 20),
      math.pi * 1.8,
      math.pi * 1.1,
      false,
      Paint()
        ..color = const Color(0xFFFFC94D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(42, 46, 8, 10),
        const Radius.circular(2),
      ),
      sombra,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(34, 54, 24, 7),
        const Radius.circular(3),
      ),
      oro,
    );
    _estrella(canvas, const Offset(46, 30), 7, const Color(0xFFFFF6D2));
  }

  void _confeti(Canvas canvas, Size size) {
    const piezas = <(double, double, Color, double)>[
      (8, 8, Color(0xFFFFC94D), 0.4),
      (78, 6, Color(0xFF7C6BF2), -0.5),
      (18, 28, Color(0xFF3D8BFF), 0.8),
      (74, 30, Color(0xFFFF8A3D), -0.2),
      (6, 48, Color(0xFFFF8FB8), 0.6),
    ];
    for (final pieza in piezas) {
      canvas.save();
      canvas.translate(pieza.$1, pieza.$2);
      canvas.rotate(pieza.$4);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-3, -5, 6, 10),
          const Radius.circular(2),
        ),
        Paint()..color = pieza.$3,
      );
      canvas.restore();
    }
  }

  void _estrella(Canvas canvas, Offset centro, double radio, Color color) {
    final camino = Path();
    for (var i = 0; i < 5; i++) {
      final angulo = -math.pi / 2 + i * math.pi * 4 / 5;
      final punto = centro + Offset(math.cos(angulo), math.sin(angulo)) * radio;
      if (i == 0) {
        camino.moveTo(punto.dx, punto.dy);
      } else {
        camino.lineTo(punto.dx, punto.dy);
      }
    }
    camino.close();
    canvas.drawPath(camino, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
