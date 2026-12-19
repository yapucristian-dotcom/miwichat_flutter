import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_models.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_partida_page.dart';
import 'package:miwichat_flutter/features/juegos/insignia_juego.dart';
import 'package:miwichat_flutter/features/juegos/invitar_amigos_sala.dart';
import 'package:provider/provider.dart';

class DibujoLobbyPage extends StatefulWidget {
  const DibujoLobbyPage({super.key, required this.salaId});

  final int salaId;

  @override
  State<DibujoLobbyPage> createState() => _DibujoLobbyPageState();
}

class _DibujoLobbyPageState extends State<DibujoLobbyPage> {
  static const _opcionesRondas = [3, 5, 6, 8, 10, 12];

  final _reverb = ReverbService();
  Timer? _pulso;
  SalaDibujo? _sala;
  String? _error;
  bool _cargando = true;
  bool _saliendo = false;
  bool _abriendo = false;

  @override
  void initState() {
    super.initState();
    _cargar();
    _pulso = Timer.periodic(const Duration(seconds: 2), (_) => _refrescarJugadores());
  }

  @override
  void dispose() {
    _pulso?.cancel();
    _reverb.cerrar();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final api = context.read<SessionController>().api;
      var sala = await api.salaDibujo(widget.salaId);
      if (!sala.estoyDentro && sala.esperando) {
        sala = await api.unirseSalaDibujo(widget.salaId);
      }
      if (!mounted) {
        return;
      }
      if (sala.terminada) {
        setState(() {
          _error = 'Esta sala ya no existe.';
          _cargando = false;
        });
        return;
      }
      if (sala.enJuego && !sala.estoyDentro) {
        setState(() {
          _error = 'La partida ya empezó. Ya no puedes entrar.';
          _cargando = false;
        });
        return;
      }
      setState(() {
        _sala = sala;
        _error = null;
        _cargando = false;
      });
      await _escuchar();
      await _refrescarJugadores();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.detalle;
        _cargando = false;
      });
    }
  }

  Future<void> _refrescarJugadores() async {
    if (_saliendo || _abriendo) return;
    try {
      final sala = await context.read<SessionController>().api.salaDibujo(widget.salaId);
      if (!mounted || _saliendo || _abriendo) return;
      if (sala.terminada) {
        if (!_saliendo) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La sala se cerró.')));
          context.pop();
        }
        return;
      }
      setState(() => _sala = sala);
      _talVezJugar(sala);
    } on ApiException {
      // El aviso de la sala vuelve a pedir la lista.
    }
  }

  Future<void> _escuchar() async {
    final sesion = context.read<SessionController>();
    final token = sesion.token;
    if (token == null) {
      return;
    }
    await _reverb.escucharPrivado(
      token: token,
      tokenActual: () async => sesion.token ?? token,
      canal: 'private-dibujo.${widget.salaId}',
      eventos: {
        'dibujo.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted) {
            return;
          }
          final sala = SalaDibujo.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
          setState(() => _sala = sala);
          if (sala.terminada) {
            if (_saliendo) {
              return;
            }
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('La sala se cerró.')),
            );
            context.pop();
            return;
          }
          _talVezJugar(sala);
        },
      },
    );
  }

  void _talVezJugar(SalaDibujo sala) {
    if (!sala.enJuego || !sala.estoyDentro || _abriendo || !mounted) {
      return;
    }
    _abriendo = true;
    _reverb.cerrar();
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => DibujoPartidaPage(sala: sala),
          ),
        )
        .then((_) async {
          _abriendo = false;
          if (!mounted) {
            return;
          }
          final actual = _sala;
          if (actual != null && actual.enJuego) {
            setState(() {
              _sala = actual.copiar(estado: 'esperando');
              _error = null;
            });
          }
          await _escuchar();
          if (!mounted) {
            return;
          }
          await _recargarTrasPartida();
        });
  }

  Future<void> _recargarTrasPartida() async {
    try {
      final sala = await context.read<SessionController>().api.salaDibujo(widget.salaId);
      if (!mounted) {
        return;
      }
      if (sala.terminada) {
        if (_saliendo) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('La sala se cerró.')),
        );
        context.pop();
        return;
      }
      setState(() {
        _sala = sala;
        _error = null;
        _cargando = false;
      });
      _talVezJugar(sala);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      if (_sala != null) {
        if (!error.limiteExcedido) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error.detalle)),
          );
        }
        return;
      }
      setState(() {
        _error = error.detalle;
        _cargando = false;
      });
    }
  }

  Future<void> _configurar(int rondas) async {
    try {
      final sala = await context.read<SessionController>().api.configurarSalaDibujo(
            widget.salaId,
            rondas: rondas,
          );
      if (mounted) {
        setState(() => _sala = sala);
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _invitar() async {
    final sala = _sala;
    if (sala == null || !sala.soyAnfitrion || !sala.esperando) {
      return;
    }
    await invitarAmigosASala(
      context: context,
      juego: 'dibujo',
      salaId: sala.id,
      yaDentro: {for (final p in sala.participantes) p.usuarioId},
    );
  }

  Future<void> _iniciar() async {
    final sala = _sala;
    if (sala == null) {
      return;
    }
    try {
      final actual = await context.read<SessionController>().api.iniciarSalaDibujo(
            widget.salaId,
            rondas: sala.rondas,
          );
      if (mounted) {
        setState(() => _sala = actual);
        _talVezJugar(actual);
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _salir() async {
    if (_saliendo) {
      return;
    }
    _saliendo = true;
    try {
      await context.read<SessionController>().api.salirSalaDibujo(widget.salaId);
    } on ApiException {
    }
    if (mounted) {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _saliendo) {
          return;
        }
        _salir();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(child: _cuerpo()),
      ),
    );
  }

  Widget _cuerpo() {
    if (_cargando && _sala == null) {
      return const EstadoCarga(mensaje: 'Entrando a la sala...');
    }
    if (_sala == null) {
      return EstadoVacio(
        titulo: 'No se pudo abrir la sala',
        detalle: _error,
        accion: () => context.pop(),
        textoAccion: 'Volver',
      );
    }

    final sala = _sala!;
    final puedeConfigurar = sala.soyAnfitrion && sala.esperando;
    return DibujoLobbyVista(
      sala: sala,
      opcionesRondas: _opcionesRondas,
      onSalir: _salir,
      onRonda: puedeConfigurar ? _configurar : null,
      onInvitar: puedeConfigurar ? _invitar : null,
      onIniciar: puedeConfigurar && sala.jugadores >= 2 ? _iniciar : null,
    );
  }
}

/// Sala de espera de Dibujo rápido.
class DibujoLobbyVista extends StatelessWidget {
  const DibujoLobbyVista({
    super.key,
    required this.sala,
    required this.opcionesRondas,
    required this.onSalir,
    this.onRonda,
    this.onInvitar,
    this.onIniciar,
  });

  final SalaDibujo sala;
  final List<int> opcionesRondas;
  final VoidCallback onSalir;
  final ValueChanged<int>? onRonda;
  final VoidCallback? onInvitar;
  final VoidCallback? onIniciar;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _CabeceraDibujo(nombre: sala.nombre, onSalir: onSalir),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            children: [
              _TarjetaDibujo(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                child: Row(
                  children: [
                    const Icon(Icons.groups_rounded, color: Color(0xFF3D8BFF), size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${sala.jugadores}/8 jugadores  ·  ${sala.esperando ? 'Esperando...' : sala.estado}',
                        style: const TextStyle(
                          color: Color(0xFF2C3A6B),
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const _HuellaDibujo(),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _TarjetaDibujo(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.sync_rounded, color: Color(0xFF3D8BFF), size: 22),
                              SizedBox(width: 8),
                              Text(
                                'Rondas',
                                style: TextStyle(
                                  color: Color(0xFF2C3A6B),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            sala.soyAnfitrion
                                ? 'Elige cuántas rondas se jugarán antes de iniciar.'
                                : 'El anfitrión elige cuántas rondas se juegan.',
                            style: const TextStyle(
                              color: Color(0xFF5B4B8A),
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final n in opcionesRondas)
                                _PastillaRonda(
                                  numero: n,
                                  elegida: sala.rondas == n,
                                  onTap: onRonda == null ? null : () => onRonda!(n),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    const SizedBox(width: 78, height: 92, child: _GatoDibujo()),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _TarjetaDibujo(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.sports_esports_rounded, color: Color(0xFF3D8BFF), size: 22),
                        const SizedBox(width: 8),
                        Text(
                          'Jugadores (${sala.participantes.length}/8)',
                          style: const TextStyle(
                            color: Color(0xFF2C3A6B),
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final miembro in sala.participantes)
                      _FilaDibujo(miembro: miembro),
                  ],
                ),
              ),
              if (sala.esperando) ...[
                const SizedBox(height: 14),
                if (sala.soyAnfitrion) ...[
                  _BotonDibujo(
                    texto: 'Invitar amigos',
                    icono: Icons.person_add_alt_1_rounded,
                    colores: const [Color(0xFF5BA8FF), Color(0xFF2F7BFF)],
                    onPressed: onInvitar,
                  ),
                  const SizedBox(height: 10),
                  _BotonDibujo(
                    texto: 'Iniciar partida',
                    icono: Icons.play_arrow_rounded,
                    colores: const [Color(0xFFFFB15A), Color(0xFFF58B56)],
                    onPressed: onIniciar,
                  ),
                  const SizedBox(height: 12),
                  _AvisoDibujo(
                    texto: onIniciar != null
                        ? 'Uno dibuja y el resto adivina. El primero que acierta cierra la ronda.'
                        : 'Falta al menos otra persona para iniciar.',
                  ),
                ] else
                  const _AvisoDibujo(
                    texto: 'Espera a que quien creó la sala inicie la partida.',
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CabeceraDibujo extends StatelessWidget {
  const _CabeceraDibujo({required this.nombre, required this.onSalir});

  final String nombre;
  final VoidCallback onSalir;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          Material(
            color: Colors.white,
            shape: const CircleBorder(),
            elevation: 1,
            shadowColor: Aero.sombra,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onSalir,
              child: const SizedBox(
                width: 42,
                height: 42,
                child: Icon(Icons.arrow_back_rounded, color: Aero.tinta),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              nombre,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF2C3A6B),
                fontSize: 24,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Material(
            color: const Color(0xFFFFE0C8),
            borderRadius: BorderRadius.circular(99),
            child: InkWell(
              onTap: onSalir,
              borderRadius: BorderRadius.circular(99),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Text(
                  'Salir',
                  style: TextStyle(
                    color: Aero.naranjaRico,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TarjetaDibujo extends StatelessWidget {
  const _TarjetaDibujo({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xF2FFF8F4),
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: padding ?? const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: child,
      ),
    );
  }
}

class _PastillaRonda extends StatelessWidget {
  const _PastillaRonda({
    required this.numero,
    required this.elegida,
    required this.onTap,
  });

  final int numero;
  final bool elegida;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: elegida ? const Color(0xFFF58B56) : Colors.white,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (elegida) ...[
                const Icon(Icons.check_rounded, size: 16, color: Colors.white),
                const SizedBox(width: 4),
              ],
              Text(
                '$numero',
                style: TextStyle(
                  color: elegida ? Colors.white : const Color(0xFF2C3A6B),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilaDibujo extends StatelessWidget {
  const _FilaDibujo({required this.miembro});

  final ParticipanteDibujo miembro;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: miembro.esAnfitrion ? const Color(0xFF9CC7FF) : const Color(0x00FFFFFF),
        ),
      ),
      child: Row(
        children: [
          UserAvatar(
            url: miembro.fotoPerfilUrl,
            nombre: miembro.nombreUsuario,
            radio: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  miembro.nombreUsuario,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF2C3A6B),
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    InsigniaJuego(codigo: miembro.insignia),
                    if (miembro.esAnfitrion)
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.workspace_premium_rounded, size: 16, color: Color(0xFFF5B942)),
                          SizedBox(width: 2),
                          Text(
                            'Anfitrión',
                            style: TextStyle(
                              color: Color(0xFFF58B56),
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: Color(0xFF22A06B),
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}

class _BotonDibujo extends StatelessWidget {
  const _BotonDibujo({
    required this.texto,
    required this.icono,
    required this.colores,
    required this.onPressed,
  });

  final String texto;
  final IconData icono;
  final List<Color> colores;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: onPressed == null ? null : LinearGradient(colors: colores),
          color: onPressed == null ? Aero.reposo : null,
        ),
        child: TextButton.icon(
          onPressed: onPressed,
          icon: Icon(icono, color: onPressed == null ? Aero.secundaria : Colors.white),
          label: Text(
            texto,
            style: TextStyle(
              color: onPressed == null ? Aero.secundaria : Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
      ),
    );
  }
}

class _AvisoDibujo extends StatelessWidget {
  const _AvisoDibujo({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xE6FFFFFF),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          children: [
            const Icon(Icons.info_rounded, color: Color(0xFF3D8BFF), size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                texto,
                style: const TextStyle(
                  color: Color(0xFF3D4A66),
                  fontSize: 13,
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

class _HuellaDibujo extends StatelessWidget {
  const _HuellaDibujo();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 32,
      height: 28,
      child: CustomPaint(painter: _PintorHuellaDibujo()),
    );
  }
}

class _PintorHuellaDibujo extends CustomPainter {
  const _PintorHuellaDibujo();

  @override
  void paint(Canvas canvas, Size size) {
    final pintura = Paint()..color = const Color(0x55F0B48A);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(size.width * 0.55, size.height * 0.64), width: 14, height: 11),
      pintura,
    );
    canvas.drawCircle(Offset(size.width * 0.28, size.height * 0.40), 3, pintura);
    canvas.drawCircle(Offset(size.width * 0.48, size.height * 0.24), 3.2, pintura);
    canvas.drawCircle(Offset(size.width * 0.70, size.height * 0.30), 3, pintura);
    canvas.drawCircle(Offset(size.width * 0.84, size.height * 0.50), 2.6, pintura);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GatoDibujo extends StatelessWidget {
  const _GatoDibujo();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(painter: _PintorGatoDibujo());
  }
}

class _PintorGatoDibujo extends CustomPainter {
  const _PintorGatoDibujo();

  @override
  void paint(Canvas canvas, Size size) {
    final naranja = Paint()..color = const Color(0xFFFF9A45);
    final crema = Paint()..color = const Color(0xFFFFF6EC);
    final rosa = Paint()..color = const Color(0xFFFF8FA0);
    final cx = size.width * 0.48;
    final cy = size.height * 0.58;
    final rayo = Paint()
      ..color = const Color(0xFFFFC14D)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx - 6, 10), Offset(cx - 12, 2), rayo);
    canvas.drawLine(Offset(cx + 8, 8), Offset(cx + 10, 0), rayo);
    canvas.drawLine(Offset(cx + 18, 14), Offset(cx + 26, 6), rayo);

    final orejaIzq = Path()
      ..moveTo(cx - 20, cy - 8)
      ..lineTo(cx - 14, cy - 26)
      ..lineTo(cx - 4, cy - 12)
      ..close();
    final orejaDer = Path()
      ..moveTo(cx + 4, cy - 12)
      ..lineTo(cx + 16, cy - 26)
      ..lineTo(cx + 22, cy - 6)
      ..close();
    canvas.drawPath(orejaIzq, naranja);
    canvas.drawPath(orejaDer, naranja);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: 48, height: 40), naranja);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy + 7), width: 26, height: 16), crema);
    final ojo = Paint()
      ..color = const Color(0xFF3A2418)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCenter(center: Offset(cx - 8, cy - 2), width: 8, height: 6), 3.4, 2.4, false, ojo);
    canvas.drawArc(Rect.fromCenter(center: Offset(cx + 8, cy - 2), width: 8, height: 6), 3.5, 2.4, false, ojo);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy + 11), width: 12, height: 8), rosa);
    canvas.drawCircle(Offset(cx - 14, cy + 5), 3, rosa);
    canvas.drawCircle(Offset(cx + 14, cy + 5), 3, rosa);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx + 22, cy - 6), width: 16, height: 18), naranja);
    canvas.drawCircle(Offset(cx, cy + 22), 6, Paint()..color = const Color(0xFFF5B942));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
