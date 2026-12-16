import 'dart:async';

import 'package:crazy_game/game/audio/bgm_controller.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_models.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_seleccion_mobile_page.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_partida_page.dart';
import 'package:miwichat_flutter/features/juegos/invitar_amigos_sala.dart';
import 'package:miwichat_flutter/features/juegos/piezas_juego.dart';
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
          _talVezJugar(sala);
        },
      },
    );
  }

  void _talVezJugar(SalaCrazycat sala) {
    if (!sala.enJuego || sala.miSlot == null || _abriendo || !mounted) {
      return;
    }
    _abriendo = true;
    // El lobby y la partida usan el mismo canal. Si el socket del lobby
    // sigue abierto, el invitado parsea 20 snapshots por segundo dos veces
    // y la segunda ronda se siente lenta.
    _reverb.cerrar();
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => CrazycatPartidaPage(sala: sala),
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
      _talVezJugar(sala);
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

  Future<void> _elegirMobile(String mobile) async {
    try {
      final sala = await context.read<SessionController>().api.mobileSalaCrazycat(widget.salaId, mobile);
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
      appBar: AppBar(
        title: Text('SALA #${widget.salaId} · CRAZYCAT'),
        actions: [
          if (_sala != null && _sala!.soyAnfitrion && _sala!.esperando)
            IconButton(
              tooltip: 'Invitar amigos',
              onPressed: _invitar,
              icon: const Icon(Icons.person_add_alt_1_outlined),
            ),
          TextButton(onPressed: _salir, child: const Text('Salir')),
        ],
      ),
      body: _cuerpo(),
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
    final azules = sala.delEquipo(0);
    final rosas = sala.delEquipo(1);
    final puedeIniciar =
        sala.soyAnfitrion && sala.esperando && sala.jugadores >= 2 && sala.hayAmbosEquipos;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Espacio.base,
        Espacio.sm,
        Espacio.base,
        Espacio.lg,
      ),
      children: [
        Cristal(
          child: Text(
            '${sala.nombre}  ·  ${sala.jugadores}/${sala.cupos}  ·  ${sala.modo.replaceAll('v', ' vs ')}  ·  ${sala.esperando ? 'Esperando' : sala.estado}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: Espacio.base),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _ColumnaEquipo(
                titulo: 'EQUIPO NARANJA',
                color: const Color(0xFFFF6A00),
                miembros: azules,
                baseSlot: 0,
                cupos: sala.cuposPorEquipo,
              ),
            ),
            const SizedBox(width: Espacio.md),
            Expanded(
              child: _ColumnaEquipo(
                titulo: 'EQUIPO AZUL',
                color: const Color(0xFF3D8BFF),
                miembros: rosas,
                baseSlot: 4,
                cupos: sala.cuposPorEquipo,
              ),
            ),
          ],
        ),
        const SizedBox(height: Espacio.lg),
        if (sala.esperando) ...[
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: sala.miEquipo == 0 ? null : () => _equipo(0),
                  child: const Text('Equipo naranja', textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: Espacio.sm),
              Expanded(
                child: OutlinedButton(
                  onPressed: sala.miEquipo == 1 ? null : () => _equipo(1),
                  child: const Text('Equipo azul', textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
          const SizedBox(height: Espacio.md),
          Text(
            'Mapa ${sala.mapa == 'tejados_lima' ? 'Tejados de Lima' : 'Bahía Bigote'} · ${sala.segundosTurno}s · ${sala.ssSiempre ? 'SS libre' : 'SS con carga'}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: Espacio.sm),
          if (sala.soyAnfitrion)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Bahía Bigote'),
                  selected: sala.mapa == 'bahia_bigote',
                  onSelected: (_) => _escenario(mapa: 'bahia_bigote'),
                ),
                ChoiceChip(
                  label: const Text('Tejados de Lima'),
                  selected: sala.mapa == 'tejados_lima',
                  onSelected: (_) => _escenario(mapa: 'tejados_lima'),
                ),
                for (final segundos in const [15, 30, 50])
                  ChoiceChip(
                    label: Text('${segundos}s'),
                    selected: sala.segundosTurno == segundos,
                    onSelected: (_) => _escenario(segundos: segundos),
                  ),
                ChoiceChip(
                  label: Text(sala.ssSiempre ? 'SS libre' : 'SS con carga'),
                  selected: sala.ssSiempre,
                  onSelected: (_) => _escenario(ssSiempre: !sala.ssSiempre),
                ),
                for (final modo in const ['1v1', '2v2', '3v3', '4v4'])
                  ChoiceChip(
                    label: Text(modo.replaceAll('v', ' vs ')),
                    selected: sala.modo == modo,
                    onSelected: (_) => _escenario(modo: modo),
                  ),
              ],
            ),
          const SizedBox(height: Espacio.md),
          Text('TU MOBILE', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: Espacio.sm),
          Wrap(
            spacing: 8,
            children: [
              for (final mobile in const ['ovillotanque', 'pezcohete', 'cajapulta', 'michilaser'])
                ChoiceChip(
                  label: Text(mobile),
                  selected: _miMobile(sala) == mobile,
                  onSelected: (_) => _elegirMobile(mobile),
                ),
            ],
          ),
          const SizedBox(height: Espacio.sm),
          OutlinedButton(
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
            child: const Text('Ver mobiles'),
          ),
          const SizedBox(height: Espacio.sm),
          OutlinedButton(
            onPressed: () => _marcarListo(sala),
            child: Text(_yoListo(sala) ? 'Ya estás listo' : '¡LISTO!'),
          ),
          const SizedBox(height: Espacio.md),
          if (sala.soyAnfitrion) ...[
            OutlinedButton.icon(
              onPressed: _invitar,
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Invitar amigos'),
            ),
            const SizedBox(height: Espacio.sm),
            FilledButton(
              onPressed: puedeIniciar ? _iniciar : null,
              child: const Text('Iniciar partida'),
            ),
            const SizedBox(height: Espacio.sm),
            Text(
              _avisoInicio(sala: sala, puedeIniciar: puedeIniciar),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Aero.secundaria),
            ),
          ] else
            Text(
              'Espera a que quien creo la sala inicie la partida.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
            ),
          const SizedBox(height: Espacio.lg),
          Text('CHAT', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: Espacio.sm),
          for (final linea in _chat)
            Text('${linea.nombre}: ${linea.texto}'),
          const SizedBox(height: Espacio.sm),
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
              FilledButton(onPressed: _enviarChat, child: const Text('ENVIAR')),
            ],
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

class _ColumnaEquipo extends StatelessWidget {
  const _ColumnaEquipo({
    required this.titulo,
    required this.color,
    required this.miembros,
    required this.baseSlot,
    required this.cupos,
  });

  final String titulo;
  final Color color;
  final List<ParticipanteCrazycat> miembros;
  final int baseSlot;
  final int cupos;

  @override
  Widget build(BuildContext context) {
    return Cristal(
      padding: const EdgeInsets.all(Espacio.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$titulo (${miembros.length}/$cupos)',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(color: color),
          ),
          const SizedBox(height: Espacio.sm),
          for (var i = 0; i < 4; i++)
            _hueco(context, i),
        ],
      ),
    );
  }

  Widget _hueco(BuildContext context, int indice) {
    final slot = baseSlot + indice;
    for (final miembro in miembros) {
      if (miembro.slot != slot) {
        continue;
      }
      return FilaJugadorSala(
        nombre: miembro.nombreUsuario,
        fotoUrl: miembro.fotoPerfilUrl,
        insignia: miembro.insignia,
        esAnfitrion: miembro.esAnfitrion,
        detalle: '${miembro.mobile} · ${miembro.listo ? 'LISTO' : 'Eligiendo…'}',
      );
    }
    final cerrado = indice >= cupos;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        cerrado ? 'Cerrado' : '+ Libre',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Aero.secundaria),
      ),
    );
  }
}
