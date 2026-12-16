import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';

class ChatInboxController extends ChangeNotifier {
  ChatInboxController({
    required this.api,
    required this.yoId,
  });

  final ApiClient api;
  final int? Function() yoId;

  List<Conversacion> conversaciones = [];
  bool cargando = false;
  String? error;
  int? conversacionAbiertaId;
  final Set<int> _pendientes = {};

  int get totalNoLeidos =>
      conversaciones.fold<int>(0, (suma, chat) => suma + chat.noLeidos);

  Future<void> cargar({bool silencioso = false}) async {
    if (!silencioso) {
      cargando = true;
      error = null;
      notifyListeners();
    }
    try {
      final lista = await api.conversaciones();
      conversaciones = lista;
      cargando = false;
      error = null;
      if (conversacionAbiertaId != null) {
        marcarLeida(conversacionAbiertaId!);
      }
      notifyListeners();
    } on ApiException catch (e) {
      if (!silencioso) {
        error = e.detalle;
        cargando = false;
        notifyListeners();
      }
    } catch (e) {
      if (!silencioso) {
        error = e.toString();
        cargando = false;
        notifyListeners();
      }
    }
  }

  void vaciar() {
    conversaciones = [];
    conversacionAbiertaId = null;
    cargando = false;
    error = null;
    notifyListeners();
  }

  void abrir(int conversacionId) {
    conversacionAbiertaId = conversacionId;
    marcarLeida(conversacionId);
  }

  void cerrar(int conversacionId) {
    if (conversacionAbiertaId == conversacionId) {
      conversacionAbiertaId = null;
    }
  }

  void marcarLeida(int conversacionId) {
    final index = conversaciones.indexWhere((chat) => chat.id == conversacionId);
    if (index < 0 || conversaciones[index].noLeidos == 0) {
      return;
    }
    conversaciones = [
      for (var i = 0; i < conversaciones.length; i++)
        i == index ? conversaciones[i].copyWith(noLeidos: 0) : conversaciones[i],
    ];
    notifyListeners();
  }

  void aplicarMensaje(Mensaje mensaje, {String? tituloAutor}) {
    if (mensaje.conversacionId <= 0 || mensaje.id <= 0) {
      return;
    }
    final index = conversaciones.indexWhere((chat) => chat.id == mensaje.conversacionId);
    if (index < 0) {
      final contar = _debeContar(mensaje);
      conversaciones = [
        Conversacion(
          id: mensaje.conversacionId,
          titulo: tituloAutor,
          noLeidos: contar ? 1 : 0,
          ultimoMensajeAt: mensaje.creadoAt,
          ultimoMensaje: mensaje,
        ),
        ...conversaciones,
      ];
      notifyListeners();
      unawaited(_completar(mensaje.conversacionId));
      return;
    }

    final actual = conversaciones[index];
    if (actual.ultimoMensaje?.id == mensaje.id) {
      if (index != 0) {
        conversaciones = [
          actual,
          ...conversaciones.where((chat) => chat.id != actual.id),
        ];
        notifyListeners();
      }
      return;
    }

    final noLeidos = _debeContar(mensaje) ? actual.noLeidos + 1 : actual.noLeidos;
    final actualizada = actual.copyWith(
      ultimoMensaje: mensaje,
      ultimoMensajeAt: mensaje.creadoAt ?? actual.ultimoMensajeAt,
      noLeidos: noLeidos,
    );
    conversaciones = [
      actualizada,
      ...conversaciones.where((chat) => chat.id != actual.id),
    ];
    notifyListeners();
  }

  bool _debeContar(Mensaje mensaje) {
    final yo = yoId();
    if (yo != null && mensaje.usuarioId == yo) {
      return false;
    }
    return conversacionAbiertaId != mensaje.conversacionId;
  }

  Future<void> _completar(int conversacionId) async {
    if (!_pendientes.add(conversacionId)) {
      return;
    }
    try {
      final chat = await api.conversacion(conversacionId);
      final local = conversaciones.where((item) => item.id == conversacionId).firstOrNull;
      final mezclada = chat.copyWith(
        noLeidos: conversacionAbiertaId == conversacionId
            ? 0
            : (local?.noLeidos ?? chat.noLeidos),
        ultimoMensaje: local?.ultimoMensaje ?? chat.ultimoMensaje,
        ultimoMensajeAt: local?.ultimoMensajeAt ?? chat.ultimoMensajeAt,
      );
      conversaciones = [
        mezclada,
        ...conversaciones.where((item) => item.id != conversacionId),
      ];
      notifyListeners();
    } catch (_) {
    } finally {
      _pendientes.remove(conversacionId);
    }
  }
}
