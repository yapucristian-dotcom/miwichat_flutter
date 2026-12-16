import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_models.dart';

void main() {
  test('sala expone rondas y estados', () {
    const sala = SalaDibujo(
      id: 1,
      nombre: 'Sala',
      estado: 'esperando',
      rondas: 8,
      anfitrionId: 1,
      jugadores: 2,
      cupos: 8,
      participantes: [],
    );
    expect(sala.esperando, isTrue);
    expect(sala.etiquetaRondas, '8 rondas');
    expect(sala.copiar(estado: 'en_juego').enJuego, isTrue);
  });

  test('partida oculta la palabra si no dibuja', () {
    final dibujo = PartidaDibujo.fromJson({
      'fase': 'dibujo',
      'ronda': 1,
      'total': 6,
      'dibujante_id': 2,
      'dibujante_nombre': 'ana',
      'soy_dibujante': false,
      'palabra': null,
      'pista': '_ _ _ _',
      'puntos': [
        {'usuario_id': 1, 'nombre_usuario': 'leo', 'puntos': 0, 'dibuja': false},
      ],
      'ganadores': [],
    });
    expect(dibujo.esDibujo, isTrue);
    expect(dibujo.soyDibujante, isFalse);
    expect(dibujo.palabra, isNull);
    expect(dibujo.pista, '_ _ _ _');

    final conPalabra = dibujo.copiar(palabra: 'gato', soyDibujante: true);
    expect(conPalabra.palabra, 'gato');
    expect(conPalabra.soyDibujante, isTrue);
  });

  test('chat distingue texto y nota de voz', () {
    final texto = ChatDibujo.fromJson({
      'id': 1,
      'usuario_id': 4,
      'nombre_usuario': 'ana',
      'tipo': 'say',
      'texto': 'Hola',
    });
    expect(texto.esAudio, isFalse);
    expect(texto.texto, 'Hola');

    final voz = ChatDibujo.fromJson({
      'id': 2,
      'usuario_id': 4,
      'nombre_usuario': 'ana',
      'tipo': 'say_audio',
      'url': 'https://ejemplo.test/nota.wav',
      'duracion': 3,
    });
    expect(voz.esAudio, isTrue);
    expect(voz.duracion, 3);
  });

  test('trazo lee puntos normalizados', () {
    final trazo = TrazoDibujo.fromJson({
      'id': 3,
      'color': '#C62828',
      'grosor': 4,
      'puntos': [
        {'x': 0.1, 'y': 0.2},
        {'x': 0.3, 'y': 0.4},
      ],
    });
    expect(trazo.color, '#C62828');
    expect(trazo.puntos, hasLength(2));
    expect(trazo.puntos.first.x, 0.1);
  });
}
