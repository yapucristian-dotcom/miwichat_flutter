import 'dart:async';

import 'package:crazy_game/game/audio/bgm_controller.dart';
import 'package:crazy_game/game/core/models/mobile_catalogo.dart';
import 'package:crazy_game/game/core/models/nombres_mapa.dart';
import 'package:crazy_game/widgets/retrato_mobile.dart';
import 'package:crazy_game/widgets/vista_previa_mapa.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_models.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_seleccion_mobile_page.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_partida_page.dart';
import 'package:miwichat_flutter/features/juegos/invitar_amigos_sala.dart';
import 'package:provider/provider.dart';

class CrazycatLobbyPage extends StatefulWidget {
  const CrazycatLobbyPage({super.key, required this.salaId});

  final int salaId;

  @override
  State<CrazycatLobbyPage> createState() => _CrazycatLobbyPageState();
}

class _CrazycatLobbyPageState extends State<CrazycatLobbyPage> {
  final _reverb = ReverbService();
  Timer? _pulso;
  SalaCrazycat? _sala;
  String? _error;
  bool _cargando = true;
  bool _saliendo = false;
  bool _abriendo = false;

  /// La partida que acabamos de cerrar sigue en el servidor un momento.
  /// No hay que volver a entrar hasta que la sala quede en espera.
  bool _esperarNuevaPartida = false;
  final _textoChat = TextEditingController();
  final _chat = <({int id, String nombre, String texto})>[];

  @override
  void initState() {
    super.initState();
    BgmController.warmUp();
    _cargar();
    _pulso = Timer.periodic(const Duration(seconds: 2), (_) => _refrescarJugadores());
  }

