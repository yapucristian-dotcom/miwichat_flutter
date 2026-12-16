import 'package:crazy_game/game/config/game_config.dart';
import 'package:crazy_game/theme/retro_theme.dart';
import 'package:flutter/material.dart';

/// Una línea del chat corto que va encima de la barra de voz.
class LineaChatPartida {
  const LineaChatPartida({
    required this.nombre,
    required this.texto,
    this.onTap,
  });

  final String nombre;
  final String texto;
  final VoidCallback? onTap;
}

/// Barra de chat de las partidas, con la misma altura que CRAZYCAT:
/// el botón MIC y la grabación ocupan una sola fila de 44 px.
class BarraVozPartida extends StatelessWidget {
  const BarraVozPartida({
    super.key,
    required this.controller,
    required this.grabando,
    required this.segundos,
    required this.lineas,
    required this.onEnviarTexto,
    required this.onMic,
    required this.onCancelar,
    required this.onEnviarVoz,
    this.puedeEscribir = true,
    this.hint = 'Escribe…',
  });

  final TextEditingController controller;
  final bool grabando;
  final int segundos;
  final List<LineaChatPartida> lineas;
  final VoidCallback onEnviarTexto;
  final VoidCallback onMic;
  final VoidCallback onCancelar;
  final VoidCallback onEnviarVoz;
  final bool puedeEscribir;
  final String hint;

  static const double _alto = 44;

  @override
  Widget build(BuildContext context) {
    final teclado = MediaQuery.viewInsetsOf(context).bottom;
    final visibles = lineas.length > 4 ? lineas.sublist(lineas.length - 4) : lineas;
    return ColoredBox(
      color: RetroColors.panelDark,
      child: SafeArea(
        top: false,
        child: Padding(
        padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + teclado),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (visibles.isNotEmpty) ...[
              _Historial(lineas: visibles),
              const SizedBox(height: 8),
            ],
            SizedBox(
              height: _alto,
              child: grabando ? _filaGrabacion() : _filaTexto(),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _filaTexto() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            enabled: puedeEscribir,
            maxLength: GameConfig.maxSpeechChars,
            maxLines: 1,
            textInputAction: TextInputAction.send,
            onSubmitted: puedeEscribir ? (_) => onEnviarTexto() : null,
            cursorColor: RetroColors.gold,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: RetroColors.ink,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(color: RetroColors.inkSoft),
              counterText: '',
              filled: true,
              fillColor: RetroColors.slot,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: _borde(RetroColors.slotLine),
              enabledBorder: _borde(RetroColors.slotLine),
              focusedBorder: _borde(RetroColors.gold, 1.8),
              disabledBorder: _borde(RetroColors.slotLine),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _BotonBarra(
          etiqueta: 'MIC',
          color: RetroColors.muteFill,
          ancho: 52,
          onTap: puedeEscribir ? onMic : null,
        ),
        const SizedBox(width: 8),
        _BotonBarra(
          etiqueta: 'ENVIAR',
          color: RetroColors.gold,
          texto: RetroColors.panelDark,
          onTap: puedeEscribir ? onEnviarTexto : null,
        ),
      ],
    );
  }

  Widget _filaGrabacion() {
    final tope = GameConfig.maxSpeechAudioSeconds;
    final avance = tope <= 0 ? 0.0 : (segundos / tope).clamp(0.0, 1.0);
    return Row(
      children: [
        _BotonBarra(
          etiqueta: 'X',
          color: RetroColors.exitFill,
          ancho: 52,
          onTap: onCancelar,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: DecoratedBox(
            decoration: RetroTheme.metalPanel(radius: 10, sunken: true),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: avance,
                      heightFactor: 1,
                      child: const ColoredBox(color: Color(0x73D8404A)),
                    ),
                  ),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.mic, size: 14, color: RetroColors.exitFill),
                        const SizedBox(width: 6),
                        Text(
                          '${_reloj(segundos)} / ${_reloj(tope)}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: RetroColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _BotonBarra(
          etiqueta: 'ENVIAR',
          color: RetroColors.gold,
          texto: RetroColors.panelDark,
          onTap: onEnviarVoz,
        ),
      ],
    );
  }

  static OutlineInputBorder _borde(Color color, [double ancho = 1.6]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: color, width: ancho),
    );
  }

  static String _reloj(int total) {
    final minutos = total ~/ 60;
    final resto = total % 60;
    return '$minutos:${resto.toString().padLeft(2, '0')}';
  }
}

class _Historial extends StatelessWidget {
  const _Historial({required this.lineas});

  final List<LineaChatPartida> lineas;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 72),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: RetroColors.rosterFill,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: RetroColors.rosterLine, width: 1.2),
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
          reverse: true,
          shrinkWrap: true,
          children: [
            for (final linea in lineas.reversed)
              GestureDetector(
                onTap: linea.onTap,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${linea.nombre}: ',
                          style: const TextStyle(
                            fontSize: 11,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            color: RetroColors.gold,
                          ),
                        ),
                        TextSpan(
                          text: linea.texto,
                          style: const TextStyle(
                            fontSize: 11,
                            height: 1.15,
                            color: Color(0xFFF5F5F5),
                          ),
                        ),
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BotonBarra extends StatelessWidget {
  const _BotonBarra({
    required this.etiqueta,
    required this.color,
    required this.onTap,
    this.texto = RetroColors.ink,
    this.ancho,
  });

  final String etiqueta;
  final Color color;
  final Color texto;
  final double? ancho;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ancho,
      height: BarraVozPartida._alto,
      child: Listener(
        onPointerDown: onTap == null ? null : (_) => onTap!(),
        child: Opacity(
          opacity: onTap == null ? 0.45 : 1,
          child: DecoratedBox(
            decoration: RetroTheme.bevelButton(color, crisp: true),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: Text(
                  etiqueta,
                  style: TextStyle(
                    fontSize: etiqueta == 'X' ? 16 : 13,
                    fontWeight: FontWeight.w900,
                    letterSpacing: etiqueta == 'MIC' ? 0.6 : 0,
                    color: texto,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
