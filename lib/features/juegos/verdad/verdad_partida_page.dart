import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_models.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

class VerdadPartidaPage extends StatefulWidget {
  const VerdadPartidaPage({super.key, required this.salaId});

  final int salaId;

  @override
  State<VerdadPartidaPage> createState() => _VerdadPartidaPageState();
}

class _VerdadPartidaPageState extends State<VerdadPartidaPage> {
  final _reverb = ReverbService();
  final _texto = TextEditingController();
  final _grabadora = AudioRecorder();
  final _audio = AudioPlayer();
  final _picker = ImagePicker();
  Timer? _reloj;
  Timer? _sondeo;
  Timer? _timerGrabacion;
  PartidaVerdad? _partida;
  bool _ocupado = false;
  bool _grabando = false;
  bool _regresando = false;
  int _segundos = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
    _escuchar();
    _sondeo = Timer.periodic(const Duration(seconds: 3), (_) => _cargar(silencioso: true));
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _sondeo?.cancel();
    _timerGrabacion?.cancel();
    _texto.dispose();
    _grabadora.dispose();
    _audio.dispose();
    _reverb.cerrar();
    super.dispose();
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
        'verdad.estado': (_) => _cargar(silencioso: true),
        'verdad.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map) return;
          final sala = SalaVerdad.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
          if (sala.esperando || sala.terminada) _cerrar();
        },
      },
    );
  }

  Future<void> _cargar({bool silencioso = false}) async {
    if (_grabando) return;
    try {
      final partida = await context.read<SessionController>().api.partidaVerdad(widget.salaId);
      if (!mounted || _regresando) return;
      setState(() {
        _partida = partida;
        _error = null;
      });
      if (partida.sala.esperando || partida.sala.terminada) _cerrar();
    } on ApiException catch (error) {
      if (!mounted || silencioso) return;
      setState(() => _error = error.detalle);
    }
  }

  void _cerrar() {
    if (_regresando || !mounted) return;
    _regresando = true;
    Navigator.of(context).pop();
  }

  Future<void> _elegir(String modalidad) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      final partida = await context.read<SessionController>().api.elegirVerdad(widget.salaId, modalidad);
      if (mounted) setState(() => _partida = partida);
    } on ApiException catch (error) {
      _aviso(error.detalle);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _enviarTexto() async {
    final texto = _texto.text.trim();
    if (texto.isEmpty || _ocupado) return;
    setState(() => _ocupado = true);
    try {
      final partida = await context.read<SessionController>().api.responderVerdadTexto(widget.salaId, texto);
      _texto.clear();
      if (mounted) setState(() => _partida = partida);
    } on ApiException catch (error) {
      _aviso(error.detalle);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _enviarArchivo(String ruta, {String? nombre}) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      final partida = await context.read<SessionController>().api.responderVerdadArchivo(widget.salaId, ruta, nombre: nombre);
      if (mounted) setState(() => _partida = partida);
    } on ApiException catch (error) {
      _aviso(error.detalle);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _foto(ImageSource origen) async {
    try {
      final archivo = await _picker.pickImage(source: origen, imageQuality: 85);
      if (archivo == null) return;
      await _enviarArchivo(archivo.path, nombre: archivo.name);
    } catch (_) {
      _aviso('No se pudo tomar la foto.');
    }
  }

  Future<void> _video(ImageSource origen) async {
    try {
      final archivo = await _picker.pickVideo(source: origen, maxDuration: const Duration(seconds: 15));
      if (archivo == null) return;
      await _enviarArchivo(archivo.path, nombre: archivo.name);
    } catch (_) {
      _aviso('No se pudo grabar el video.');
    }
  }

  Future<void> _mic() async {
    if (_grabando) return;
    try {
      final permitido = await _grabadora.hasPermission();
      if (!permitido) {
        _aviso('Necesitamos el micrófono para este reto.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final ruta = '${dir.path}${Platform.pathSeparator}verdad_${DateTime.now().millisecondsSinceEpoch}.wav';
      await _grabadora.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1), path: ruta);
      if (!mounted) {
        await _grabadora.cancel();
        return;
      }
      setState(() {
        _grabando = true;
        _segundos = 0;
      });
      _timerGrabacion = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_grabando) return;
        setState(() => _segundos++);
        if (_segundos >= 20) _detenerAudio();
      });
    } catch (_) {
      _timerGrabacion?.cancel();
      if (mounted) {
        setState(() {
          _grabando = false;
          _segundos = 0;
        });
      }
      _aviso('No se pudo usar el micrófono.');
    }
  }

  Future<void> _cancelarGrabacion() async {
    _timerGrabacion?.cancel();
    if (await _grabadora.isRecording()) {
      await _grabadora.cancel();
    }
    if (!mounted) return;
    setState(() {
      _grabando = false;
      _segundos = 0;
    });
  }

  Future<void> _detenerAudio() async {
    _timerGrabacion?.cancel();
    final ruta = await _grabadora.stop();
    if (mounted) {
      setState(() {
        _grabando = false;
        _segundos = 0;
      });
    }
    if (ruta != null && ruta.isNotEmpty) await _enviarArchivo(ruta);
  }

  Future<void> _rechazar() async {
    try {
      final partida = await context.read<SessionController>().api.rechazarVerdad(widget.salaId);
      if (mounted) setState(() => _partida = partida);
    } on ApiException catch (error) {
      _aviso(error.detalle);
    }
  }

  Future<void> _reportar(int? turnoId) async {
    try {
      await context.read<SessionController>().api.reportarVerdad(widget.salaId, turnoId: turnoId);
      _aviso('Reporte enviado.');
    } on ApiException catch (error) {
      _aviso(error.detalle);
    }
  }

  Future<void> _lobby() async {
    if (_regresando) return;
    _regresando = true;
    try {
      await context.read<SessionController>().api.lobbyVerdad(widget.salaId);
    } on ApiException {
      // El lobby se abre igual si la sala ya volvió a espera.
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _salir() async {
    if (_regresando) return;
    _regresando = true;
    try {
      await context.read<SessionController>().api.salirSalaVerdad(widget.salaId);
    } on ApiException {
      // Salir de la pantalla aunque la petición de salida falle.
    }
    if (mounted) Navigator.of(context).pop('salio');
  }

  void _aviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  @override
  Widget build(BuildContext context) {
    final yo = context.watch<SessionController>().usuario?.id;
    final partida = _partida;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _regresando) return;
        _salir();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          title: Text(partida == null ? 'Verdad o reto' : 'Vuelta ${partida.vuelta} de ${partida.rondas}'),
          actions: [TextButton(onPressed: _salir, child: const Text('Salir'))],
        ),
        body: partida == null
            ? (_error == null
                  ? const EstadoCarga(mensaje: 'Cargando la partida...')
                  : EstadoError(mensaje: _error!, onReintentar: _cargar))
            : _cuerpo(partida, yo),
      ),
    );
  }

  bool _esMiTurno(PartidaVerdad partida, int? yo) {
    if (yo == null || yo == 0) return false;
    if (partida.turnoUsuarioId == yo) return true;
    return partida.fase == 'responder' && partida.carta?.usuarioId == yo;
  }

  Widget _cuerpo(PartidaVerdad partida, int? yo) {
    if (partida.esFin) return _resumen(partida);
    final mio = _esMiTurno(partida, yo);
    final queda = partida.venceAt?.difference(DateTime.now()).inSeconds;
    final carta = partida.carta;
    final responderTexto = mio && carta != null && !carta.esFoto && !carta.esVideo && !carta.esAudio;
    final responderArchivo = mio && carta != null && (carta.esFoto || carta.esVideo || carta.esAudio);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              Cristal(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      partida.sala.participantes
                          .map((item) => item.nombreUsuario)
                          .join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Aero.secundaria,
                      ),
                    ),
                    const SizedBox(height: Espacio.sm),
                    Text(
                      mio
                          ? 'Es tu turno'
                          : 'Turno de ${partida.turnoNombre ?? 'otro jugador'}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (queda != null)
                      Text(
                        queda > 0 ? 'Quedan $queda s' : 'Tiempo agotado',
                        style: Theme.of(
                          context,
                        ).textTheme.labelLarge?.copyWith(color: Aero.acento),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: Espacio.md),
              if (partida.fase == 'elegir' && mio) ...[
                Row(
                  children: [
                    Expanded(child: _cartaBoton('VERDAD', () => _elegir('verdad'))),
                    const SizedBox(width: Espacio.md),
                    Expanded(child: _cartaBoton('RETO', () => _elegir('reto'))),
                  ],
                ),
              ] else if (partida.fase == 'elegir')
                Text(
                  'Está eligiendo verdad o reto.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
                ),
              if (carta != null) _carta(partida, mio, mostrarTexto: !responderTexto && !responderArchivo),
              const SizedBox(height: Espacio.lg),
              Text('Respuestas', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: Espacio.sm),
              if (partida.respuestas.isEmpty)
                Text(
                  'Todavía no hay respuestas.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
                ),
              for (final item in partida.respuestas.reversed) ...[
                _respuesta(item),
                const SizedBox(height: Espacio.sm),
              ],
            ],
          ),
        ),
        if (responderTexto) _barraTexto() else if (responderArchivo) _barraArchivo(carta),
      ],
    );
  }

  Widget _barraTexto() {
    return Material(
      color: Aero.cristal,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Espacio.md,
            Espacio.sm,
            Espacio.md,
            Espacio.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _texto,
                maxLength: 300,
                textInputAction: TextInputAction.send,
                decoration: const InputDecoration(hintText: 'Escribe tu respuesta'),
                onSubmitted: (_) => _enviarTexto(),
              ),
              const SizedBox(height: Espacio.sm),
              FilledButton(onPressed: _ocupado ? null : _enviarTexto, child: const Text('ENVIAR')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _barraArchivo(CartaVerdad carta) {
    return Material(
      color: Aero.cristal,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Espacio.md,
            Espacio.sm,
            Espacio.md,
            Espacio.sm,
          ),
          child: _controles(carta),
        ),
      ),
    );
  }

  Widget _cartaBoton(String titulo, VoidCallback alPulsar) {
    return Cristal(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: _ocupado ? null : alPulsar,
        child: SizedBox(
          height: 120,
          child: Center(
            child: Text(
              titulo,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ),
      ),
    );
  }

  Widget _carta(PartidaVerdad partida, bool mio, {required bool mostrarTexto}) {
    final carta = partida.carta!;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Cristal(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              carta.esReto ? 'RETO' : 'VERDAD',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(color: Aero.acento),
            ),
            const SizedBox(height: Espacio.sm),
            Text(
              carta.textoCarta ?? '',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            if (mio && mostrarTexto) ...[
              const SizedBox(height: Espacio.md),
              _controles(carta),
            ],
            if (mio && !mostrarTexto && !carta.esFoto && !carta.esVideo && !carta.esAudio)
              Padding(
                padding: const EdgeInsets.only(top: Espacio.sm),
                child: Text(
                  'Escribe la respuesta en el campo de abajo.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: Aero.secundaria),
                ),
              ),
            if (carta.esReto && mio && partida.pasesUsados < partida.pasesMaximos)
              TextButton(onPressed: _rechazar, child: Text('Rechazar reto (${partida.pasesMaximos - partida.pasesUsados} restantes)')),
            TextButton(onPressed: () => _reportar(carta.id), child: const Text('Reportar')),
          ],
        ),
      ),
    );
  }

  Widget _controles(CartaVerdad carta) {
    if (carta.esFoto) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton(onPressed: _ocupado ? null : () => _foto(ImageSource.camera), child: const Text('Cámara')),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _ocupado ? null : () => _foto(ImageSource.gallery), child: const Text('Galería')),
        ],
      );
    }
    if (carta.esVideo) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton(onPressed: _ocupado ? null : () => _video(ImageSource.camera), child: const Text('Grabar video (15 s)')),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _ocupado ? null : () => _video(ImageSource.gallery), child: const Text('Elegir video')),
        ],
      );
    }
    if (carta.esAudio) {
      final reloj = '0:${_segundos.toString().padLeft(2, '0')} / 0:20';
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_grabando ? 'Grabando $reloj' : 'Audio de hasta 20 segundos'),
          const SizedBox(height: 8),
          if (_grabando)
            Row(
              children: [
                Expanded(child: OutlinedButton(onPressed: _cancelarGrabacion, child: const Text('Cancelar'))),
                const SizedBox(width: 8),
                Expanded(child: FilledButton(onPressed: _detenerAudio, child: const Text('ENVIAR'))),
              ],
            )
          else
            FilledButton(onPressed: _ocupado ? null : _mic, child: const Text('MIC')),
        ],
      );
    }
    return const SizedBox.shrink();
  }

  Widget _respuesta(CartaVerdad carta) {
    final estado = switch (carta.estado) {
      'rechazado' => 'rechazó el reto',
      'vencido' => 'se quedó sin tiempo',
      _ => 'respondió',
    };
    return Cristal(
      padding: const EdgeInsets.all(Espacio.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${carta.nombreUsuario} $estado',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Text(carta.textoCarta ?? ''),
          if ((carta.respuesta ?? '').isNotEmpty) Text(carta.respuesta!),
          if (carta.url != null && carta.esFoto)
            ClipRRect(
              borderRadius: Aero.bordesCampo,
              child: Image.network(
                carta.url!,
                height: 180,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => const SizedBox(
                  height: 120,
                  child: Center(
                    child: Icon(
                      IconosMiwi.fotoNoDisponible,
                      color: Aero.secundaria,
                    ),
                  ),
                ),
              ),
            ),
          if (carta.url != null && carta.esAudio)
            TextButton(onPressed: () => _audio.play(UrlSource(carta.url!)), child: const Text('Escuchar')),
          if (carta.url != null && carta.esVideo) _ClipVideo(url: carta.url!),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: () => _reportar(carta.id), child: const Text('Reportar')),
          ),
        ],
      ),
    );
  }

  Widget _resumen(PartidaVerdad partida) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        const Icon(Icons.emoji_events_rounded, color: Aero.naranjaRico, size: 72),
        const SizedBox(height: Espacio.sm),
        Text(
          'Partida terminada',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: Espacio.sm),
        Text(
          'La sala sigue abierta. Pueden volver al lobby y jugar otra vez.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
        ),
        const SizedBox(height: Espacio.base),
        for (final item in partida.respuestas) ...[
          _respuesta(item),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 12),
        FilledButton(onPressed: _lobby, child: const Text('Volver al lobby')),
      ],
    );
  }
}

class _ClipVideo extends StatefulWidget {
  const _ClipVideo({required this.url});

  final String url;

  @override
  State<_ClipVideo> createState() => _ClipVideoState();
}

class _ClipVideoState extends State<_ClipVideo> {
  late final VideoPlayerController _control;

  @override
  void initState() {
    super.initState();
    _control = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        if (mounted) setState(() {});
      });
  }

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_control.value.isInitialized) {
      return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
    }
    return Column(
      children: [
        AspectRatio(aspectRatio: _control.value.aspectRatio, child: VideoPlayer(_control)),
        TextButton(
          onPressed: () => _control.value.isPlaying ? _control.pause() : _control.play(),
          child: Text(_control.value.isPlaying ? 'Pausar' : 'Reproducir'),
        ),
      ],
    );
  }
}
