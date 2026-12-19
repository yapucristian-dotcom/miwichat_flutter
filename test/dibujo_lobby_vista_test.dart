import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_lobby_page.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_models.dart';

const _salaInvitado = SalaDibujo(
  id: 12,
  nombre: 'entra a mi sala',
  estado: 'esperando',
  rondas: 6,
  anfitrionId: 1,
  jugadores: 2,
  cupos: 8,
  soyAnfitrion: false,
  estoyDentro: true,
  participantes: [
    ParticipanteDibujo(
      usuarioId: 1,
      nombreUsuario: 'jose',
      esAnfitrion: true,
      insignia: 'novato',
    ),
    ParticipanteDibujo(
      usuarioId: 2,
      nombreUsuario: 'ant',
      insignia: 'novato',
    ),
  ],
);

void main() {
  testWidgets('La sala de dibujo del invitado muestra rondas y espera', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.claro,
        home: AeroFondo(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: DibujoLobbyVista(
              sala: _salaInvitado,
              opcionesRondas: const [3, 5, 6, 8, 10, 12],
              onSalir: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('entra a mi sala'), findsOneWidget);
    expect(find.text('Salir'), findsOneWidget);
    expect(find.text('2/8 jugadores  ·  Esperando...'), findsOneWidget);
    expect(find.text('Rondas'), findsOneWidget);
    expect(find.text('El anfitrión elige cuántas rondas se juegan.'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Jugadores (2/8)'), findsOneWidget);
    expect(find.text('jose'), findsOneWidget);
    expect(find.text('ant'), findsOneWidget);
    expect(find.text('Anfitrión'), findsOneWidget);
    expect(find.text('Espera a que quien creó la sala inicie la partida.'), findsOneWidget);
    expect(find.text('Iniciar partida'), findsNothing);
  });

  testWidgets('El anfitrión puede elegir rondas e iniciar', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var ronda = 0;
    var inicios = 0;
    const sala = SalaDibujo(
      id: 12,
      nombre: 'entra a mi sala',
      estado: 'esperando',
      rondas: 6,
      anfitrionId: 1,
      jugadores: 2,
      cupos: 8,
      soyAnfitrion: true,
      estoyDentro: true,
      participantes: [
        ParticipanteDibujo(usuarioId: 1, nombreUsuario: 'jose', esAnfitrion: true),
        ParticipanteDibujo(usuarioId: 2, nombreUsuario: 'ant'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.claro,
        home: Scaffold(
          body: DibujoLobbyVista(
            sala: sala,
            opcionesRondas: const [3, 5, 6, 8, 10, 12],
            onSalir: () {},
            onRonda: (n) => ronda = n,
            onInvitar: () {},
            onIniciar: () => inicios++,
          ),
        ),
      ),
    );

    expect(find.text('Iniciar partida'), findsOneWidget);
    expect(find.text('Invitar amigos'), findsOneWidget);
    await tester.tap(find.text('8'));
    await tester.tap(find.text('Iniciar partida'));
    expect(ronda, 8);
    expect(inicios, 1);
  });
}
