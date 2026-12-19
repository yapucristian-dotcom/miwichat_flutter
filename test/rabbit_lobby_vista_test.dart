import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/features/juegos/rabbit/rabbit_lobby_page.dart';
import 'package:miwichat_flutter/features/juegos/rabbit/rabbit_models.dart';

const _salaAnfitrion = SalaRabbit(
  id: 7,
  nombre: 'Picnic',
  estado: 'esperando',
  modo: 'cooperativo',
  anfitrionId: 1,
  jugadores: 2,
  cupos: 4,
  soyAnfitrion: true,
  estoyDentro: true,
  participantes: [
    ParticipanteRabbit(
      usuarioId: 1,
      nombreUsuario: 'ana',
      slot: 0,
      esAnfitrion: true,
    ),
    ParticipanteRabbit(
      usuarioId: 2,
      nombreUsuario: 'luis',
      slot: 1,
    ),
  ],
);

const _salaInvitado = SalaRabbit(
  id: 7,
  nombre: 'Picnic',
  estado: 'esperando',
  modo: 'competitivo',
  anfitrionId: 1,
  jugadores: 2,
  cupos: 4,
  soyAnfitrion: false,
  estoyDentro: true,
  participantes: [
    ParticipanteRabbit(
      usuarioId: 1,
      nombreUsuario: 'ana',
      slot: 0,
      esAnfitrion: true,
    ),
    ParticipanteRabbit(
      usuarioId: 2,
      nombreUsuario: 'luis',
      slot: 1,
    ),
  ],
);

void main() {
  testWidgets('El anfitrión ve modo, invitados e iniciar', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var modo = '';
    var inicio = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.claro,
        home: Scaffold(
          body: RabbitLobbyVista(
            sala: _salaAnfitrion,
            onSalir: () {},
            onModo: (valor) => modo = valor,
            onInvitar: () {},
            onIniciar: () => inicio++,
          ),
        ),
      ),
    );

    expect(find.text('Picnic'), findsOneWidget);
    expect(find.text('2/4 jugadores  ·  Esperando...'), findsOneWidget);
    expect(find.text('Cooperativo'), findsOneWidget);
    expect(find.text('ana'), findsOneWidget);
    expect(find.text('luis'), findsOneWidget);
    expect(find.text('Invitar amigos'), findsOneWidget);
    expect(find.text('Iniciar partida'), findsOneWidget);

    await tester.tap(find.text('Competitivo'));
    await tester.pump();
    expect(modo, 'competitivo');

    await tester.tap(find.text('Iniciar partida'));
    await tester.pump();
    expect(inicio, 1);
  });

  testWidgets('El invitado espera y no cambia el modo', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.claro,
        home: Scaffold(
          body: RabbitLobbyVista(
            sala: _salaInvitado,
            onSalir: () {},
          ),
        ),
      ),
    );

    expect(find.text('Competitivo'), findsOneWidget);
    expect(find.text('Espera a que quien creó la sala inicie la partida.'), findsOneWidget);
    expect(find.text('Iniciar partida'), findsNothing);
    expect(find.text('Invitar amigos'), findsNothing);
  });
}
