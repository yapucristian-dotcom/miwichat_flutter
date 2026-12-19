import 'package:dio/dio.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/config/app_config.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_models.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_models.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_models.dart';
import 'package:miwichat_flutter/features/juegos/rabbit/rabbit_models.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_models.dart';

class ApiClient {
  ApiClient({Dio? dio, this.tokenProvider})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: AppConfig.apiBaseUrl,
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 20),
                headers: const {
                  'Accept': 'application/json',
                },
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = tokenProvider?.call();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final yaReintento = error.requestOptions.extra['reintento'] == true;
          final esRefresh = error.requestOptions.path.contains('/auth/refresh');
          if (error.response?.statusCode != 401 || yaReintento || esRefresh) {
            if (error.response?.statusCode == 401 && esRefresh) {
              onUnauthorized?.call();
            }
            handler.next(error);
            return;
          }

          final refresh = refreshTokenProvider?.call();
          if (refresh == null || refresh.isEmpty) {
            onUnauthorized?.call();
            handler.next(error);
            return;
          }

          try {
            final tokens = await _renovar(refresh);
            if (tokens == null) {
              onUnauthorized?.call();
              handler.next(error);
              return;
            }
            await onTokens?.call(tokens.access, tokens.refresh);
            final opciones = error.requestOptions;
            opciones.extra['reintento'] = true;
            opciones.headers['Authorization'] = 'Bearer ${tokens.access}';
            final reintento = await _dio.fetch(opciones);
            handler.resolve(reintento);
          } on DioException catch (renovacion) {
            if (renovacion.response?.statusCode == 401) {
              onUnauthorized?.call();
            }
            handler.next(error);
          } catch (_) {
            handler.next(error);
          }
        },
      ),
    );
  }

  final Dio _dio;
  final String? Function()? tokenProvider;
  String? Function()? refreshTokenProvider;
  Future<void> Function(String access, String refresh)? onTokens;
  int? Function()? usuarioIdProvider;
  void Function()? onUnauthorized;
  Future<({String access, String refresh})?>? _renovando;

  Future<Map<String, dynamic>> login({
    required String correo,
    required String contrasena,
  }) {
    return _post('/login', {
      'correo_electronico': correo,
      'contrasena': contrasena,
      'nombre_dispositivo': 'flutter',
    });
  }

  Future<Map<String, dynamic>> registro({
    required String nombreUsuario,
    required String correo,
    required String contrasena,
    required String contrasenaConfirmation,
  }) {
    return _post('/registro', {
      'nombre_usuario': nombreUsuario,
      'correo_electronico': correo,
      'contrasena': contrasena,
      'contrasena_confirmation': contrasenaConfirmation,
      'nombre_dispositivo': 'flutter',
    });
  }

  Future<void> recuperar(String correo) async {
    await _post('/recuperar-contrasena', {'correo_electronico': correo});
  }

  Future<void> restablecer({
    required String correo,
    required String codigo,
    required String contrasena,
    required String contrasenaConfirmation,
  }) async {
    await _post('/restablecer-contrasena', {
      'correo_electronico': correo,
      'codigo': codigo,
      'contrasena': contrasena,
      'contrasena_confirmation': contrasenaConfirmation,
    });
  }

  Future<({String access, String refresh})?> _renovar(String refresh) {
    final enCurso = _renovando;
    if (enCurso != null) {
      return enCurso;
    }
    final futuro = _pedirRefresh(refresh);
    _renovando = futuro;
    futuro.whenComplete(() {
      if (identical(_renovando, futuro)) {
        _renovando = null;
      }
    });
    return futuro;
  }

  Future<({String access, String refresh})?> _pedirRefresh(String refresh) async {
    final respuesta = await _dio.post(
      '/auth/refresh',
      data: {'refresh_token': refresh},
      options: Options(extra: {'reintento': true}),
    );
    final data = _leer(respuesta.data);
    final access = asString(data['token']);
    final nuevo = asString(data['refresh_token']) ?? refresh;
    if (access == null || access.isEmpty) {
      return null;
    }
    return (access: access, refresh: nuevo);
  }

  Future<void> logout({String? token}) async {
    try {
      await _dio.post(
        '/logout',
        options: token == null || token.isEmpty
            ? null
            : Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } catch (_) {}
  }

  Future<Usuario> usuario() async {
    final data = await _get('/usuario');
    return Usuario.fromJson(asMap(data['usuario']));
  }

  Future<List<CatalogoItem>> paises() => _catalogo('/paises');

  Future<List<CatalogoItem>> ciudades(int paisId) =>
      _catalogo('/ciudades', query: {'pais_id': paisId});

  Future<List<CatalogoItem>> idiomas() => _catalogo('/idiomas');

  Future<List<CatalogoItem>> intereses() => _catalogo('/intereses');

  Future<Usuario> actualizarPerfil(Map<String, dynamic> cuerpo) async {
    final data = await _put('/perfil', cuerpo);
    return Usuario.fromJson(asMap(data['usuario']));
  }

  Future<Usuario> subirFotoPerfil(String ruta) async {
    try {
      final respuesta = await _dio.post(
        '/perfil/foto',
        data: FormData.fromMap({
          'foto': await MultipartFile.fromFile(ruta, filename: 'foto.jpg'),
        }),
      );
      return Usuario.fromJson(asMap(_leer(respuesta.data)['usuario']));
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  Future<void> actualizarIdiomas(List<Map<String, dynamic>> idiomas) async {
    await _put('/perfil/idiomas', {'idiomas': idiomas});
  }

  Future<void> actualizarIntereses(List<int> ids) async {
    await _put('/perfil/intereses', {'interes_ids': ids});
  }

  Future<List<Usuario>> descubrir(Map<String, dynamic> filtros) async {
    final limpios = Map<String, dynamic>.from(filtros)
      ..removeWhere((key, value) => value == null || value == '');
    final data = await _get('/descubrir', query: limpios);
    return asList(data['data'])
        .whereType<Map>()
        .map((item) => Usuario.fromJson(asMap(item)))
        .toList();
  }

  Future<Usuario> perfilPublico(int id) async {
    final data = await _get('/usuarios/$id');
    return Usuario.fromJson(asMap(data['usuario']));
  }

  Future<void> heartbeat() async {
    await _post('/presencia/heartbeat', {});
  }

  Future<List<Conversacion>> conversaciones() async {
    final data = await _get('/conversaciones');
    return asList(data['data'])
        .whereType<Map>()
        .map((item) => Conversacion.fromJson(asMap(item)))
        .toList();
  }

  Future<Conversacion> abrirConversacion(int usuarioId) async {
    final data = await _post('/conversaciones', {'usuario_id': usuarioId});
    return Conversacion.fromJson(asMap(data['conversacion']));
  }

  Future<Conversacion> conversacion(int id) async {
    final data = await _get('/conversaciones/$id');
    return Conversacion.fromJson(asMap(data['conversacion']));
  }

  Future<
      ({
        Conversacion? conversacion,
        List<Mensaje> mensajes,
        bool tieneMas,
        int? siguienteAntesId,
      })> mensajes(int conversacionId, {int? antesId}) async {
    final data = await _get(
      '/conversaciones/$conversacionId/mensajes',
      query: {
        'antes_id': ?antesId,
      },
    );
    final meta = asMap(data['meta']);
    return (
      conversacion: data['conversacion'] is Map
          ? Conversacion.fromJson(asMap(data['conversacion']))
          : null,
      mensajes: asList(data['mensajes'])
          .whereType<Map>()
          .map((item) => Mensaje.fromJson(asMap(item)))
          .toList(),
      tieneMas: asBool(meta['tiene_mas']) ?? false,
      siguienteAntesId: asInt(meta['siguiente_antes_id']),
    );
  }

  Future<Mensaje> enviarTexto(int conversacionId, String contenido) async {
    final data = await _post('/conversaciones/$conversacionId/mensajes', {
      'contenido': contenido,
    });
    return Mensaje.fromJson(asMap(data['data']));
  }

  Future<Mensaje> enviarArchivo(
    int conversacionId,
    String ruta, {
    String? nombre,
  }) async {
    try {
      final filename = nombre ?? ruta.replaceAll('\\', '/').split('/').last;
      final respuesta = await _dio.post(
        '/conversaciones/$conversacionId/mensajes',
        data: FormData.fromMap({
          'archivo': await MultipartFile.fromFile(ruta, filename: filename),
        }),
        options: Options(
          sendTimeout: const Duration(seconds: 60),
          receiveTimeout: const Duration(seconds: 60),
        ),
      );
      return Mensaje.fromJson(asMap(_leer(respuesta.data)['data']));
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  Future<void> marcarLeido(int mensajeId) async {
    await _post('/mensajes/$mensajeId/leido', {});
  }

  Future<void> registrarDispositivo({
    required String token,
    required String plataforma,
    String? modelo,
    String? versionApp,
  }) async {
    await _post('/dispositivos', {
      'token_notificacion': token,
      'plataforma': plataforma,
      if (modelo != null && modelo.isNotEmpty) 'modelo': modelo,
      if (versionApp != null && versionApp.isNotEmpty) 'version_app': versionApp,
    });
  }

  Future<void> desactivarDispositivo(String token) async {
    try {
      await _dio.delete(
        '/dispositivos',
        data: {'token_notificacion': token},
      );
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  Future<Preferencias> preferencias() async {
    final data = await _get('/preferencias');
    return Preferencias.fromJson(asMap(data['preferencias']));
  }

  Future<Preferencias> actualizarPreferencias(Map<String, dynamic> cuerpo) async {
    final data = await _put('/preferencias', cuerpo);
    return Preferencias.fromJson(asMap(data['preferencias']));
  }

  Future<void> bloquear(int usuarioId, {String? motivo}) async {
    await _post('/usuarios/$usuarioId/bloquear', {
      if (motivo != null && motivo.isNotEmpty) 'motivo': motivo,
    });
  }

  Future<void> desbloquear(int usuarioId) async {
    try {
      await _dio.delete('/usuarios/$usuarioId/bloquear');
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  Future<List<Bloqueo>> bloqueos() async {
    final data = await _get('/bloqueos');
    return asList(data['data'])
        .whereType<Map>()
        .map((item) => Bloqueo.fromJson(asMap(item)))
        .toList();
  }

  Future<void> reportar(
    int usuarioId, {
    required String tipo,
    String? descripcion,
  }) async {
    await _post('/usuarios/$usuarioId/reportar', {
      'tipo': tipo,
      if (descripcion != null && descripcion.isNotEmpty) 'descripcion': descripcion,
    });
  }

  Future<List<PaisMapa>> mapaPaises() async {
    final data = await _get('/mapa/paises');
    return asList(data['data'])
        .whereType<Map>()
        .map((item) => PaisMapa.fromJson(asMap(item)))
        .toList();
  }

  Future<List<Usuario>> mapaPais(int paisId) async {
    final data = await _get('/mapa/paises/$paisId');
    return asList(data['data'])
        .whereType<Map>()
        .map((item) => Usuario.fromJson(asMap(item)))
        .toList();
  }

  Future<Conversacion> chatAleatorio({String? genero}) async {
    final data = await _post('/chat-aleatorio', {
      if (genero != null && genero.isNotEmpty) 'genero': genero,
    });
    return Conversacion.fromJson(asMap(data['conversacion']));
  }

  Future<List<Usuario>> matching() async {
    final data = await _get('/matching');
    return asList(data['data'])
        .whereType<Map>()
        .map((item) => Usuario.fromJson(asMap(item)))
        .toList();
  }

  Future<List<Sala>> salas({int? paisId}) async {
    final data = await _get('/salas', query: {'pais_id': ?paisId});
    return asList(data['data'])
        .whereType<Map>()
        .map((item) => Sala.fromJson(asMap(item)))
        .toList();
  }

  Future<Sala> unirseSala(int id) async {
    final data = await _post('/salas/$id/unirse', {});
    return Sala.fromJson(asMap(data['sala']));
  }

  Future<List<Amistad>> amistades() async {
    final data = await _get('/amistades');
    return asList(data['data']).whereType<Map>().map((item) => Amistad.fromJson(asMap(item))).toList();
  }

  Future<List<Amistad>> solicitudesAmistad() async {
    final data = await _get('/amistades/solicitudes');
    return asList(data['data']).whereType<Map>().map((item) => Amistad.fromJson(asMap(item))).toList();
  }

  Future<Amistad> solicitarAmistad(int usuarioId) async {
    final data = await _post('/usuarios/$usuarioId/amistad', {});
    return Amistad.fromJson(asMap(data['amistad']));
  }

  Future<void> aceptarAmistad(int id) async {
    await _post('/amistades/$id/aceptar', {});
  }

  Future<void> rechazarAmistad(int id) async {
    await _post('/amistades/$id/rechazar', {});
  }

  Future<void> invitarASala(String juego, int salaId, int usuarioId) async {
    await _post('/juegos/$juego/salas/$salaId/invitar', {
      'usuario_id': usuarioId,
    });
  }

  Future<({List<NotificacionApp> items, bool hayMas, int noLeidas})> notificaciones({
    int limite = 7,
    int? antesId,
  }) async {
    final data = await _get('/notificaciones', query: {
      'limite': limite,
      if (antesId != null) 'antes_id': antesId,
    });
    return (
      items: asList(data['data'])
          .whereType<Map>()
          .map((item) => NotificacionApp.fromJson(asMap(item)))
          .toList(),
      hayMas: asBool(data['hay_mas']) ?? false,
      noLeidas: asInt(data['no_leidas']) ?? 0,
    );
  }

  Future<void> leerNotificacion(int id) async {
    await _post('/notificaciones/$id/leida', {});
  }

  Future<void> leerTodasNotificaciones() async {
    await _post('/notificaciones/leer-todas', {});
  }

  SalaCrazycat _salaCrazycatDe(Map<String, dynamic> json) {
    return SalaCrazycat.fromJson(json, yoId: usuarioIdProvider?.call());
  }

  Future<List<SalaCrazycat>> salasCrazycat() async {
    final data = await _get('/juegos/crazycat/salas');
    return asList(data['data'])
        .whereType<Map>()
        .map((item) => _salaCrazycatDe(asMap(item)))
        .toList();
  }

  Future<SalaCrazycat> crearSalaCrazycat(String nombre) async {
    final data = await _post('/juegos/crazycat/salas', {'nombre': nombre});
    return _salaCrazycatDe(asMap(data['sala']));
  }

  Future<SalaCrazycat> salaCrazycat(int id) async {
    final data = await _get('/juegos/crazycat/salas/$id');
    return _salaCrazycatDe(asMap(data['sala']));
  }

  Future<SalaCrazycat> unirseSalaCrazycat(int id, {int? equipo}) async {
    final data = await _post('/juegos/crazycat/salas/$id/unirse', {
      'equipo': ?equipo,
    });
    return _salaCrazycatDe(asMap(data['sala']));
  }

  Future<SalaCrazycat> mobileSalaCrazycat(int id, String mobile, {bool? coraza}) async {
    final data = await _post('/juegos/crazycat/salas/$id/mobile', {
      'mobile': mobile,
      if (coraza != null) 'coraza': coraza,
    });
    return _salaCrazycatDe(asMap(data['sala']));
  }

  Future<SalaCrazycat> escenarioSalaCrazycat(
    int id, {
    String? mapa,
    int? segundosTurno,
    bool? ssSiempre,
    String? modo,
  }) async {
    final data = await _post('/juegos/crazycat/salas/$id/escenario', {
      'mapa': ?mapa,
      'segundos_turno': ?segundosTurno,
      'ss_siempre': ?ssSiempre,
      'modo': ?modo,
    });
    return _salaCrazycatDe(asMap(data['sala']));
  }

  Future<Map<String, dynamic>> chatSalaCrazycat(int id, String texto) async {
    final data = await _post('/juegos/crazycat/salas/$id/chat', {'texto': texto});
    return asMap(data['chat']);
  }

  Future<SalaCrazycat> listoSalaCrazycat(int id, {required bool listo}) async {
    final data = await _post('/juegos/crazycat/salas/$id/listo', {
      'listo': listo,
    });
    return _salaCrazycatDe(asMap(data['sala']));
  }

  Future<SalaCrazycat> equipoSalaCrazycat(int id, int equipo) async {
    final data = await _post('/juegos/crazycat/salas/$id/equipo', {
      'equipo': equipo,
    });
    return _salaCrazycatDe(asMap(data['sala']));
  }

  Future<void> salirSalaCrazycat(int id) async {
    try {
      await _dio.delete('/juegos/crazycat/salas/$id/salir');
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  Future<SalaCrazycat> terminarPartidaCrazycat(int id) async {
    final data = await _post('/juegos/crazycat/salas/$id/lobby', {});
    return _salaCrazycatDe(asMap(data['sala']));
  }

  Future<SalaCrazycat> iniciarSalaCrazycat(int id) async {
    final data = await _post('/juegos/crazycat/salas/$id/iniciar', {});
    return _salaCrazycatDe(asMap(data['sala']));
  }

  /// Las llamadas de partida llevan un plazo corto propio: si el servidor va
  /// lento hay que fallar rapido y reintentar, nunca dejar el bucle colgado.
  /// El connectTimeout global de 8 s no vale aqui: con artisan serve a un
  /// solo proceso, una cola de peticiones esperaba esos 8-20 s y eso es
  /// justo lo que el segundo jugador notaba al disparar.
  static const _tiempoPartida = Duration(seconds: 2);

  Future<void> accionCrazycat(int id, Map<String, dynamic> cuerpo) async {
    await _post(
      '/juegos/crazycat/salas/$id/accion',
      cuerpo,
      tiempoLimite: _tiempoPartida,
    );
  }

  /// Nota de voz de partida: va por HTTP aparte, nunca por el bucle de 50 ms.
  Future<Map<String, dynamic>> audioCrazycat(
    int id,
    String ruta, {
    String? cid,
    String? nombre,
  }) async {
    try {
      final filename = nombre ?? ruta.replaceAll('\\', '/').split('/').last;
      final respuesta = await _dio.post(
        '/juegos/crazycat/salas/$id/audio',
        data: FormData.fromMap({
          'archivo': await MultipartFile.fromFile(ruta, filename: filename),
          if (cid != null && cid.isNotEmpty) 'cid': cid,
        }),
        options: Options(
          sendTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      return _leer(respuesta.data);
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  /// Publica el snapshot y recoge de vuelta las acciones pendientes. El
  /// anfitrion necesita las dos cosas en cada ciclo, y en una sola peticion
  /// gasta la mitad de cupo y de trabajo del servidor.
  /// Publica el snapshot del anfitrion y devuelve las acciones pendientes.
  /// [sinSocket] avisa de que algun invitado no recibe el websocket y hay que
  /// publicar por HTTP a ritmo rapido para el.
  Future<({List<Map<String, dynamic>> acciones, bool sinSocket})> estadoCrazycat(
    int id,
    Map<String, dynamic> estado, {
    int despuesId = 0,
  }) async {
    final data = await _post(
      '/juegos/crazycat/salas/$id/estado?despues_id=$despuesId',
      {'estado': estado},
      tiempoLimite: _tiempoPartida,
    );
    return (
      acciones: asList(data['data']).whereType<Map>().map(asMap).toList(),
      sinSocket: data['sin_socket'] == true,
    );
  }

  /// Estado y acciones en una sola peticion: la partida sondea varias veces
  /// por segundo y dos llamadas por ciclo agotaban el limite de la API.
  /// Con [sinSocket] el invitado avisa de que no le llega el websocket.
  Future<
      ({
        bool terminada,
        bool enJuego,
        Map<String, dynamic>? estado,
        List<Map<String, dynamic>> acciones,
      })> sincronizarCrazycat(
    int id, {
    int despuesId = 0,
    bool sinSocket = false,
  }) async {
    final data = await _get(
      '/juegos/crazycat/salas/$id/sincronizar',
      query: {
        'despues_id': despuesId,
        if (sinSocket) 'sin_socket': 1,
      },
      tiempoLimite: _tiempoPartida,
    );
    final crudo = data['estado'];
    return (
      terminada: data['terminada'] == true,
      enJuego: data['en_juego'] == true,
      estado: crudo is Map ? asMap(crudo) : null,
      acciones: asList(data['data']).whereType<Map>().map(asMap).toList(),
    );
  }

  SalaRelampago _salaRelampagoDe(Map<String, dynamic> json) {
    return SalaRelampago.fromJson(json, yoId: usuarioIdProvider?.call());
  }

  Future<List<SalaRelampago>> salasRelampago() async {
    final data = await _get('/juegos/relampago/salas');
    return asList(data['data'])
        .whereType<Map>()
        .map((item) => _salaRelampagoDe(asMap(item)))
        .toList();
  }

  Future<SalaRelampago> crearSalaRelampago(String nombre) async {
    final data = await _post('/juegos/relampago/salas', {'nombre': nombre});
    return _salaRelampagoDe(asMap(data['sala']));
  }

  Future<SalaRelampago> salaRelampago(int id) async {
    final data = await _get('/juegos/relampago/salas/$id');
    return _salaRelampagoDe(asMap(data['sala']));
  }

  Future<SalaRelampago> unirseSalaRelampago(int id) async {
    final data = await _post('/juegos/relampago/salas/$id/unirse', {});
    return _salaRelampagoDe(asMap(data['sala']));
  }

  Future<SalaRelampago> configurarSalaRelampago(
    int id, {
    required String modo,
    int? idiomaId,
    int? paisId,
  }) async {
    final data = await _post('/juegos/relampago/salas/$id/configurar', {
      'modo': modo,
      'idioma_id': ?idiomaId,
      'pais_id': ?paisId,
    });
    return _salaRelampagoDe(asMap(data['sala']));
  }

  Future<void> salirSalaRelampago(int id) async {
    try {
      await _dio.delete('/juegos/relampago/salas/$id/salir');
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  Future<SalaRelampago> terminarPartidaRelampago(int id) async {
    final data = await _post('/juegos/relampago/salas/$id/lobby', {});
    return _salaRelampagoDe(asMap(data['sala']));
  }

  Future<SalaRelampago> iniciarSalaRelampago(
    int id, {
    String? modo,
    int? idiomaId,
    int? paisId,
  }) async {
    final data = await _post('/juegos/relampago/salas/$id/iniciar', {
      'modo': ?modo,
      'idioma_id': ?idiomaId,
      'pais_id': ?paisId,
    });
    return _salaRelampagoDe(asMap(data['sala']));
  }

  Future<({SalaRelampago sala, PartidaRelampago? partida, List<ChatRelampago> chat})>
      estadoRelampago(int id) async {
    final data = await _get('/juegos/relampago/salas/$id/estado');
    final crudo = data['partida'];
    return (
      sala: _salaRelampagoDe(asMap(data['sala'])),
      partida: crudo is Map ? PartidaRelampago.fromJson(asMap(crudo)) : null,
      chat: asList(data['chat'])
          .whereType<Map>()
          .map((item) => ChatRelampago.fromJson(asMap(item)))
          .toList(),
    );
  }

  Future<ChatRelampago> chatRelampago(int id, String texto) async {
    final data = await _post('/juegos/relampago/salas/$id/chat', {'texto': texto});
    return ChatRelampago.fromJson(asMap(data['chat']));
  }

  Future<ChatRelampago> audioRelampago(
    int id,
    String ruta, {
    String? cid,
    String? nombre,
  }) async {
    try {
      final filename = nombre ?? ruta.replaceAll('\\', '/').split('/').last;
      final respuesta = await _dio.post(
        '/juegos/relampago/salas/$id/audio',
        data: FormData.fromMap({
          'archivo': await MultipartFile.fromFile(ruta, filename: filename),
          if (cid != null && cid.isNotEmpty) 'cid': cid,
        }),
        options: Options(
          sendTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      return ChatRelampago.fromJson(asMap(_leer(respuesta.data)['chat']));
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  SalaDibujo _salaDibujoDe(Map<String, dynamic> json) {
    return SalaDibujo.fromJson(json, yoId: usuarioIdProvider?.call());
  }

  Future<List<SalaDibujo>> salasDibujo() async {
    final data = await _get('/juegos/dibujo/salas');
    return asList(data['data'])
        .whereType<Map>()
        .map((item) => _salaDibujoDe(asMap(item)))
        .toList();
  }

  Future<SalaDibujo> crearSalaDibujo(String nombre) async {
    final data = await _post('/juegos/dibujo/salas', {'nombre': nombre});
    return _salaDibujoDe(asMap(data['sala']));
  }

  Future<SalaDibujo> salaDibujo(int id) async {
    final data = await _get('/juegos/dibujo/salas/$id');
    return _salaDibujoDe(asMap(data['sala']));
  }

  Future<SalaDibujo> unirseSalaDibujo(int id) async {
    final data = await _post('/juegos/dibujo/salas/$id/unirse', {});
    return _salaDibujoDe(asMap(data['sala']));
  }

  Future<SalaDibujo> configurarSalaDibujo(int id, {required int rondas}) async {
    final data = await _post('/juegos/dibujo/salas/$id/configurar', {'rondas': rondas});
    return _salaDibujoDe(asMap(data['sala']));
  }

  Future<void> salirSalaDibujo(int id) async {
    try {
      await _dio.delete('/juegos/dibujo/salas/$id/salir');
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  Future<SalaDibujo> terminarPartidaDibujo(int id) async {
    final data = await _post('/juegos/dibujo/salas/$id/lobby', {});
    return _salaDibujoDe(asMap(data['sala']));
  }

  Future<SalaDibujo> iniciarSalaDibujo(int id, {int? rondas}) async {
    final data = await _post('/juegos/dibujo/salas/$id/iniciar', {
      'rondas': ?rondas,
    });
    return _salaDibujoDe(asMap(data['sala']));
  }

  SalaRabbit _salaRabbitDe(Map<String, dynamic> json) {
    return SalaRabbit.fromJson(json, yoId: usuarioIdProvider?.call());
  }

  Future<List<SalaRabbit>> salasRabbit() async {
    final data = await _get('/juegos/rabbit/salas');
    return asList(data['data'])
        .whereType<Map>()
        .map((item) => _salaRabbitDe(asMap(item)))
        .toList();
  }

  Future<SalaRabbit> crearSalaRabbit(String nombre) async {
    final data = await _post('/juegos/rabbit/salas', {'nombre': nombre});
    return _salaRabbitDe(asMap(data['sala']));
  }

  Future<SalaRabbit> salaRabbit(int id) async {
    final data = await _get('/juegos/rabbit/salas/$id');
    return _salaRabbitDe(asMap(data['sala']));
  }

  Future<SalaRabbit> unirseSalaRabbit(int id) async {
    final data = await _post('/juegos/rabbit/salas/$id/unirse', {});
    return _salaRabbitDe(asMap(data['sala']));
  }

  Future<SalaRabbit> configurarSalaRabbit(int id, {required String modo}) async {
    final data = await _post('/juegos/rabbit/salas/$id/configurar', {'modo': modo});
    return _salaRabbitDe(asMap(data['sala']));
  }

  Future<void> salirSalaRabbit(int id) async {
    try {
      await _dio.delete('/juegos/rabbit/salas/$id/salir');
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  Future<SalaRabbit> terminarPartidaRabbit(int id) async {
    final data = await _post('/juegos/rabbit/salas/$id/lobby', {});
    return _salaRabbitDe(asMap(data['sala']));
  }

  Future<SalaRabbit> iniciarSalaRabbit(int id) async {
    final data = await _post('/juegos/rabbit/salas/$id/iniciar', {});
    return _salaRabbitDe(asMap(data['sala']));
  }

  Future<void> accionRabbit(int id, Map<String, dynamic> cuerpo) async {
    await _post(
      '/juegos/rabbit/salas/$id/accion',
      cuerpo,
      tiempoLimite: _tiempoPartida,
    );
  }

  Future<List<Map<String, dynamic>>> estadoRabbit(
    int id,
    Map<String, dynamic> estado, {
    int despuesId = 0,
  }) async {
    final data = await _post(
      '/juegos/rabbit/salas/$id/estado?despues_id=$despuesId',
      {'estado': estado},
      tiempoLimite: _tiempoPartida,
    );
    return asList(data['data']).whereType<Map>().map(asMap).toList();
  }

  Future<
      ({
        bool terminada,
        bool enJuego,
        Map<String, dynamic>? estado,
      })> sincronizarRabbit(
    int id, {
    int despuesId = 0,
  }) async {
    final data = await _get(
      '/juegos/rabbit/salas/$id/sincronizar',
      query: {'despues_id': despuesId},
      tiempoLimite: _tiempoPartida,
    );
    final crudo = data['estado'];
    return (
      terminada: data['terminada'] == true,
      enJuego: data['en_juego'] == true,
      estado: crudo is Map ? asMap(crudo) : null,
    );
  }

  /// [despuesTrazoId] pide solo los trazos posteriores a ese id: el sondeo
  /// de cada segundo no arrastra el lienzo entero. [trazosDesde] es el primer
  /// id vigente (si avanza, alguien borro el lienzo) y [trazosUltimo] el
  /// ultimo asignado (si retrocede, la partida se reinicio).
  Future<
      ({
        SalaDibujo sala,
        PartidaDibujo? partida,
        List<ChatDibujo> chat,
        List<TrazoDibujo> trazos,
        int trazosDesde,
        int trazosUltimo,
      })> estadoDibujo(int id, {int despuesTrazoId = 0}) async {
    final data = await _get(
      '/juegos/dibujo/salas/$id/estado',
      query: despuesTrazoId > 0 ? {'despues_trazo_id': '$despuesTrazoId'} : null,
    );
    final crudo = data['partida'];
    return (
      sala: _salaDibujoDe(asMap(data['sala'])),
      partida: crudo is Map ? PartidaDibujo.fromJson(asMap(crudo)) : null,
      chat: asList(data['chat'])
          .whereType<Map>()
          .map((item) => ChatDibujo.fromJson(asMap(item)))
          .toList(),
      trazos: asList(data['trazos'])
          .whereType<Map>()
          .map((item) => TrazoDibujo.fromJson(asMap(item)))
          .toList(),
      trazosDesde: asInt(data['trazos_desde']) ?? 1,
      trazosUltimo: asInt(data['trazos_ultimo']) ?? 0,
    );
  }

  Future<ChatDibujo> chatDibujo(int id, String texto) async {
    final data = await _post('/juegos/dibujo/salas/$id/chat', {'texto': texto});
    return ChatDibujo.fromJson(asMap(data['chat']));
  }

  Future<ChatDibujo> audioDibujo(
    int id,
    String ruta, {
    String? cid,
    String? nombre,
  }) async {
    try {
      final filename = nombre ?? ruta.replaceAll('\\', '/').split('/').last;
      final respuesta = await _dio.post(
        '/juegos/dibujo/salas/$id/audio',
        data: FormData.fromMap({
          'archivo': await MultipartFile.fromFile(ruta, filename: filename),
          if (cid != null && cid.isNotEmpty) 'cid': cid,
        }),
        options: Options(
          sendTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      return ChatDibujo.fromJson(asMap(_leer(respuesta.data)['chat']));
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  Future<({SalaDibujo sala, PartidaDibujo? partida, bool acierto})> adivinarDibujo(
    int id, {
    required int ronda,
    required String texto,
  }) async {
    final data = await _post('/juegos/dibujo/salas/$id/adivinar', {
      'ronda': ronda,
      'texto': texto,
    });
    final crudo = data['partida'];
    return (
      sala: _salaDibujoDe(asMap(data['sala'])),
      partida: crudo is Map ? PartidaDibujo.fromJson(asMap(crudo)) : null,
      acierto: asBool(data['acierto']) ?? false,
    );
  }

  /// [cid] identifica el trazo desde el cliente; el servidor lo devuelve tal
  /// cual para casar el provisional con el confirmado.
  Future<TrazoDibujo> trazoDibujo(
    int id, {
    required String color,
    required int grosor,
    required List<({double x, double y})> puntos,
    String? cid,
  }) async {
    final data = await _post('/juegos/dibujo/salas/$id/trazo', {
      'color': color,
      'grosor': grosor,
      'puntos': [
        for (final punto in puntos) {'x': punto.x, 'y': punto.y},
      ],
      'cid': ?cid,
    });
    return TrazoDibujo.fromJson(asMap(data['trazo']));
  }

  Future<void> borrarDibujo(int id) async {
    await _post('/juegos/dibujo/salas/$id/borrar', {});
  }

  Future<({SalaRelampago sala, PartidaRelampago? partida})> responderRelampago(
    int id, {
    required int ronda,
    required int opcion,
  }) async {
    final data = await _post('/juegos/relampago/salas/$id/responder', {
      'ronda': ronda,
      'opcion': opcion,
    });
    final crudo = data['partida'];
    return (
      sala: _salaRelampagoDe(asMap(data['sala'])),
      partida: crudo is Map ? PartidaRelampago.fromJson(asMap(crudo)) : null,
    );
  }

  Future<String> traducirMensaje(int mensajeId, int idiomaId) async {
    final data = await _post('/mensajes/$mensajeId/traducir', {'idioma_id': idiomaId});
    return asString(asMap(data['traduccion'])['contenido']) ?? '';
  }

  Future<List<CatalogoItem>> _catalogo(
    String ruta, {
    Map<String, dynamic>? query,
  }) async {
    final data = await _get(ruta, query: query);
    return asList(data['data'])
        .whereType<Map>()
        .map((item) => CatalogoItem.fromJson(asMap(item)))
        .toList();
  }

  Future<Map<String, dynamic>> _get(
    String ruta, {
    Map<String, dynamic>? query,
    Duration? tiempoLimite,
  }) async {
    try {
      final respuesta = await _dio.get(
        ruta,
        queryParameters: query,
        options: _conTiempo(tiempoLimite),
      );
      return _leer(respuesta.data);
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  SalaVerdad _salaVerdadDe(Map<String, dynamic> json) {
    return SalaVerdad.fromJson(json, yoId: usuarioIdProvider?.call());
  }

  Future<List<SalaVerdad>> salasVerdad() async {
    final data = await _get('/juegos/verdad/salas');
    return asList(data['data']).whereType<Map>().map((item) => _salaVerdadDe(asMap(item))).toList();
  }

  Future<SalaVerdad> crearSalaVerdad(String nombre) async {
    final data = await _post('/juegos/verdad/salas', {'nombre': nombre});
    return _salaVerdadDe(asMap(data['sala']));
  }

  Future<SalaVerdad> salaVerdad(int id) async {
    final data = await _get('/juegos/verdad/salas/$id');
    return _salaVerdadDe(asMap(data['sala']));
  }

  Future<SalaVerdad> unirseSalaVerdad(int id) async {
    final data = await _post('/juegos/verdad/salas/$id/unirse', {});
    return _salaVerdadDe(asMap(data['sala']));
  }

  Future<void> salirSalaVerdad(int id) async {
    await _dio.delete('/juegos/verdad/salas/$id/salir');
  }

  Future<void> lobbyVerdad(int id) async {
    await _post('/juegos/verdad/salas/$id/lobby', {});
  }

  Future<void> iniciarVerdad(int id) async {
    await _post('/juegos/verdad/salas/$id/iniciar', {});
  }

  Future<PartidaVerdad> partidaVerdad(int id) async {
    final data = await _get('/juegos/verdad/salas/$id/partida');
    return PartidaVerdad.fromJson(data, yoId: usuarioIdProvider?.call());
  }

  Future<PartidaVerdad> categoriasVerdad(int id, List<String> categorias, int rondas) async {
    final data = await _post('/juegos/verdad/salas/$id/categorias', {
      'categorias': categorias,
      'rondas': rondas,
    });
    return PartidaVerdad.fromJson(data, yoId: usuarioIdProvider?.call());
  }

  Future<PartidaVerdad> consentimientoVerdad(int id) async {
    final data = await _post('/juegos/verdad/salas/$id/consentimiento', {});
    return PartidaVerdad.fromJson(data, yoId: usuarioIdProvider?.call());
  }

  Future<PartidaVerdad> elegirVerdad(int id, String modalidad) async {
    final data = await _post('/juegos/verdad/salas/$id/elegir', {'modalidad': modalidad});
    return PartidaVerdad.fromJson(data, yoId: usuarioIdProvider?.call());
  }

  Future<PartidaVerdad> responderVerdadTexto(int id, String texto) async {
    final data = await _post('/juegos/verdad/salas/$id/responder', {'texto': texto});
    return PartidaVerdad.fromJson(data, yoId: usuarioIdProvider?.call());
  }

  Future<PartidaVerdad> responderVerdadArchivo(int id, String ruta, {String? nombre}) async {
    try {
      final filename = nombre ?? ruta.replaceAll('\\', '/').split('/').last;
      final respuesta = await _dio.post(
        '/juegos/verdad/salas/$id/responder',
        data: FormData.fromMap({
          'archivo': await MultipartFile.fromFile(ruta, filename: filename),
        }),
        options: Options(
          sendTimeout: const Duration(seconds: 40),
          receiveTimeout: const Duration(seconds: 40),
        ),
      );
      return PartidaVerdad.fromJson(_leer(respuesta.data), yoId: usuarioIdProvider?.call());
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  Future<PartidaVerdad> rechazarVerdad(int id) async {
    final data = await _post('/juegos/verdad/salas/$id/rechazar', {});
    return PartidaVerdad.fromJson(data, yoId: usuarioIdProvider?.call());
  }

  Future<void> reportarVerdad(int id, {int? turnoId}) async {
    await _post('/juegos/verdad/salas/$id/reportar', {'turno_id': turnoId});
  }

  Map<String, dynamic> _leer(dynamic cuerpo) {
    final mapa = asMap(cuerpo);
    if (!mapa.containsKey('success')) {
      return mapa;
    }
    if (mapa['success'] == false) {
      throw _desdeSobre(mapa, null);
    }
    final data = mapa['data'];
    if (data is Map) {
      return asMap(data);
    }
    return {};
  }

  Future<Map<String, dynamic>> _post(
    String ruta,
    Map<String, dynamic> cuerpo, {
    Duration? tiempoLimite,
  }) async {
    try {
      final respuesta = await _dio.post(
        ruta,
        data: cuerpo,
        options: _conTiempo(tiempoLimite),
      );
      return _leer(respuesta.data);
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  Options? _conTiempo(Duration? tiempoLimite) {
    if (tiempoLimite == null) {
      return null;
    }
    return Options(
      sendTimeout: tiempoLimite,
      receiveTimeout: tiempoLimite,
    );
  }

  Future<Map<String, dynamic>> _put(
    String ruta,
    Map<String, dynamic> cuerpo,
  ) async {
    try {
      final respuesta = await _dio.put(ruta, data: cuerpo);
      return _leer(respuesta.data);
    } on DioException catch (error) {
      throw _mapear(error);
    }
  }

  ApiException _mapear(DioException error) {
    final data = error.response?.data;
    if (data is Map) {
      return _desdeSobre(asMap(data), error.response?.statusCode);
    }
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout) {
      return const ApiException(
        'No hay conexion con el servidor.',
      );
    }
    return ApiException(
      'Ocurrio un error inesperado.',
      codigo: error.response?.statusCode,
    );
  }

  ApiException _desdeSobre(Map<String, dynamic> mapa, int? codigo) {
    final errores = <String, List<String>>{};
    final crudos = mapa['errors'];
    if (crudos is Map) {
      crudos.forEach((key, value) {
        errores['$key'] = asList(value).map((item) => '$item').toList();
      });
    } else if (crudos is List) {
      for (final item in crudos) {
        if (item is! Map) continue;
        final campo = asString(item['field']) ?? 'general';
        final texto = asString(item['message']) ?? '';
        errores.putIfAbsent(campo, () => []).add(texto);
      }
    }
    final mensaje = asString(mapa['message']) ??
        asString(mapa['mensaje']) ??
        'No se pudo completar la solicitud.';
    return ApiException(mensaje, campoErrores: errores, codigo: codigo);
  }
}