  @override
  void dispose() {
    _pulso?.cancel();
    _textoChat.dispose();
    _reverb.cerrar();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final api = context.read<SessionController>().api;
      var sala = await api.salaCrazycat(widget.salaId);
      if (sala.miSlot == null && sala.esperando) {
        sala = await api.unirseSalaCrazycat(widget.salaId);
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
      if (sala.enJuego && sala.miSlot == null) {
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
      final sala = await context.read<SessionController>().api.salaCrazycat(widget.salaId);
      if (!mounted || _saliendo || _abriendo) return;
      if (sala.terminada) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La sala se cerro.')));
        context.pop();
        return;
      }
      setState(() => _sala = sala);
      await _cerrarSiLaPartidaYaAcabo();
      if (!mounted || _saliendo || _abriendo) return;
      final vigente = _sala;
      if (vigente != null) {
        _talVezJugar(vigente);
      }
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
      canal: 'private-crazycat.${widget.salaId}',
      eventos: {
        'crazycat.chat': (data) {
          final crudo = data['mensaje'];
          if (crudo is! Map || !mounted) {
            return;
          }
          _anotarChat(asMap(crudo));
        },
        'crazycat.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted) {
            return;
          }
          final sala = SalaCrazycat.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
          setState(() => _sala = sala);
          if (sala.terminada) {
            if (_saliendo) {
              return;
            }
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('La sala se cerro.')),
            );
            context.pop();
            return;
          }
          _cerrarSiLaPartidaYaAcabo();
          _talVezJugar(sala);
        },
      },
    );
  }

  void _talVezJugar(SalaCrazycat sala) {
    if (!sala.enJuego) {
      _esperarNuevaPartida = false;
    }
    if (_esperarNuevaPartida || !sala.enJuego || sala.miSlot == null || _abriendo || !mounted) {
      return;
    }
    _abriendo = true;
    // El lobby y la partida usan el mismo canal. Hay que cerrar el del lobby
    // antes de abrir la partida: si siguen los dos, cada snapshot se procesa
    // dos veces y la siguiente ronda se siente lenta.
    _abrirPartida(sala);
  }

  Future<void> _abrirPartida(SalaCrazycat sala) async {
    await _reverb.cerrar();
    if (!mounted) {
      _abriendo = false;
      return;
    }
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => CrazycatPartidaPage(sala: sala),
          ),
        )
        .then((_) async {
          _abriendo = false;
          _esperarNuevaPartida = true;
          try {
            await BgmController.callar().timeout(
              const Duration(milliseconds: 800),
            );
          } catch (_) {}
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
          await _cerrarSiLaPartidaYaAcabo();
          if (!mounted) {
            return;
          }
          await _recargarTrasPartida();
        });
  }

  /// El invitado puede volver antes de que el anfitrión cierre. Si el
  /// servidor ya tiene el fin, se pasa la sala a espera para poder jugar otra.
  Future<void> _cerrarSiLaPartidaYaAcabo() async {
    final sala = _sala;
    if (!_esperarNuevaPartida ||
        sala == null ||
        !sala.enJuego ||
        sala.miSlot == null ||
        _saliendo) {
      return;
    }
    try {
      final api = context.read<SessionController>().api;
      final datos = await api.sincronizarCrazycat(widget.salaId);
      if (!mounted || _saliendo) {
        return;
      }
      if (!datos.enJuego) {
        return;
      }
      if (datos.estado?['phase']?.toString() != 'gameOver') {
        return;
      }
      final cerrada = await api.terminarPartidaCrazycat(widget.salaId);
      if (!mounted) {
        return;
      }
      final sigoDentro = cerrada.miSlot != null ||
          cerrada.participantes.any(
            (persona) =>
                persona.usuarioId ==
                context.read<SessionController>().usuario?.id,
          );
      if (!sigoDentro) {
        final reentrada = await api.unirseSalaCrazycat(widget.salaId);
        if (mounted) {
          setState(() => _sala = reentrada);
        }
        return;
      }
      setState(() => _sala = cerrada);
    } on ApiException {
      // El siguiente pulso lo reintenta.
    }
  }

  Future<void> _recargarTrasPartida() async {
    try {
      final sala = await context.read<SessionController>().api.salaCrazycat(widget.salaId);
      if (!mounted) {
        return;
      }
      if (sala.terminada) {
        if (_saliendo) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('La sala se cerro.')),
        );
        context.pop();
        return;
      }
      setState(() {
        _sala = sala;
        _error = null;
        _cargando = false;
      });
      await _cerrarSiLaPartidaYaAcabo();
      if (!mounted) {
        return;
      }
      final vigente = _sala;
      if (vigente != null) {
        _talVezJugar(vigente);
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      // Un 429 al recargar no puede tapar la sala: el jugador acaba de
      // terminar una partida y tiene que poder iniciar la siguiente.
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

  Future<void> _equipo(int equipo) async {
    try {
      final sala = await context
          .read<SessionController>()
          .api
          .equipoSalaCrazycat(widget.salaId, equipo);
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
      juego: 'crazycat',
      salaId: sala.id,
      yaDentro: {for (final p in sala.participantes) p.usuarioId},
    );
  }

  String _miMobile(SalaCrazycat sala) {
    final yo = context.read<SessionController>().usuario?.id;
    for (final item in sala.participantes) {
      if (item.usuarioId == yo) {
        return item.mobile;
      }
    }
    return 'ovillotanque';
  }

  bool _yoListo(SalaCrazycat sala) {
    final yo = context.read<SessionController>().usuario?.id;
    for (final item in sala.participantes) {
      if (item.usuarioId == yo) {
        return item.listo;
      }
    }
    return false;
  }

  void _anotarChat(Map<String, dynamic> mensaje) {
    final id = asInt(mensaje['id']) ?? 0;
    final texto = asString(mensaje['texto']) ?? '';
    if (texto.isEmpty || _chat.any((linea) => linea.id == id && id != 0)) {
      return;
    }
    setState(() {
      _chat.add((
        id: id,
        nombre: asString(mensaje['nombre_usuario']) ?? 'Jugador',
        texto: texto,
      ));
      if (_chat.length > 20) {
        _chat.removeAt(0);
      }
    });
  }

  Future<void> _enviarChat() async {
    final texto = _textoChat.text.trim();
    if (texto.isEmpty) {
      return;
    }
    _textoChat.clear();
    try {
      final mensaje = await context.read<SessionController>().api.chatSalaCrazycat(
        widget.salaId,
        texto,
      );
      if (mounted) {
        _anotarChat(mensaje);
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _escenario({String? mapa, int? segundos, bool? ssSiempre, String? modo}) async {
    try {
      final sala = await context.read<SessionController>().api.escenarioSalaCrazycat(
        widget.salaId,
        mapa: mapa,
        segundosTurno: segundos,
        ssSiempre: ssSiempre,
        modo: modo,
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

  bool _yoCoraza(SalaCrazycat sala) {
    final yo = context.read<SessionController>().usuario?.id;
    for (final item in sala.participantes) {
      if (item.usuarioId == yo) {
        return item.coraza;
      }
    }
    return false;
  }

  Future<void> _elegirMobile(String mobile, {bool? coraza}) async {
    try {
      final sala = await context.read<SessionController>().api.mobileSalaCrazycat(
        widget.salaId,
        mobile,
        coraza: coraza,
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

  Future<void> _marcarListo(SalaCrazycat sala) async {
    try {
      final actualizada = await context.read<SessionController>().api.listoSalaCrazycat(
        widget.salaId,
        listo: !_yoListo(sala),
      );
      if (mounted) {
        setState(() => _sala = actualizada);
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _iniciar() async {
    try {
      final sala = await context.read<SessionController>().api.iniciarSalaCrazycat(widget.salaId);
      if (mounted) {
        setState(() => _sala = sala);
        _talVezJugar(sala);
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
      await context.read<SessionController>().api.salirSalaCrazycat(widget.salaId);
    } on ApiException {
      // Si ya cerro, igual volvemos.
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
        body: SafeArea(
          child: Column(
            children: [
              _cabecera(),
              Expanded(child: _cuerpo()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cabecera() {
    final enLinea = _sala?.jugadores ?? 0;
    final puedeInvitar = _sala != null && _sala!.soyAnfitrion && _sala!.esperando;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Volver',
            onPressed: _salir,
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: Aero.tinta),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  'SALA #${widget.salaId}',
                  style: const TextStyle(
                    color: Aero.tinta,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: Aero.conectado,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'En línea: $enLinea',
                      style: const TextStyle(color: Aero.secundaria, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (puedeInvitar)
            IconButton(
              tooltip: 'Invitar amigos',
              onPressed: _invitar,
              icon: const Icon(Icons.person_add_alt_1_outlined, color: Aero.tinta),
            ),
          _SalirPastilla(onPressed: _salir),
        ],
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
    // Tras volver de una partida el servidor puede seguir un momento en
    // en_juego. Si se oculta la sala, el segundo jugador se queda sin botones.
    final enEspera = sala.esperando || _esperarNuevaPartida;
    final naranjas = sala.delEquipo(0);
    final azules = sala.delEquipo(1);
    final puedeIniciar =
        sala.soyAnfitrion && sala.esperando && sala.jugadores >= 2 && sala.hayAmbosEquipos;
    final anfitrion = sala.soyAnfitrion && sala.esperando;
    final minutos = sala.segundosTurno ~/ 60;
    final resto = (sala.segundosTurno % 60).toString().padLeft(2, '0');

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Espacio.base,
        Espacio.sm,
        Espacio.base,
        Espacio.lg,
      ),
      children: [
        _Tarjeta(
          child: Row(
            children: [
              const Icon(Icons.schedule_rounded, size: 18, color: Aero.secundaria),
              const SizedBox(width: 6),
              Text('Tiempo: $minutos:$resto', style: _estiloDato),
              const SizedBox(width: 10),
              const Icon(Icons.groups_rounded, size: 18, color: Aero.secundaria),
              const SizedBox(width: 4),
              Text(sala.modo.replaceAll('v', ' vs '), style: _estiloDato),
              const Spacer(),
              const Icon(Icons.emoji_events_outlined, size: 18, color: Aero.secundaria),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  enEspera ? 'Esperando...' : sala.estado,
                  overflow: TextOverflow.ellipsis,
                  style: _estiloDato,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Espacio.base),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _ColumnaEquipo(
                titulo: 'Equipo Naranja',
                icono: const _IconoCorona(),
                fondo: const Color(0xFFFFF4EC),
                borde: const Color(0xFFFFE0C8),
                tinta: const Color(0xFFF58B56),
                miembros: naranjas,
                baseSlot: 0,
                cupos: sala.cuposPorEquipo,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ColumnaEquipo(
                titulo: 'Equipo Azul',
                icono: const Icon(Icons.star_outline_rounded, size: 18, color: Color(0xFF5BA3F5)),
                fondo: const Color(0xFFEEF6FF),
                borde: const Color(0xFFD6E8FF),
                tinta: const Color(0xFF5BA3F5),
                miembros: azules,
                baseSlot: 4,
                cupos: sala.cuposPorEquipo,
              ),
            ),
          ],
        ),
        const SizedBox(height: Espacio.lg),
        if (enEspera) ...[
          Row(
            children: [
              Expanded(
                child: _BotonEquipo(
                  texto: 'Equipo naranja',
                  lleno: sala.miEquipo != 0,
                  onPressed: sala.miEquipo == 0 ? null : () => _equipo(0),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BotonEquipo(
                  texto: 'Equipo azul',
                  lleno: sala.miEquipo != 1,
                  onPressed: sala.miEquipo == 1 ? null : () => _equipo(1),
                ),
              ),
            ],
          ),
          const SizedBox(height: Espacio.md),
          _Tarjeta(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.settings_outlined, size: 16, color: Aero.secundaria),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Mapa: ${NombresMapa.de(sala.mapa)} - ${sala.segundosTurno}s - ${sala.ssSiempre ? 'SS libre' : 'SS con carga'}',
                        style: const TextStyle(
                          color: Aero.tinta,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 96, child: VistaPreviaMapa(mapa: sala.mapa)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final mapa in const [
                            (NombresMapa.crazy, 'Crazy'),
                            ('bahia_bigote', 'Bahía Bigote'),
                            ('tejados_lima', 'Tejados de Lima'),
                          ])
                            _Pastilla(
                              texto: mapa.$2,
                              elegida: sala.mapa == mapa.$1,
                              onTap: anfitrion ? () => _escenario(mapa: mapa.$1) : null,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: Espacio.md),
          _Tarjeta(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.tune_rounded, size: 16, color: Aero.secundaria),
                    SizedBox(width: 6),
                    Text(
                      'Opciones de partida',
                      style: TextStyle(
                        color: Aero.tinta,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final segundos in const [15, 30, 50])
                      _Pastilla(
                        texto: '${segundos}s',
                        elegida: sala.segundosTurno == segundos,
                        onTap: anfitrion ? () => _escenario(segundos: segundos) : null,
                      ),
                    _Pastilla(
                      texto: sala.ssSiempre ? 'SS libre' : 'SS con carga',
                      elegida: true,
                      onTap: anfitrion ? () => _escenario(ssSiempre: !sala.ssSiempre) : null,
                    ),
                    for (final modo in const ['1v1', '2v2', '3v3', '4v4'])
                      _Pastilla(
                        texto: modo.replaceAll('v', ' vs '),
                        elegida: sala.modo == modo,
                        onTap: anfitrion ? () => _escenario(modo: modo) : null,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: Espacio.md),
          _Tarjeta(
            child: Column(
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Tu mobile',
                    style: TextStyle(
                      color: Aero.tinta,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                RetratoMobile(id: _miMobile(sala), coraza: _yoCoraza(sala)),
                const SizedBox(height: 8),
                Text(
                  CatalogoMobiles.de(_miMobile(sala)).nombre,
                  style: const TextStyle(
                    color: Aero.tinta,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final mobile in CatalogoMobiles.todos)
                      _Pastilla(
                        texto: mobile.nombre,
                        elegida: _miMobile(sala) == mobile.id,
                        onTap: () => _elegirMobile(mobile.id),
                      ),
                    _Pastilla(
                      texto: _yoCoraza(sala) ? 'Con coraza' : 'Sin coraza',
                      elegida: _yoCoraza(sala),
                      onTap: () => _elegirMobile(_miMobile(sala), coraza: !_yoCoraza(sala)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () async {
                    final elegido = await Navigator.of(context).push<String>(
                      MaterialPageRoute(
                        builder: (_) => CrazycatSeleccionMobilePage(inicial: _miMobile(sala)),
                      ),
                    );
                    if (elegido != null) {
                      await _elegirMobile(elegido);
                    }
                  },
                  child: const Text('Ver detalle'),
                ),
              ],
            ),
          ),
          const SizedBox(height: Espacio.md),
          _BotonEquipo(
            texto: _yoListo(sala) ? 'Ya estás listo' : '¡Listo!',
            lleno: !_yoListo(sala),
            icono: Icons.check_rounded,
            onPressed: () => _marcarListo(sala),
          ),
          if (sala.soyAnfitrion) ...[
            const SizedBox(height: Espacio.sm),
            _BotonEquipo(
              texto: 'Iniciar partida',
              lleno: true,
              icono: Icons.play_arrow_rounded,
              onPressed: puedeIniciar ? _iniciar : null,
            ),
            const SizedBox(height: Espacio.sm),
            Text(
              _avisoInicio(sala: sala, puedeIniciar: puedeIniciar),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Aero.secundaria, fontSize: 12),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: Espacio.sm),
              child: Text(
                'Espera a que quien creó la sala inicie la partida.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Aero.secundaria, fontSize: 13),
              ),
            ),
          const SizedBox(height: Espacio.md),
          _Tarjeta(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Chat',
                  style: TextStyle(
                    color: Aero.tinta,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 8),
                for (final linea in _chat)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${linea.nombre}: ${linea.texto}',
                      style: const TextStyle(color: Aero.tinta, fontSize: 13),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _textoChat,
                        decoration: const InputDecoration(hintText: 'Mensaje de la sala'),
                        onSubmitted: (_) => _enviarChat(),
                      ),
                    ),
                    const SizedBox(width: Espacio.sm),
                    FilledButton(onPressed: _enviarChat, child: const Text('Enviar')),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _avisoInicio({
    required SalaCrazycat sala,
    required bool puedeIniciar,
  }) {
    if (puedeIniciar) {
      return 'Eres el anfitrion. Con rivales en naranja y azul puedes empezar.';
    }
    if (sala.jugadores < 2) {
      return 'Falta al menos otro jugador para iniciar.';
    }
    return 'Tiene que haber al menos un jugador en naranja y uno en azul.';
  }
}

const _estiloDato = TextStyle(
  color: Aero.tinta,
  fontSize: 13,
  fontWeight: FontWeight.w700,
);

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.child, this.fondo, this.borde});

  final Widget child;
  final Color? fondo;
  final Color? borde;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fondo ?? Aero.blanco,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borde ?? Aero.blanco),
        boxShadow: Aero.sombraSuave,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: child,
      ),
    );
  }
}

class _ColumnaEquipo extends StatelessWidget {
  const _ColumnaEquipo({
    required this.titulo,
    required this.icono,
    required this.fondo,
    required this.borde,
    required this.tinta,
    required this.miembros,
    required this.baseSlot,
    required this.cupos,
  });

  final String titulo;
  final Widget icono;
  final Color fondo;
  final Color borde;
  final Color tinta;
  final List<ParticipanteCrazycat> miembros;
  final int baseSlot;
  final int cupos;

  @override
  Widget build(BuildContext context) {
    return _Tarjeta(
      fondo: fondo,
      borde: borde,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              icono,
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '$titulo (${miembros.length}/$cupos)',
                  style: TextStyle(color: tinta, fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < 4; i++)
            if (i < cupos || miembros.any((m) => m.slot == baseSlot + i))
              _hueco(i),
        ],
      ),
    );
  }

  Widget _hueco(int indice) {
    final slot = baseSlot + indice;
    for (final miembro in miembros) {
      if (miembro.slot != slot) {
        continue;
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            UserAvatar(url: miembro.fotoPerfilUrl, nombre: miembro.nombreUsuario, radio: 16),
            const SizedBox(width: 8),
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
                      fontSize: 13,
                    ),
                  ),
                  if (miembro.esAnfitrion || miembro.listo) ...[
                    const SizedBox(height: 2),
                    _Etiqueta(
                      texto: miembro.esAnfitrion ? 'Dueño de sala' : 'Listo',
                    ),
                  ],
                ],
              ),
            ),
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(color: Aero.conectado, shape: BoxShape.circle),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: tinta.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(Icons.add_rounded, size: 18, color: tinta),
          ),
          const SizedBox(width: 8),
          const Text('Libre', style: TextStyle(color: Aero.secundaria, fontSize: 13)),
        ],
      ),
    );
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0xFFDDF6EA),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        texto,
        style: const TextStyle(
          color: Color(0xFF1B8F58),
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _Pastilla extends StatelessWidget {
  const _Pastilla({required this.texto, required this.elegida, this.onTap});

  final String texto;
  final bool elegida;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const naranja = Color(0xFFF58B56);
    return Material(
      color: elegida ? Aero.blanco : const Color(0xFFF6F3F0),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (elegida) ...[
                const Icon(Icons.check_rounded, size: 15, color: naranja),
                const SizedBox(width: 3),
              ],
              Text(
                texto,
                style: TextStyle(
                  color: elegida ? naranja : Aero.secundaria,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BotonEquipo extends StatelessWidget {
  const _BotonEquipo({
    required this.texto,
    required this.lleno,
    required this.onPressed,
    this.icono = Icons.casino_outlined,
  });

  final String texto;
  final bool lleno;
  final VoidCallback? onPressed;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    final claro = lleno && onPressed != null;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(24),
        child: Ink(
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: claro ? Aero.degradadoBoton : null,
            color: claro ? null : Aero.blanco,
            border: claro ? null : Border.all(color: Aero.linea),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icono, size: 18, color: claro ? Aero.blanco : Aero.secundaria),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  texto,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: claro ? Aero.blanco : Aero.tinta,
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

class _SalirPastilla extends StatelessWidget {
  const _SalirPastilla({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFE24B4B),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(18),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            'Salir',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
          ),
        ),
      ),
    );
  }
}

class _IconoCorona extends StatelessWidget {
  const _IconoCorona();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(size: Size(16, 13), painter: _CoronaPainter());
  }
}

class _CoronaPainter extends CustomPainter {
  const _CoronaPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final trazo = Paint()
      ..color = const Color(0xFFF5A05A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final ancho = size.width;
    final alto = size.height;
    final camino = Path()
      ..moveTo(1, alto - 1)
      ..lineTo(1, alto * 0.42)
      ..lineTo(ancho * 0.28, alto * 0.68)
      ..lineTo(ancho * 0.5, 1)
      ..lineTo(ancho * 0.72, alto * 0.68)
      ..lineTo(ancho - 1, alto * 0.42)
      ..lineTo(ancho - 1, alto - 1)
      ..close();
    canvas.drawPath(camino, trazo);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
