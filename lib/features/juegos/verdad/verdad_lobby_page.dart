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
import 'package:miwichat_flutter/features/juegos/insignia_juego.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_models.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_partida_page.dart';
import 'package:provider/provider.dart';

class VerdadLobbyPage extends StatefulWidget {
  const VerdadLobbyPage({super.key, required this.salaId});

  final int salaId;

  @override
  State<VerdadLobbyPage> createState() => _VerdadLobbyPageState();
}

class _VerdadLobbyPageState extends State<VerdadLobbyPage> {
  final _reverb = ReverbService();
  Timer? _pulso;
  PartidaVerdad? _partida;
  bool _cargando = true;
  bool _abriendo = false;
  bool _saliendo = false;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
    _pulso = Timer.periodic(const Duration(seconds: 2), (_) => _refrescar());
  }

  @override
  void dispose() {
    _pulso?.cancel();
    _reverb.cerrar();
    super.dispose();
  }

  Future<void> _cargar({bool unirse = true}) async {
    try {
      final api = context.read<SessionController>().api;
      var sala = await api.salaVerdad(widget.salaId);
      if (unirse && !sala.estoyDentro && sala.esperando) {
        sala = await api.unirseSalaVerdad(widget.salaId);
      }
      final partida = await api.partidaVerdad(widget.salaId);
      if (!mounted || _saliendo) return;
      setState(() {
        _partida = partida;
        _cargando = false;
        _error = null;
      });
      await _escuchar();
      await _refrescar();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.detalle;
        _cargando = false;
      });
    }
  }

  Future<void> _refrescar() async {
    if (_saliendo || _abriendo) return;
    try {
      final partida = await context.read<SessionController>().api.partidaVerdad(widget.salaId);
      if (!mounted || _saliendo || _abriendo) return;
      setState(() => _partida = partida);
      _talVezJugar(partida);
    } on ApiException {
      // El siguiente aviso de la sala vuelve a pedir el estado.
    }
  }

  Future<void> _escuchar() async {
    final sesion = context.read<SessionController>();
    final token = sesion.token;
    if (token == null) return;
    await _reverb.escucharPrivado(
      token: token,
      tokenActual: () async => sesion.token ?? token,
      canal: 'private-verdad.${widget.salaId}',
      eventos: {
        'verdad.sala': (data) {
          final crudo = data['sala'];
          if (crudo is Map && mounted) {
            final sala = SalaVerdad.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
            if (sala.terminada && !_saliendo) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La sala se cerró.')));
              context.pop();
              return;
            }
          }
          _refrescar();
        },
        'verdad.estado': (data) {
          if (!mounted || _saliendo) return;
          final partida = PartidaVerdad.fromJson(asMap(data), yoId: sesion.usuario?.id);
          if (partida.sala.id == 0) {
            _refrescar();
            return;
          }
          setState(() => _partida = partida);
          _talVezJugar(partida);
        },
      },
    );
  }

  void _talVezJugar(PartidaVerdad partida) => _talVezJugarSala(partida.sala);

  void _talVezJugarSala(SalaVerdad sala) {
    if (!sala.enJuego || !sala.estoyDentro || _abriendo || !mounted) return;
    _abriendo = true;
    _reverb.cerrar();
    Navigator.of(context)
        .push<String>(MaterialPageRoute<String>(builder: (_) => VerdadPartidaPage(salaId: widget.salaId)))
        .then((resultado) async {
      _abriendo = false;
      if (!mounted) return;
      if (resultado == 'salio') {
        context.pop();
        return;
      }
      await _cargar(unirse: false);
    });
  }

  Future<void> _guardar(List<String> categorias, int rondas) async {
    if (_guardando) return;
    _guardando = true;
    try {
      final partida = await context.read<SessionController>().api.categoriasVerdad(widget.salaId, categorias, rondas);
      if (mounted) setState(() => _partida = partida);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    } finally {
      _guardando = false;
    }
  }

  Future<void> _consentir() async {
    try {
      final partida = await context.read<SessionController>().api.consentimientoVerdad(widget.salaId);
      if (mounted) setState(() => _partida = partida);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _iniciar() async {
    try {
      await context.read<SessionController>().api.iniciarVerdad(widget.salaId);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _salir() async {
    if (_saliendo) return;
    _saliendo = true;
    try {
      await context.read<SessionController>().api.salirSalaVerdad(widget.salaId);
    } on ApiException {
      // La pantalla se cierra aunque el servidor ya haya sacado a la persona.
    }
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final yo = context.read<SessionController>().usuario?.id;
    final partida = _partida;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _saliendo) return;
        _salir();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(child: _cuerpo(partida, yo)),
      ),
    );
  }

  Widget _cuerpo(PartidaVerdad? partida, int? yo) {
    if (_cargando && partida == null) {
      return const EstadoCarga(mensaje: 'Entrando a la sala...');
    }
    if (partida == null) {
      return EstadoVacio(
        titulo: 'No se pudo abrir la sala',
        detalle: _error,
        accion: () => context.pop(),
        textoAccion: 'Volver',
      );
    }
    final sala = partida.sala;
    return VerdadLobbyVista(
      partida: partida,
      yoId: yo,
      onSalir: _salir,
      onCategoria: !sala.soyAnfitrion || !sala.esperando
          ? null
          : (id, marca) {
              final siguientes = [...partida.categorias];
              if (marca) {
                if (!siguientes.contains(id)) siguientes.add(id);
              } else {
                siguientes.remove(id);
              }
              _guardar(siguientes, partida.rondas);
            },
      onRondas: sala.soyAnfitrion && sala.esperando
          ? (n) => _guardar(partida.categorias, n)
          : null,
      onConsentir: sala.esperando ? _consentir : null,
      onIniciar: sala.soyAnfitrion && sala.esperando && sala.jugadores >= 2
          ? _iniciar
          : null,
    );
  }
}

