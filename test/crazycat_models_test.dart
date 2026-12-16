import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_models.dart';

void main() {
  ParticipanteCrazycat jugador({required int id, required int equipo}) {
    return ParticipanteCrazycat(
      usuarioId: id,
      nombreUsuario: 'j$id',
      equipo: equipo,
      slot: equipo == 0 ? id : id + 3,
    );
  }

  test('hayAmbosEquipos exige al menos un azul y un rosa', () {
    final soloAzul = SalaCrazycat(
      id: 1,
      nombre: 'Sala',
      estado: 'esperando',
      anfitrionId: 1,
      jugadores: 2,
      cupos: 8,
      participantes: [
        jugador(id: 1, equipo: 0),
        jugador(id: 2, equipo: 0),
      ],
    );
    expect(soloAzul.hayAmbosEquipos, isFalse);

    final mixto = SalaCrazycat(
      id: 1,
      nombre: 'Sala',
      estado: 'esperando',
      anfitrionId: 1,
      jugadores: 2,
      cupos: 8,
      participantes: [
        jugador(id: 1, equipo: 0),
        jugador(id: 2, equipo: 1),
      ],
    );
    expect(mixto.hayAmbosEquipos, isTrue);
  });

  test('copiar deja la sala en espera para la siguiente ronda', () {
    final enJuego = SalaCrazycat(
      id: 3,
      nombre: 'Sala',
      estado: 'en_juego',
      anfitrionId: 1,
      jugadores: 2,
      cupos: 8,
      participantes: [
        jugador(id: 1, equipo: 0),
        jugador(id: 2, equipo: 1),
      ],
    );

    final lobby = enJuego.copiar(estado: 'esperando');
    expect(lobby.enJuego, isFalse);
    expect(lobby.esperando, isTrue);
    expect(lobby.participantes, enJuego.participantes);
  });
}
