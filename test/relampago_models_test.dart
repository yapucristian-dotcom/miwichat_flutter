import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_models.dart';

void main() {
  test('etiquetaModo usa idioma o pais', () {
    const general = SalaRelampago(
      id: 1,
      nombre: 'Sala',
      estado: 'esperando',
      modo: 'general',
      anfitrionId: 1,
      jugadores: 1,
      cupos: 8,
      participantes: [],
    );
    expect(general.etiquetaModo, 'General');
    expect(general.esperando, isTrue);

    const porPais = SalaRelampago(
      id: 2,
      nombre: 'Sala',
      estado: 'en_juego',
      modo: 'pais',
      anfitrionId: 1,
      jugadores: 3,
      cupos: 8,
      participantes: [],
      pais: CatalogoItem(id: 1, nombre: 'Perú', emoji: '🇵🇪'),
    );
    expect(porPais.etiquetaModo, contains('Perú'));
    expect(porPais.enJuego, isTrue);
  });

  test('partida oculta acierto hasta el resultado', () {
    final pregunta = PartidaRelampago.fromJson({
      'fase': 'pregunta',
      'ronda': 1,
      'total': 10,
      'enunciado': '¿Capital?',
      'opciones': ['Lima', 'Cusco', 'Arequipa', 'Trujillo'],
      'correcta': null,
      'puntos': [
        {'usuario_id': 1, 'nombre_usuario': 'ana', 'puntos': 0},
      ],
      'ganadores': [],
    });
    expect(pregunta.esPregunta, isTrue);
    expect(pregunta.correcta, isNull);

    final resultado = pregunta.copiar(miRespuesta: 0, miAcierto: true);
    expect(resultado.miRespuesta, 0);
    expect(resultado.miAcierto, isTrue);
  });

  test('chat distingue texto y nota de voz', () {
    final texto = ChatRelampago.fromJson({
      'id': 1,
      'usuario_id': 4,
      'nombre_usuario': 'ana',
      'tipo': 'say',
      'texto': 'Hola',
    });
    expect(texto.esAudio, isFalse);
    expect(texto.texto, 'Hola');

    final voz = ChatRelampago.fromJson({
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
}
