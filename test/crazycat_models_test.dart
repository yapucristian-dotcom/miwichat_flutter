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

  test('lee mobile, listo y mapa aunque el servidor viejo no los mande', () {
    final sala = SalaCrazycat.fromJson({
      'id': 4,
      'nombre': 'Bahia',
      'estado': 'esperando',
      'anfitrion_id': 1,
      'participantes': [
        {
          'usuario_id': 1,
          'nombre_usuario': 'ana',
          'equipo': 0,
          'slot': 0,
          'mobile': 'pezcohete',
          'listo': true,
        },
      ],
    });
    expect(sala.mapa, 'bahia_bigote');
    expect(sala.participantes.single.mobile, 'pezcohete');
    expect(sala.participantes.single.listo, isTrue);

    final vieja = SalaCrazycat.fromJson({
      'id': 5,
      'nombre': 'Vieja',
      'estado': 'esperando',
      'anfitrion_id': 1,
      'participantes': [
        {'usuario_id': 1, 'nombre_usuario': 'ana', 'equipo': 0, 'slot': 0},
      ],
    });
    expect(vieja.participantes.single.mobile, 'ovillotanque');
    expect(vieja.participantes.single.listo, isFalse);
    expect(vieja.ssSiempre, isFalse);
    expect(vieja.participantes.single.oro, 0);
  });

  test('lee el SS de la sala y el resultado guardado', () {
    final sala = SalaCrazycat.fromJson({
      'id': 6,
      'nombre': 'Bahia',
      'estado': 'esperando',
      'anfitrion_id': 1,
      'ss_siempre': true,
      'participantes': [
        {
          'usuario_id': 1,
          'nombre_usuario': 'ana',
          'equipo': 0,
          'slot': 0,
          'dano': 250,
          'disparos': 4,
          'aciertos': 2,
          'oro': 25,
          'xp': 50,
        },
      ],
    });
    expect(sala.ssSiempre, isTrue);
    expect(sala.modo, '4v4');
    expect(sala.cuposPorEquipo, 4);
    expect(sala.participantes.single.dano, 250);
    expect(sala.participantes.single.aciertos, 2);
    expect(sala.participantes.single.oro, 25);
    expect(sala.participantes.single.xp, 50);

    final cerrado = SalaCrazycat(
      id: 7,
      nombre: 'Corta',
      estado: 'esperando',
      anfitrionId: 1,
      jugadores: 2,
      cupos: 4,
      modo: '2v2',
      participantes: const [],
    );
    expect(cerrado.cuposPorEquipo, 2);
  });
}