/// Sala de espera de Verdad o reto. El anfitrión elige categorías y vueltas;
/// el resto ve la misma pantalla y espera el inicio.
class VerdadLobbyVista extends StatelessWidget {
  const VerdadLobbyVista({
    super.key,
    required this.partida,
    required this.yoId,
    required this.onSalir,
    this.onCategoria,
    this.onRondas,
    this.onConsentir,
    this.onIniciar,
  });

  final PartidaVerdad partida;
  final int? yoId;
  final VoidCallback onSalir;
  final void Function(String id, bool marca)? onCategoria;
  final ValueChanged<int>? onRondas;
  final VoidCallback? onConsentir;
  final VoidCallback? onIniciar;

  static const opciones = [
    ('personales', 'Personales', Icons.person_rounded),
    ('intimas', 'Íntimas', Icons.work_rounded),
    ('trabajo', 'Trabajo', Icons.laptop_rounded),
    ('divertidas', 'Divertidas', Icons.celebration_rounded),
    ('eroticas', 'Eróticas +18', Icons.local_fire_department_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final sala = partida.sala;
    final consintio = yoId != null && partida.consentidos.contains(yoId);
    final erotica = partida.categorias.contains('eroticas');
    return Column(
      children: [
        _CabeceraSala(nombre: sala.nombre, onSalir: onSalir),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              _TarjetaSala(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.groups_rounded, color: Aero.naranjaRico, size: 22),
                        const SizedBox(width: 8),
                        Text(
                          '${sala.jugadores}/8 jugadores',
                          style: const TextStyle(
                            color: Aero.tinta,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    for (final miembro in sala.participantes)
                      _FilaJugador(miembro: miembro),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _TarjetaSala(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.grid_view_rounded, color: Color(0xFF5B4B8A), size: 22),
                        SizedBox(width: 8),
                        Text(
                          'Categorías',
                          style: TextStyle(
                            color: Aero.tinta,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final opcion in opciones)
                          _PastillaCategoria(
                            texto: opcion.$2,
                            icono: opcion.$3,
                            elegida: partida.categorias.contains(opcion.$1),
                            onTap: onCategoria == null
                                ? null
                                : () => onCategoria!(
                                      opcion.$1,
                                      !partida.categorias.contains(opcion.$1),
                                    ),
                          ),
                      ],
                    ),
                    if (erotica) ...[
                      const SizedBox(height: 12),
                      const _AvisoErotica(),
                    ],
                  ],
                ),
              ),
              if (erotica && !consintio) ...[
                const SizedBox(height: 14),
                _BotonNaranja(
                  texto: 'Acepto la categoría +18',
                  onPressed: onConsentir,
                ),
              ],
              const SizedBox(height: 14),
              _TarjetaSala(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.sync_rounded, color: Color(0xFF5B4B8A), size: 22),
                        const SizedBox(width: 8),
                        const Text(
                          'Vueltas',
                          style: TextStyle(
                            color: Aero.tinta,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const Spacer(),
                        for (var n = 1; n <= 3; n++) ...[
                          if (n > 1) const SizedBox(width: 8),
                          _CirculoVuelta(
                            numero: n,
                            elegida: partida.rondas == n,
                            onTap: onRondas == null ? null : () => onRondas!(n),
                          ),
                        ],
                      ],
                    ),
                    if (!sala.soyAnfitrion) ...[
                      const SizedBox(height: 12),
                      const Row(
                        children: [
                          Icon(Icons.hourglass_bottom_rounded, color: Color(0xFF5B4B8A), size: 22),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Espera a que quien creó la sala inicie la partida.',
                              style: TextStyle(
                                color: Color(0xFF5B4B8A),
                                fontWeight: FontWeight.w600,
                                height: 1.25,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (sala.soyAnfitrion) ...[
                      const SizedBox(height: 14),
                      _BotonNaranja(
                        texto: 'Iniciar partida',
                        onPressed: onIniciar,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CabeceraSala extends StatelessWidget {
  const _CabeceraSala({required this.nombre, required this.onSalir});

  final String nombre;
  final VoidCallback onSalir;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          _BotonRedondo(
            tooltip: 'Volver',
            onPressed: onSalir,
            child: const Icon(Icons.arrow_back_rounded, color: Aero.tinta),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              nombre,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Aero.tinta,
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const _RayosNaranja(),
          const SizedBox(width: 68, height: 54, child: _GatoSala()),
          const SizedBox(width: 4),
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

class _BotonRedondo extends StatelessWidget {
  const _BotonRedondo({
    required this.tooltip,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 1,
        shadowColor: Aero.sombra,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(width: 42, height: 42, child: Center(child: child)),
        ),
      ),
    );
  }
}

class _TarjetaSala extends StatelessWidget {
  const _TarjetaSala({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xF2FFF8F4),
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: child,
      ),
    );
  }
}

class _FilaJugador extends StatelessWidget {
  const _FilaJugador({required this.miembro});

  final ParticipanteVerdad miembro;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          UserAvatar(
            url: miembro.fotoPerfilUrl,
            nombre: miembro.nombreUsuario,
            radio: 22,
            online: true,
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
                    color: Aero.tinta,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    InsigniaJuego(codigo: miembro.insignia),
                    if (miembro.esAnfitrion)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFE8D6),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.star_rounded, size: 14, color: Aero.naranjaRico),
                            SizedBox(width: 3),
                            Text(
                              'Anfitrión',
                              style: TextStyle(
                                color: Aero.naranjaRico,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PastillaCategoria extends StatelessWidget {
  const _PastillaCategoria({
    required this.texto,
    required this.icono,
    required this.elegida,
    required this.onTap,
  });

  final String texto;
  final IconData icono;
  final bool elegida;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tinta = elegida ? Aero.naranjaRico : const Color(0xFF6E6788);
    return Material(
      color: elegida ? const Color(0xFFFFE4CC) : Colors.white,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (elegida) ...[
                const Icon(Icons.check_rounded, size: 16, color: Aero.naranjaRico),
                const SizedBox(width: 4),
              ],
              Icon(icono, size: 16, color: tinta),
              const SizedBox(width: 4),
              Text(
                texto,
                style: TextStyle(
                  color: tinta,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AvisoErotica extends StatelessWidget {
  const _AvisoErotica();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFE7F3FF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Padding(
        padding: EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_rounded, color: Color(0xFF3D8BFF), size: 20),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Eróticas es solo para mayores de 18 años, con la fecha de nacimiento en el perfil y con aceptación de cada persona. Las cartas son de conversación: se puede rechazar un reto y reportarlo.',
                style: TextStyle(
                  color: Color(0xFF3D4A66),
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

class _BotonNaranja extends StatelessWidget {
  const _BotonNaranja({required this.texto, required this.onPressed});

  final String texto;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: onPressed == null
              ? null
              : Aero.degradadoBoton,
          color: onPressed == null ? Aero.reposo : null,
        ),
        child: TextButton.icon(
          onPressed: onPressed,
          icon: Icon(
            Icons.check_rounded,
            color: onPressed == null ? Aero.secundaria : Colors.white,
          ),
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

class _CirculoVuelta extends StatelessWidget {
  const _CirculoVuelta({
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
      color: elegida ? Aero.naranjaRico : Colors.white,
      shape: elegida ? const StadiumBorder() : const CircleBorder(),
      child: InkWell(
        customBorder: elegida ? const StadiumBorder() : const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: elegida ? 46 : 34,
          height: 34,
          child: elegida
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.check_rounded, color: Colors.white, size: 14),
                    Text(
                      '$numero',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                )
              : Center(
                  child: Text(
                    '$numero',
                    style: const TextStyle(
                      color: Aero.tinta,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _RayosNaranja extends StatelessWidget {
  const _RayosNaranja();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 18,
      height: 28,
      child: CustomPaint(painter: _PintorRayos()),
    );
  }
}

class _PintorRayos extends CustomPainter {
  const _PintorRayos();

  @override
  void paint(Canvas canvas, Size size) {
    final trazo = Paint()
      ..color = const Color(0xFFFF8A3D)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(size.width * 0.2, size.height * 0.72), Offset(size.width * 0.85, size.height * 0.18), trazo);
    canvas.drawLine(Offset(size.width * 0.35, size.height * 0.88), Offset(size.width, size.height * 0.55), trazo);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Gato naranja asomado en la cabecera de la sala.
class _GatoSala extends StatelessWidget {
  const _GatoSala();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(painter: _PintorGato());
  }
}

class _PintorGato extends CustomPainter {
  const _PintorGato();

  @override
  void paint(Canvas canvas, Size size) {
    final naranja = Paint()..color = const Color(0xFFFF9A45);
    final naranjaOscuro = Paint()..color = const Color(0xFFF07A2A);
    final crema = Paint()..color = const Color(0xFFFFF6EC);
    final rosa = Paint()..color = const Color(0xFFFFB3A0);
    final tinta = Paint()..color = const Color(0xFF3A2418);
    final linea = Paint()
      ..color = const Color(0xFF3A2418)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final cx = size.width * 0.5;
    final cy = size.height * 0.58;

    final orejaIzq = Path()
      ..moveTo(cx - 20, cy - 6)
      ..lineTo(cx - 14, cy - 24)
      ..lineTo(cx - 4, cy - 10)
      ..close();
    final orejaDer = Path()
      ..moveTo(cx + 4, cy - 10)
      ..lineTo(cx + 16, cy - 24)
      ..lineTo(cx + 20, cy - 4)
      ..close();
    canvas.drawPath(orejaIzq, naranja);
    canvas.drawPath(orejaDer, naranja);
    final interiorIzq = Path()
      ..moveTo(cx - 16, cy - 8)
      ..lineTo(cx - 13, cy - 18)
      ..lineTo(cx - 8, cy - 10)
      ..close();
    final interiorDer = Path()
      ..moveTo(cx + 8, cy - 10)
      ..lineTo(cx + 14, cy - 18)
      ..lineTo(cx + 16, cy - 7)
      ..close();
    canvas.drawPath(interiorIzq, rosa);
    canvas.drawPath(interiorDer, rosa);

    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy), width: 44, height: 34),
      naranja,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx - 8, cy - 8), width: 10, height: 6),
      naranjaOscuro,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx + 2, cy - 10), width: 8, height: 5),
      naranjaOscuro,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 6), width: 26, height: 16),
      crema,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx - 12, cy + 2), width: 8, height: 5),
      rosa,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx + 12, cy + 2), width: 8, height: 5),
      rosa,
    );

    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx - 8, cy - 1), width: 8, height: 6),
      3.4,
      2.4,
      false,
      linea,
    );
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx + 8, cy - 1), width: 8, height: 6),
      3.5,
      2.4,
      false,
      linea,
    );
    canvas.drawCircle(Offset(cx, cy + 4), 1.6, tinta);
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx - 3.2, cy + 7), width: 6, height: 5),
      0.15,
      2.7,
      false,
      linea,
    );
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx + 3.2, cy + 7), width: 6, height: 5),
      0.3,
      2.7,
      false,
      linea,
    );

    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx - 16, cy + 16), width: 16, height: 10),
      crema,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx + 16, cy + 16), width: 16, height: 10),
      crema,
    );
    canvas.drawCircle(Offset(cx - 18, cy + 16), 1.3, rosa);
    canvas.drawCircle(Offset(cx - 14, cy + 17), 1.3, rosa);
    canvas.drawCircle(Offset(cx + 14, cy + 17), 1.3, rosa);
    canvas.drawCircle(Offset(cx + 18, cy + 16), 1.3, rosa);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
