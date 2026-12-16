import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';

class NotificationsInboxController extends ChangeNotifier {
  NotificationsInboxController({required this.api});

  final ApiClient api;

  static const tamanoPagina = 7;

  List<NotificacionApp> items = [];
  bool cargando = false;
  bool cargandoMas = false;
  bool hayMas = false;
  int pendientesServidor = 0;
  String? error;
  bool bandejaAbierta = false;
  bool _abriendo = false;

  int get noLeidas => bandejaAbierta
      ? items.where((item) => !item.leida).length
      : pendientesServidor;

  Future<void> cargar({bool silencioso = false}) async {
    if (!silencioso) {
      cargando = true;
      error = null;
      notifyListeners();
    }
    try {
      final pagina = await api.notificaciones(limite: tamanoPagina);
      items = pagina.items;
      hayMas = pagina.hayMas;
      if (!bandejaAbierta) {
        pendientesServidor = pagina.noLeidas;
      }
      cargando = false;
      error = null;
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

  Future<void> cargarMas() async {
    if (cargandoMas || !hayMas || items.isEmpty) {
      return;
    }
    cargandoMas = true;
    notifyListeners();
    try {
      final pagina = await api.notificaciones(
        limite: tamanoPagina,
        antesId: items.last.id,
      );
      final ids = items.map((item) => item.id).toSet();
      items = [
        ...items,
        for (final item in pagina.items)
          if (!ids.contains(item.id)) item,
      ];
      hayMas = pagina.hayMas;
    } catch (_) {
    } finally {
      cargandoMas = false;
      notifyListeners();
    }
  }

  void vaciar() {
    items = [];
    cargando = false;
    cargandoMas = false;
    hayMas = false;
    pendientesServidor = 0;
    error = null;
    bandejaAbierta = false;
    notifyListeners();
  }

  /// Como Facebook: al abrir la bandeja el badge se apaga.
  /// Lo que llegue mientras sigues dentro tampoco deja pendientes.
  Future<void> alAbrirBandeja() async {
    if (_abriendo || bandejaAbierta) {
      return;
    }
    _abriendo = true;
    bandejaAbierta = true;
    try {
      await marcarTodasLeidas();
      await cargar(silencioso: items.isNotEmpty);
    } finally {
      _abriendo = false;
    }
  }

  void alCerrarBandeja() {
    bandejaAbierta = false;
  }

  void aplicar(NotificacionApp aviso) {
    if (aviso.id <= 0) {
      return;
    }
    if (items.any((item) => item.id == aviso.id)) {
      return;
    }
    final visto = bandejaAbierta && !aviso.leida
        ? aviso.copyWith(leidaAt: DateTime.now().toIso8601String())
        : aviso;
    items = [visto, ...items];
    if (!bandejaAbierta && !aviso.leida) {
      pendientesServidor++;
    }
    notifyListeners();
    if (bandejaAbierta && !aviso.leida) {
      unawaited(_leerEnServidor(aviso.id));
    }
  }

  Future<void> marcarLeida(int id) async {
    final index = items.indexWhere((item) => item.id == id);
    if (index < 0 || items[index].leida) {
      return;
    }
    if (!bandejaAbierta && pendientesServidor > 0) {
      pendientesServidor--;
    }
    items = [
      for (var i = 0; i < items.length; i++)
        i == index
            ? items[i].copyWith(leidaAt: DateTime.now().toIso8601String())
            : items[i],
    ];
    notifyListeners();
    unawaited(_leerEnServidor(id));
  }

  Future<void> marcarTodasLeidas() async {
    pendientesServidor = 0;
    if (items.any((item) => !item.leida)) {
      final ahora = DateTime.now().toIso8601String();
      items = [
        for (final item in items)
          item.leida ? item : item.copyWith(leidaAt: ahora),
      ];
      notifyListeners();
    }
    try {
      await api.leerTodasNotificaciones();
    } catch (_) {}
  }

  Future<void> _leerEnServidor(int id) async {
    try {
      await api.leerNotificacion(id);
    } catch (_) {}
  }
}
