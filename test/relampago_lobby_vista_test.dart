import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_lobby_page.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_models.dart';

void main() {
  testWidgets('La sala de relámpago muestra modo, jugadores e inicio', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var inicios = 0;
    var invitaciones = 0;
    const sala = SalaRelampago(
      id: 70,
      nombre: 'holaa',
      estado: 'esperando',
      modo: 'general',
      anfitrionId: 1,
      jugadores: 2,
      cupos: 8,
      soyAnfitrion: true,
      estoyDentro: true,
      participantes: [
        ParticipanteRelampago(
          usuarioId: 1,
          nombreUsuario: 'ant',
          esAnfitrion: true,
          insignia: 'novato',
        ),
        ParticipanteRelampago(
          usuarioId: 2,
          nombreUsuario: 'jose',
          insignia: 'novato',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.claro,
        home: AeroFondo(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: RelampagoLobbyVista(
              sala: sala,
              onSalir: () {},
              onInvitar: () => invitaciones++,
              onGeneral: () {},
              onIdioma: () {},
              onPais: () {},
              onIniciar: () => inicios++,
            ),
          ),
        ),
      ),
    );

    expect(find.text('holaa'), findsWidgets);
    expect(find.text('Salir'), findsOneWidget);
    expect(find.text('Sala #70 · 2 jugadores'), findsOneWidget);
    expect(find.text('Esperando a más jugadores...'), findsOneWidget);
    expect(find.text('Modo de preguntas'), findsOneWidget);
    expect(find.text('General'), findsOneWidget);
    expect(find.text('Idioma'), findsOneWidget);
    expect(find.text('País'), findsOneWidget);
    expect(find.text('Jugadores (2/8)'), findsOneWidget);
    expect(find.text('ant'), findsOneWidget);
    expect(find.text('jose'), findsOneWidget);
    expect(find.text('Anfitrión'), findsOneWidget);
    expect(find.text('Invitar amigos'), findsOneWidget);
    expect(find.text('Iniciar partida'), findsOneWidget);
    expect(find.text('Se jugarán 10 preguntas. El primero que acierte se lleva el punto.'), findsOneWidget);

    await tester.tap(find.text('Invitar amigos'));
    await tester.tap(find.text('Iniciar partida'));
    expect(invitaciones, 1);
    expect(inicios, 1);
  });
}
