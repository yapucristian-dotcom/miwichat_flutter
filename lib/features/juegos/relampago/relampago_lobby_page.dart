import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/app_form.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:miwichat_flutter/features/juegos/insignia_juego.dart';
import 'package:miwichat_flutter/features/juegos/invitar_amigos_sala.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_models.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_partida_page.dart';
import 'package:provider/provider.dart';

class RelampagoLobbyPage extends StatefulWidget {
  const RelampagoLobbyPage({super.key, required this.salaId});

  final int salaId;

  @override
  State<RelampagoLobbyPage> createState() => _RelampagoLobbyPageState();
}

class _RelampagoLobbyPageState extends State<RelampagoLobbyPage> {
  final _reverb = ReverbService();
  Timer? _pulso;
  SalaRelampago? _sala;
  String? _error;
  bool _cargando = true;
  bool _abriendo = false;
  bool _saliendo = false;
  List<CatalogoItem> _idiomas = [];
  List<CatalogoItem> _paises = [];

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
      final catalogos = await Future.wait([
        api.idiomas(),
        api.paises(),
        api.salaRelampago(widget.salaId),
      ]);
      var sala = catalogos[2] as SalaRelampago;
      if (!sala.estoyDentro && sala.esperando) {
        sala = await api.unirseSalaRelampago(widget.salaId);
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
        _idiomas = catalogos[0] as List<CatalogoItem>;
        _paises = catalogos[1] as List<CatalogoItem>;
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
      final sala = await context.read<SessionController>().api.salaRelampago(widget.salaId);
      if (!mounted || _saliendo || _abriendo) return;
      if (sala.terminada) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La sala se cerró.')));
        context.pop();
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
      canal: 'private-relampago.${widget.salaId}',
      eventos: {
        'relampago.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted) {
            return;
          }
          final sala = SalaRelampago.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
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

  void _talVezJugar(SalaRelampago sala) {
    if (!sala.enJuego || !sala.estoyDentro || _abriendo || !mounted) {
      return;
    }
    _abriendo = true;
    _reverb.cerrar();
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => RelampagoPartidaPage(sala: sala),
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
      final sala = await context.read<SessionController>().api.salaRelampago(widget.salaId);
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

  Future<void> _configurar({
    required String modo,
    int? idiomaId,
    int? paisId,
  }) async {
    try {
      final sala = await context.read<SessionController>().api.configurarSalaRelampago(
            widget.salaId,
            modo: modo,
            idiomaId: idiomaId,
            paisId: paisId,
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

  Future<void> _elegirIdioma() async {
    final sala = _sala;
    if (sala == null || _idiomas.isEmpty) {
      return;
    }
    final elegido = await elegirDeLista<CatalogoItem>(
      context: context,
      titulo: 'Idioma de las preguntas',
      opciones: _idiomas,
      etiqueta: (item) => item.nombre,
      actual: sala.idioma,
      igual: (a, b) => a.id == b.id,
      conBusqueda: true,
    );
    if (elegido == null || !mounted) {
      return;
    }
    await _configurar(modo: 'idioma', idiomaId: elegido.id);
  }

  Future<void> _elegirPais() async {
    final sala = _sala;
    if (sala == null || _paises.isEmpty) {
      return;
    }
    final elegido = await elegirDeLista<CatalogoItem>(
      context: context,
      titulo: 'País de las preguntas',
      opciones: _paises,
      etiqueta: (item) => '${item.emoji ?? ''} ${item.nombre}'.trim(),
      actual: sala.pais,
      igual: (a, b) => a.id == b.id,
      conBusqueda: true,
    );
    if (elegido == null || !mounted) {
      return;
    }
    await _configurar(modo: 'pais', paisId: elegido.id);
  }

  Future<void> _invitar() async {
    final sala = _sala;
    if (sala == null || !sala.soyAnfitrion || !sala.esperando) {
      return;
    }
    await invitarAmigosASala(
      context: context,
      juego: 'relampago',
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
      final actual = await context.read<SessionController>().api.iniciarSalaRelampago(
            widget.salaId,
            modo: sala.modo,
            idiomaId: sala.idioma?.id,
            paisId: sala.pais?.id,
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
      await context.read<SessionController>().api.salirSalaRelampago(widget.salaId);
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
    final perfil = context.read<SessionController>().usuario;
    final puedeConfigurar = sala.soyAnfitrion && sala.esperando;
    return RelampagoLobbyVista(
      sala: sala,
      onSalir: _salir,
      onInvitar: puedeConfigurar ? _invitar : null,
      onGeneral: puedeConfigurar ? () => _configurar(modo: 'general') : null,
      onIdioma: puedeConfigurar
          ? () => _configurar(
                modo: 'idioma',
                idiomaId: sala.idioma?.id ??
                    perfil?.idiomas.where((item) => item.esPrincipal).firstOrNull?.id ??
                    perfil?.idiomas.firstOrNull?.id,
              )
          : null,
      onPais: puedeConfigurar
          ? () => _configurar(
                modo: 'pais',
                paisId: sala.pais?.id ?? perfil?.perfil.pais?.id,
              )
          : null,
      onElegirIdioma: puedeConfigurar ? _elegirIdioma : null,
      onElegirPais: puedeConfigurar ? _elegirPais : null,
      onIniciar: sala.soyAnfitrion && sala.esperando && sala.jugadores >= 2
          ? _iniciar
          : null,
    );
  }
}

/// Sala de espera de Preguntas relámpago.
class RelampagoLobbyVista extends StatelessWidget {
  const RelampagoLobbyVista({
    super.key,
    required this.sala,
    required this.onSalir,
    this.onInvitar,
    this.onGeneral,
    this.onIdioma,
    this.onPais,
    this.onElegirIdioma,
    this.onElegirPais,
    this.onIniciar,
  });

  final SalaRelampago sala;
  final VoidCallback onSalir;
  final VoidCallback? onInvitar;
  final VoidCallback? onGeneral;
  final VoidCallback? onIdioma;
  final VoidCallback? onPais;
  final VoidCallback? onElegirIdioma;
  final VoidCallback? onElegirPais;
  final VoidCallback? onIniciar;

  @override
  Widget build(BuildContext context) {
    final puedeIniciar = onIniciar != null;
    return Column(
      children: [
        _CabeceraLobby(
          nombre: sala.nombre,
          onSalir: onSalir,
          onInvitar: onInvitar,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              _TarjetaLobby(
                padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                child: Row(
                  children: [
                    const SizedBox(width: 78, height: 72, child: _GatosSala()),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sala.nombre,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF2C3A6B),
                              fontWeight: FontWeight.w800,
                              fontSize: 22,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Sala #${sala.id} · ${sala.jugadores} jugadores',
                            style: const TextStyle(
                              color: Color(0xFF5B4B8A),
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          if (sala.esperando) ...[
                            const SizedBox(height: 4),
                            const Row(
                              children: [
                                Icon(Icons.circle, size: 8, color: Color(0xFF22A06B)),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Esperando a más jugadores...',
                                    style: TextStyle(
                                      color: Color(0xFF5B4B8A),
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const _Huellas(),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Row(
                children: [
                  Icon(Icons.help_rounded, color: Color(0xFF3D8BFF), size: 22),
                  SizedBox(width: 8),
                  Text(
                    'Modo de preguntas',
                    style: TextStyle(
                      color: Color(0xFF2C3A6B),
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                sala.soyAnfitrion
                    ? 'Elige antes de iniciar: generales, de un idioma o del país del perfil.'
                    : 'El anfitrión elige el tipo de preguntas.',
                style: const TextStyle(color: Color(0xFF5B4B8A), fontSize: 13),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _PastillaModo(
                      texto: 'General',
                      icono: Icons.star_rounded,
                      elegida: sala.modo == 'general',
                      onTap: onGeneral,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PastillaModo(
                      texto: 'Idioma',
                      icono: Icons.language_rounded,
                      elegida: sala.modo == 'idioma',
                      onTap: onIdioma,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PastillaModo(
                      texto: 'País',
                      icono: Icons.flag_rounded,
                      elegida: sala.modo == 'pais',
                      onTap: onPais,
                    ),
                  ),
                ],
              ),
              if (sala.modo == 'idioma') ...[
                const SizedBox(height: 8),
                _BotonDetalle(
                  icono: Icons.language_rounded,
                  texto: sala.idioma?.nombre ?? 'Elegir idioma',
                  onTap: onElegirIdioma,
                ),
              ],
              if (sala.modo == 'pais') ...[
                const SizedBox(height: 8),
                _BotonDetalle(
                  icono: Icons.public_rounded,
                  texto: sala.pais == null
                      ? 'Elegir país'
                      : '${sala.pais!.emoji ?? ''} ${sala.pais!.nombre}'.trim(),
                  onTap: onElegirPais,
                ),
              ],
              const SizedBox(height: 16),
              _TarjetaLobby(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.groups_rounded, color: Color(0xFF5B4B8A), size: 22),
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
                    const SizedBox(height: 12),
                    for (final miembro in sala.participantes)
                      _FilaJugador(miembro: miembro),
                  ],
                ),
              ),
              if (sala.esperando) ...[
                const SizedBox(height: 16),
                if (sala.soyAnfitrion) ...[
                  _BotonAncho(
                    texto: 'Invitar amigos',
                    icono: Icons.person_add_alt_1_rounded,
                    colores: const [Color(0xFF5BA8FF), Color(0xFF2F7BFF)],
                    onPressed: onInvitar,
                    flecha: true,
                  ),
                  const SizedBox(height: 10),
                  _BotonAncho(
                    texto: 'Iniciar partida',
                    icono: Icons.play_arrow_rounded,
                    colores: const [Color(0xFFFFB15A), Color(0xFFF58B56)],
                    onPressed: onIniciar,
                  ),
                  const SizedBox(height: 12),
                  _AvisoLobby(
                    texto: puedeIniciar
                        ? 'Se jugarán 10 preguntas. El primero que acierte se lleva el punto.'
                        : 'Falta al menos otra persona para iniciar.',
                  ),
                ] else
                  const _AvisoLobby(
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

class _CabeceraLobby extends StatelessWidget {
  const _CabeceraLobby({
    required this.nombre,
    required this.onSalir,
    required this.onInvitar,
  });

  final String nombre;
  final VoidCallback onSalir;
  final VoidCallback? onInvitar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          _CirculoLobby(
            tooltip: 'Volver',
            onPressed: onSalir,
            icono: Icons.arrow_back_rounded,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              nombre,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF2C3A6B),
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const _RayosLobby(),
          const SizedBox(width: 6),
          if (onInvitar != null) ...[
            _CirculoLobby(
              tooltip: 'Invitar amigos',
              onPressed: onInvitar!,
              icono: Icons.person_add_alt_1_rounded,
              color: const Color(0xFF5B4B8A),
            ),
            const SizedBox(width: 8),
          ],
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

class _CirculoLobby extends StatelessWidget {
  const _CirculoLobby({
    required this.tooltip,
    required this.onPressed,
    required this.icono,
    this.color = Aero.tinta,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final IconData icono;
  final Color color;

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
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icono, color: color),
          ),
        ),
      ),
    );
  }
}

class _TarjetaLobby extends StatelessWidget {
  const _TarjetaLobby({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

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
        padding: padding ?? const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: child,
      ),
    );
  }
}

class _PastillaModo extends StatelessWidget {
  const _PastillaModo({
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
    return Material(
      color: elegida ? const Color(0xFFF58B56) : Colors.white,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (elegida) ...[
                const Icon(Icons.check_rounded, size: 16, color: Colors.white),
                const SizedBox(width: 2),
              ],
              Icon(
                icono,
                size: 16,
                color: elegida ? Colors.white : const Color(0xFF5B4B8A),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  texto,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: elegida ? Colors.white : const Color(0xFF2C3A6B),
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BotonDetalle extends StatelessWidget {
  const _BotonDetalle({
    required this.icono,
    required this.texto,
    required this.onTap,
  });

  final IconData icono;
  final String texto;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(icono, size: 18, color: const Color(0xFF5B4B8A)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  texto,
                  style: const TextStyle(
                    color: Color(0xFF2C3A6B),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Icon(Icons.expand_more_rounded, color: Color(0xFF5B4B8A)),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilaJugador extends StatelessWidget {
  const _FilaJugador({required this.miembro});

  final ParticipanteRelampago miembro;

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
                      const Text(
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
          ),
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: Color(0xFF22A06B),
              shape: BoxShape.circle,
            ),
          ),
          if (miembro.esAnfitrion) ...[
            const SizedBox(width: 6),
            const Icon(Icons.workspace_premium_rounded, color: Color(0xFFF5B942), size: 26),
          ],
        ],
      ),
    );
  }
}

class _BotonAncho extends StatelessWidget {
  const _BotonAncho({
    required this.texto,
    required this.icono,
    required this.colores,
    required this.onPressed,
    this.flecha = false,
  });

  final String texto;
  final IconData icono;
  final List<Color> colores;
  final VoidCallback? onPressed;
  final bool flecha;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: onPressed == null
              ? null
              : LinearGradient(colors: colores),
          color: onPressed == null ? Aero.reposo : null,
        ),
        child: TextButton(
          onPressed: onPressed,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icono, color: onPressed == null ? Aero.secundaria : Colors.white),
              const SizedBox(width: 8),
              Text(
                texto,
                style: TextStyle(
                  color: onPressed == null ? Aero.secundaria : Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              if (flecha) ...[
                const Spacer(),
                Icon(
                  Icons.chevron_right_rounded,
                  color: onPressed == null ? Aero.secundaria : Colors.white,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AvisoLobby extends StatelessWidget {
  const _AvisoLobby({required this.texto});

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
            const _Huellas(),
          ],
        ),
      ),
    );
  }
}

class _Huellas extends StatelessWidget {
  const _Huellas();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 36,
      height: 32,
      child: CustomPaint(painter: _PintorHuellas()),
    );
  }
}

class _PintorHuellas extends CustomPainter {
  const _PintorHuellas();

  @override
  void paint(Canvas canvas, Size size) {
    final pintura = Paint()..color = const Color(0x55F0B48A);
    canvas.drawOval(Rect.fromCenter(center: Offset(size.width * 0.55, size.height * 0.62), width: 16, height: 12), pintura);
    canvas.drawCircle(Offset(size.width * 0.28, size.height * 0.38), 3.2, pintura);
    canvas.drawCircle(Offset(size.width * 0.48, size.height * 0.22), 3.4, pintura);
    canvas.drawCircle(Offset(size.width * 0.70, size.height * 0.28), 3.2, pintura);
    canvas.drawCircle(Offset(size.width * 0.84, size.height * 0.48), 2.8, pintura);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RayosLobby extends StatelessWidget {
  const _RayosLobby();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 16,
      height: 24,
      child: CustomPaint(painter: _PintorRayosLobby()),
    );
  }
}

class _PintorRayosLobby extends CustomPainter {
  const _PintorRayosLobby();

  @override
  void paint(Canvas canvas, Size size) {
    final trazo = Paint()
      ..color = const Color(0xFFFF8A3D)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, size.height * 0.7), Offset(size.width * 0.7, size.height * 0.15), trazo);
    canvas.drawLine(Offset(size.width * 0.25, size.height), Offset(size.width, size.height * 0.45), trazo);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GatosSala extends StatelessWidget {
  const _GatosSala();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(painter: _PintorGatosSala());
  }
}

class _PintorGatosSala extends CustomPainter {
  const _PintorGatosSala();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.52),
      size.width * 0.46,
      Paint()..color = const Color(0xFFD7EEFF),
    );
    _gato(canvas, Offset(size.width * 0.38, size.height * 0.58), const Color(0xFFFF9A45), 1);
    _gato(canvas, Offset(size.width * 0.64, size.height * 0.50), const Color(0xFF7E8BB5), 0.86);
    canvas.drawCircle(
      Offset(size.width * 0.78, size.height * 0.78),
      9,
      Paint()..color = const Color(0xFF3D8BFF),
    );
    final corona = Path()
      ..moveTo(size.width * 0.70, size.height * 0.80)
      ..lineTo(size.width * 0.74, size.height * 0.72)
      ..lineTo(size.width * 0.78, size.height * 0.78)
      ..lineTo(size.width * 0.82, size.height * 0.72)
      ..lineTo(size.width * 0.86, size.height * 0.80)
      ..close();
    canvas.drawPath(corona, Paint()..color = Colors.white);
  }

  void _gato(Canvas canvas, Offset centro, Color color, double escala) {
    final cuerpo = Paint()..color = color;
    final crema = Paint()..color = const Color(0xFFFFF6EC);
    canvas.drawOval(
      Rect.fromCenter(center: centro, width: 34 * escala, height: 28 * escala),
      cuerpo,
    );
    final orejaIzq = Path()
      ..moveTo(centro.dx - 12 * escala, centro.dy - 8 * escala)
      ..lineTo(centro.dx - 8 * escala, centro.dy - 20 * escala)
      ..lineTo(centro.dx - 2 * escala, centro.dy - 10 * escala)
      ..close();
    final orejaDer = Path()
      ..moveTo(centro.dx + 2 * escala, centro.dy - 10 * escala)
      ..lineTo(centro.dx + 9 * escala, centro.dy - 20 * escala)
      ..lineTo(centro.dx + 13 * escala, centro.dy - 7 * escala)
      ..close();
    canvas.drawPath(orejaIzq, cuerpo);
    canvas.drawPath(orejaDer, cuerpo);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(centro.dx, centro.dy + 4 * escala),
        width: 18 * escala,
        height: 12 * escala,
      ),
      crema,
    );
    final ojo = Paint()
      ..color = const Color(0xFF3A2418)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(centro.dx - 5 * escala, centro.dy - 1 * escala), width: 6 * escala, height: 4 * escala),
      3.4,
      2.4,
      false,
      ojo,
    );
    canvas.drawArc(
      Rect.fromCenter(center: Offset(centro.dx + 5 * escala, centro.dy - 1 * escala), width: 6 * escala, height: 4 * escala),
      3.5,
      2.4,
      false,
      ojo,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
