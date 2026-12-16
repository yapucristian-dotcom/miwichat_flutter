import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/chat/chat_inbox_controller.dart';
import 'package:miwichat_flutter/core/models/models.dart';

void main() {
  late ChatInboxController inbox;

  setUp(() {
    inbox = ChatInboxController(api: ApiClient(), yoId: () => 1);
    inbox.conversaciones = const [
      Conversacion(id: 5, noLeidos: 0, titulo: 'Ana'),
      Conversacion(id: 8, noLeidos: 2, titulo: 'Leo'),
    ];
  });

  test('un mensaje ajeno sube el chat y suma no leidos', () {
    inbox.aplicarMensaje(const Mensaje(
      id: 10,
      conversacionId: 5,
      usuarioId: 2,
      contenido: 'Hola',
      creadoAt: '2026-09-10T12:00:00Z',
    ));

    expect(inbox.conversaciones.first.id, 5);
    expect(inbox.conversaciones.first.ultimoMensaje?.contenido, 'Hola');
    expect(inbox.conversaciones.first.noLeidos, 1);
    expect(inbox.totalNoLeidos, 3);
  });

  test('si el chat esta abierto no suma no leidos', () {
    inbox.abrir(5);
    inbox.aplicarMensaje(const Mensaje(
      id: 11,
      conversacionId: 5,
      usuarioId: 2,
      contenido: 'Ya visto',
    ));

    expect(inbox.conversaciones.first.noLeidos, 0);
    expect(inbox.conversaciones.first.ultimoMensaje?.contenido, 'Ya visto');
  });

  test('mis mensajes actualizan la vista previa sin badge', () {
    inbox.aplicarMensaje(const Mensaje(
      id: 12,
      conversacionId: 5,
      usuarioId: 1,
      contenido: 'Enviado',
    ));

    expect(inbox.conversaciones.first.noLeidos, 0);
    expect(inbox.conversaciones.first.ultimoMensaje?.contenido, 'Enviado');
  });

  test('el mismo mensaje no duplica no leidos', () {
    const mensaje = Mensaje(
      id: 10,
      conversacionId: 5,
      usuarioId: 2,
      contenido: 'Hola',
    );
    inbox.aplicarMensaje(mensaje);
    inbox.aplicarMensaje(mensaje);

    expect(inbox.conversaciones.first.noLeidos, 1);
  });

  test('abrir el chat limpia el badge', () {
    inbox.abrir(8);
    expect(inbox.conversaciones.firstWhere((chat) => chat.id == 8).noLeidos, 0);
    expect(inbox.totalNoLeidos, 0);
  });
}
