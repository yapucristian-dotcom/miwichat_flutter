import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/notifications/notifications_inbox_controller.dart';

void main() {
  late NotificationsInboxController avisos;

  setUp(() {
    avisos = NotificationsInboxController(api: ApiClient());
  });

  test('una solicitud nueva entra al inicio y suma no leidas', () {
    avisos.aplicar(const NotificacionApp(
      id: 3,
      titulo: 'Nueva solicitud de amistad',
      tipo: 'solicitud_amistad',
      cuerpo: 'Ana quiere ser tu amigo.',
      datos: {'usuario_id': 9, 'amistad_id': 4},
    ));

    expect(avisos.items, hasLength(1));
    expect(avisos.noLeidas, 1);
    expect(avisos.items.first.ruta, '/amigos');
  });

  test('el mismo aviso no se duplica', () {
    const aviso = NotificacionApp(
      id: 3,
      titulo: 'Nueva solicitud de amistad',
      tipo: 'solicitud_amistad',
    );
    avisos.aplicar(aviso);
    avisos.aplicar(aviso);

    expect(avisos.items, hasLength(1));
    expect(avisos.noLeidas, 1);
  });

  test('una invitacion a sala abre el lobby del juego', () {
    const aviso = NotificacionApp(
      id: 11,
      titulo: 'Invitación a sala',
      tipo: 'invitacion_sala',
      datos: {'juego': 'crazycat', 'sala_id': 44, 'usuario_id': 3},
    );

    expect(aviso.ruta, '/juegos/crazycat/44');
  });

  test('aceptar una solicitud abre el perfil de quien acepto', () {
    const aviso = NotificacionApp(
      id: 8,
      titulo: 'Solicitud aceptada',
      tipo: 'solicitud_aceptada',
      datos: {'usuario_id': 12, 'amistad_id': 4},
    );

    expect(aviso.ruta, '/usuario/12');
  });

  test('marcar leida baja el badge', () async {
    avisos.items = const [
      NotificacionApp(id: 1, titulo: 'Nueva solicitud de amistad', tipo: 'solicitud_amistad'),
      NotificacionApp(
        id: 2,
        titulo: 'Leida',
        tipo: 'solicitud_amistad',
        leidaAt: '2026-09-09T10:00:00Z',
      ),
    ];
    avisos.pendientesServidor = 1;
    expect(avisos.noLeidas, 1);

    await avisos.marcarLeida(1);

    expect(avisos.noLeidas, 0);
    expect(avisos.items.first.leida, isTrue);
  });

  test('abrir la bandeja apaga el badge de pendientes', () async {
    avisos.items = const [
      NotificacionApp(id: 1, titulo: 'Nueva solicitud de amistad', tipo: 'solicitud_amistad'),
      NotificacionApp(id: 2, titulo: 'Invitación a sala', tipo: 'invitacion_sala'),
    ];
    avisos.pendientesServidor = 2;
    expect(avisos.noLeidas, 2);

    await avisos.alAbrirBandeja();

    expect(avisos.noLeidas, 0);
    expect(avisos.bandejaAbierta, isTrue);
    expect(avisos.items.every((item) => item.leida), isTrue);
  });

  test('un aviso nuevo con la bandeja abierta no deja pendientes', () {
    avisos.bandejaAbierta = true;
    avisos.aplicar(const NotificacionApp(
      id: 9,
      titulo: 'Nueva solicitud de amistad',
      tipo: 'solicitud_amistad',
    ));

    expect(avisos.noLeidas, 0);
    expect(avisos.items.single.leida, isTrue);
  });
}
