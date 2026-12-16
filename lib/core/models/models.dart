import 'dart:convert';

import 'package:miwichat_flutter/core/utils/presencia.dart';

int? asInt(dynamic value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse('$value');
}

String? asString(dynamic value) {
  if (value == null) {
    return null;
  }
  final texto = '$value';
  return texto.isEmpty || texto == 'null' ? null : texto;
}

bool? asBool(dynamic value) {
  if (value is bool) {
    return value;
  }
  if (value == 1 || value == '1' || value == 'true') {
    return true;
  }
  if (value == 0 || value == '0' || value == 'false') {
    return false;
  }
  return null;
}

double? asDouble(dynamic value) {
  if (value is double) {
    return value;
  }
  if (value is num) {
    return value.toDouble();
  }
  return double.tryParse('$value');
}

Map<String, dynamic> datosNotificacion(dynamic value) {
  if (value is String && value.isNotEmpty) {
    try {
      return asMap(jsonDecode(value));
    } catch (_) {}
  }
  return asMap(value);
}

Map<String, dynamic> asMap(dynamic value) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  if (value is Map) {
    return value.map((key, val) => MapEntry('$key', val));
  }
  return {};
}

List<dynamic> asList(dynamic value) {
  if (value is List) {
    return value;
  }
  return const [];
}

class CatalogoItem {
  const CatalogoItem({
    required this.id,
    required this.nombre,
    this.codigo,
    this.emoji,
    this.extra = const {},
  });

  final int id;
  final String nombre;
  final String? codigo;
  final String? emoji;
  final Map<String, dynamic> extra;

  factory CatalogoItem.fromJson(Map<String, dynamic> json) {
    return CatalogoItem(
      id: asInt(json['id']) ?? 0,
      nombre: asString(json['nombre']) ?? '',
      codigo: asString(json['codigo'] ?? json['codigo_iso']),
      emoji: asString(json['emoji'] ?? json['emoji_bandera']),
      extra: json,
    );
  }
}

class Foto {
  const Foto({
    required this.id,
    required this.url,
    this.miniaturaUrl,
    this.esPrincipal = false,
  });

  final int id;
  final String url;
  final String? miniaturaUrl;
  final bool esPrincipal;

  factory Foto.fromJson(Map<String, dynamic> json) {
    return Foto(
      id: asInt(json['id']) ?? 0,
      url: asString(json['url']) ?? '',
      miniaturaUrl: asString(json['miniatura_url']),
      esPrincipal: asBool(json['es_principal']) ?? false,
    );
  }
}

class IdiomaUsuario {
  const IdiomaUsuario({
    required this.id,
    required this.nombre,
    this.codigo,
    this.nivel,
    this.esPrincipal = false,
  });

  final int id;
  final String nombre;
  final String? codigo;
  final String? nivel;
  final bool esPrincipal;

  factory IdiomaUsuario.fromJson(Map<String, dynamic> json) {
    return IdiomaUsuario(
      id: asInt(json['id']) ?? 0,
      nombre: asString(json['nombre']) ?? '',
      codigo: asString(json['codigo']),
      nivel: asString(json['nivel']),
      esPrincipal: asBool(json['es_principal']) ?? false,
    );
  }
}

class Interes {
  const Interes({
    required this.id,
    required this.nombre,
    this.emoji,
  });

  final int id;
  final String nombre;
  final String? emoji;

  factory Interes.fromJson(Map<String, dynamic> json) {
    return Interes(
      id: asInt(json['id']) ?? 0,
      nombre: asString(json['nombre']) ?? '',
      emoji: asString(json['emoji']),
    );
  }
}

class Perfil {
  const Perfil({
    this.nombreMostrar,
    this.fechaNacimiento,
    this.genero,
    this.biografia,
    this.fotoPerfilUrl,
    this.mostrarEdad,
    this.mostrarCiudad,
    this.onboardingCompleto,
    this.edad,
    this.pais,
    this.ciudad,
  });

  final String? nombreMostrar;
  final String? fechaNacimiento;
  final String? genero;
  final String? biografia;
  final String? fotoPerfilUrl;
  final bool? mostrarEdad;
  final bool? mostrarCiudad;
  final bool? onboardingCompleto;
  final int? edad;
  final CatalogoItem? pais;
  final CatalogoItem? ciudad;

  factory Perfil.fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) {
      return const Perfil();
    }
    final pais = json['pais'];
    final ciudad = json['ciudad'];
    return Perfil(
      nombreMostrar: asString(json['nombre_mostrar']),
      fechaNacimiento: asString(json['fecha_nacimiento']),
      genero: asString(json['genero']),
      biografia: asString(json['biografia']),
      fotoPerfilUrl: asString(json['foto_perfil_url']),
      mostrarEdad: asBool(json['mostrar_edad']),
      mostrarCiudad: asBool(json['mostrar_ciudad']),
      onboardingCompleto: asBool(json['onboarding_completo']),
      edad: asInt(json['edad']),
      pais: pais is Map ? CatalogoItem.fromJson(asMap(pais)) : null,
      ciudad: ciudad is Map ? CatalogoItem.fromJson(asMap(ciudad)) : null,
    );
  }
}

class Preferencias {
  const Preferencias({
    this.permitirMensajesDesconocidos = true,
    this.permitirImagenes = true,
    this.permitirVideos = true,
    this.permitirAudios = true,
    this.permitirArchivos = true,
    this.quienPuedeEnviarImagenes = 'todos',
    this.quienPuedeEnviarVideos = 'todos',
    this.quienPuedeEnviarAudios = 'todos',
    this.quienPuedeEnviarArchivos = 'todos',
    this.mostrarEstadoOnline = true,
    this.mostrarUltimoVisto = true,
    this.permitirSolicitudesAmistad = true,
    this.recibirNotificaciones = true,
    this.modoPrivacidad = 'publico',
    this.mostrarEnDescubrimiento = true,
    this.mostrarEnMapa = true,
    this.compartirUbicacion = false,
  });

  final bool permitirMensajesDesconocidos;
  final bool permitirImagenes;
  final bool permitirVideos;
  final bool permitirAudios;
  final bool permitirArchivos;
  final String quienPuedeEnviarImagenes;
  final String quienPuedeEnviarVideos;
  final String quienPuedeEnviarAudios;
  final String quienPuedeEnviarArchivos;
  final bool mostrarEstadoOnline;
  final bool mostrarUltimoVisto;
  final bool permitirSolicitudesAmistad;
  final bool recibirNotificaciones;
  final String modoPrivacidad;
  final bool mostrarEnDescubrimiento;
  final bool mostrarEnMapa;
  final bool compartirUbicacion;

  factory Preferencias.fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) {
      return const Preferencias();
    }
    return Preferencias(
      permitirMensajesDesconocidos:
          asBool(json['permitir_mensajes_desconocidos']) ?? true,
      permitirImagenes: asBool(json['permitir_imagenes']) ?? true,
      permitirVideos: asBool(json['permitir_videos']) ?? true,
      permitirAudios: asBool(json['permitir_audios']) ?? true,
      permitirArchivos: asBool(json['permitir_archivos']) ?? true,
      quienPuedeEnviarImagenes:
          asString(json['quien_puede_enviar_imagenes']) ?? 'todos',
      quienPuedeEnviarVideos:
          asString(json['quien_puede_enviar_videos']) ?? 'todos',
      quienPuedeEnviarAudios:
          asString(json['quien_puede_enviar_audios']) ?? 'todos',
      quienPuedeEnviarArchivos:
          asString(json['quien_puede_enviar_archivos']) ?? 'todos',
      mostrarEstadoOnline: asBool(json['mostrar_estado_online']) ?? true,
      mostrarUltimoVisto: asBool(json['mostrar_ultimo_visto']) ?? true,
      permitirSolicitudesAmistad:
          asBool(json['permitir_solicitudes_amistad']) ?? true,
      recibirNotificaciones: asBool(json['recibir_notificaciones']) ?? true,
      modoPrivacidad: asString(json['modo_privacidad']) ?? 'publico',
      mostrarEnDescubrimiento: asBool(json['mostrar_en_descubrimiento']) ?? true,
      mostrarEnMapa: asBool(json['mostrar_en_mapa']) ?? true,
      compartirUbicacion: asBool(json['compartir_ubicacion']) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'permitir_mensajes_desconocidos': permitirMensajesDesconocidos,
        'permitir_imagenes': permitirImagenes,
        'permitir_videos': permitirVideos,
        'permitir_audios': permitirAudios,
        'permitir_archivos': permitirArchivos,
        'quien_puede_enviar_imagenes': quienPuedeEnviarImagenes,
        'quien_puede_enviar_videos': quienPuedeEnviarVideos,
        'quien_puede_enviar_audios': quienPuedeEnviarAudios,
        'quien_puede_enviar_archivos': quienPuedeEnviarArchivos,
        'mostrar_estado_online': mostrarEstadoOnline,
        'mostrar_ultimo_visto': mostrarUltimoVisto,
        'permitir_solicitudes_amistad': permitirSolicitudesAmistad,
        'recibir_notificaciones': recibirNotificaciones,
        'modo_privacidad': modoPrivacidad,
        'mostrar_en_descubrimiento': mostrarEnDescubrimiento,
        'mostrar_en_mapa': mostrarEnMapa,
        'compartir_ubicacion': compartirUbicacion,
      };

  Preferencias copyWith({
    bool? permitirMensajesDesconocidos,
    bool? permitirImagenes,
    bool? permitirVideos,
    bool? permitirAudios,
    bool? permitirArchivos,
    String? quienPuedeEnviarImagenes,
    String? quienPuedeEnviarVideos,
    String? quienPuedeEnviarAudios,
    String? quienPuedeEnviarArchivos,
    bool? mostrarEstadoOnline,
    bool? mostrarUltimoVisto,
    bool? permitirSolicitudesAmistad,
    bool? recibirNotificaciones,
    String? modoPrivacidad,
    bool? mostrarEnDescubrimiento,
    bool? mostrarEnMapa,
    bool? compartirUbicacion,
  }) {
    return Preferencias(
      permitirMensajesDesconocidos:
          permitirMensajesDesconocidos ?? this.permitirMensajesDesconocidos,
      permitirImagenes: permitirImagenes ?? this.permitirImagenes,
      permitirVideos: permitirVideos ?? this.permitirVideos,
      permitirAudios: permitirAudios ?? this.permitirAudios,
      permitirArchivos: permitirArchivos ?? this.permitirArchivos,
      quienPuedeEnviarImagenes:
          quienPuedeEnviarImagenes ?? this.quienPuedeEnviarImagenes,
      quienPuedeEnviarVideos:
          quienPuedeEnviarVideos ?? this.quienPuedeEnviarVideos,
      quienPuedeEnviarAudios:
          quienPuedeEnviarAudios ?? this.quienPuedeEnviarAudios,
      quienPuedeEnviarArchivos:
          quienPuedeEnviarArchivos ?? this.quienPuedeEnviarArchivos,
      mostrarEstadoOnline: mostrarEstadoOnline ?? this.mostrarEstadoOnline,
      mostrarUltimoVisto: mostrarUltimoVisto ?? this.mostrarUltimoVisto,
      permitirSolicitudesAmistad:
          permitirSolicitudesAmistad ?? this.permitirSolicitudesAmistad,
      recibirNotificaciones:
          recibirNotificaciones ?? this.recibirNotificaciones,
      modoPrivacidad: modoPrivacidad ?? this.modoPrivacidad,
      mostrarEnDescubrimiento:
          mostrarEnDescubrimiento ?? this.mostrarEnDescubrimiento,
      mostrarEnMapa: mostrarEnMapa ?? this.mostrarEnMapa,
      compartirUbicacion: compartirUbicacion ?? this.compartirUbicacion,
    );
  }
}

class Usuario {
  const Usuario({
    required this.id,
    required this.nombreUsuario,
    this.correoElectronico,
    this.online,
    this.ultimoVistoAt,
    this.perfil = const Perfil(),
    this.preferencias,
    this.idiomas = const [],
    this.intereses = const [],
    this.fotos = const [],
    this.afinidad,
    this.distanciaMetros,
    this.esAmigo,
    this.amistadEstado,
  });

  final int id;
  final String nombreUsuario;
  final String? correoElectronico;
  final bool? online;
  final String? ultimoVistoAt;
  final Perfil perfil;
  final Preferencias? preferencias;
  final List<IdiomaUsuario> idiomas;
  final List<Interes> intereses;
  final List<Foto> fotos;
  final int? afinidad;
  final int? distanciaMetros;
  final bool? esAmigo;
  final String? amistadEstado;

  String get nombreVisible =>
      perfil.nombreMostrar?.trim().isNotEmpty == true
          ? perfil.nombreMostrar!
          : nombreUsuario;

  String get etiquetaPresencia => etiquetaPresenciaDe(
        online: online,
        ultimoVistoAt: ultimoVistoAt,
      );

  String? get fotoUrl =>
      perfil.fotoPerfilUrl ??
      (fotos.isEmpty ? null : fotos.first.url);

  bool get onboardingCompleto => perfil.onboardingCompleto ?? false;

  factory Usuario.fromJson(Map<String, dynamic> json) {
    final mapa = json['id'] == null && json['data'] is Map
        ? asMap(json['data'])
        : json;
    return Usuario(
      id: asInt(mapa['id']) ?? 0,
      nombreUsuario: asString(mapa['nombre_usuario']) ?? '',
      correoElectronico: asString(mapa['correo_electronico']),
      online: asBool(mapa['online']),
      ultimoVistoAt: asString(mapa['ultimo_visto_at']),
      perfil: Perfil.fromJson(
        mapa['perfil'] is Map ? asMap(mapa['perfil']) : null,
      ),
      preferencias: mapa['preferencias'] is Map
          ? Preferencias.fromJson(asMap(mapa['preferencias']))
          : null,
      idiomas: asList(mapa['idiomas'])
          .whereType<Map>()
          .map((item) => IdiomaUsuario.fromJson(asMap(item)))
          .toList(),
      intereses: asList(mapa['intereses'])
          .whereType<Map>()
          .map((item) => Interes.fromJson(asMap(item)))
          .toList(),
      fotos: asList(mapa['fotos'])
          .whereType<Map>()
          .map((item) => Foto.fromJson(asMap(item)))
          .toList(),
      afinidad: asInt(mapa['afinidad']),
      distanciaMetros: asInt(mapa['distancia_metros']),
      esAmigo: asBool(mapa['es_amigo']),
      amistadEstado: asString(mapa['amistad_estado']),
    );
  }
}

class Mensaje {
  const Mensaje({
    required this.id,
    required this.conversacionId,
    this.usuarioId,
    this.tipo = 'texto',
    this.contenido,
    this.archivoUrl,
    this.duracionSegundos,
    this.creadoAt,
    this.leido = false,
  });

  final int id;
  final int conversacionId;
  final int? usuarioId;
  final String tipo;
  final String? contenido;
  final String? archivoUrl;
  final int? duracionSegundos;
  final String? creadoAt;
  final bool leido;

  bool get esImagen => tipo == 'imagen';
  bool get esAudio => tipo == 'audio';

  String get vistaPrevia {
    if (contenido != null && contenido!.trim().isNotEmpty) {
      return contenido!;
    }
    if (esAudio) {
      return 'Nota de voz';
    }
    if (esImagen) {
      return 'Imagen';
    }
    return 'Adjunto';
  }

  Mensaje copyWith({bool? leido}) {
    return Mensaje(
      id: id,
      conversacionId: conversacionId,
      usuarioId: usuarioId,
      tipo: tipo,
      contenido: contenido,
      archivoUrl: archivoUrl,
      duracionSegundos: duracionSegundos,
      creadoAt: creadoAt,
      leido: leido ?? this.leido,
    );
  }

  factory Mensaje.fromJson(Map<String, dynamic> json) {
    return Mensaje(
      id: asInt(json['id']) ?? 0,
      conversacionId: asInt(json['conversacion_id']) ?? 0,
      usuarioId: asInt(json['usuario_id']),
      tipo: asString(json['tipo']) ?? 'texto',
      contenido: asString(json['contenido']),
      archivoUrl: asString(json['archivo_url']),
      duracionSegundos: asInt(json['duracion_segundos']),
      creadoAt: asString(json['creado_at']),
      leido: asBool(json['leido']) ?? false,
    );
  }
}

class Conversacion {
  const Conversacion({
    required this.id,
    this.tipo = 'privada',
    this.titulo,
    this.noLeidos = 0,
    this.ultimoMensajeAt,
    this.otro,
    this.ultimoMensaje,
    this.salaNombre,
  });

  final int id;
  final String tipo;
  final String? titulo;
  final int noLeidos;
  final String? ultimoMensajeAt;
  final Usuario? otro;
  final Mensaje? ultimoMensaje;
  final String? salaNombre;

  String get tituloVisible {
    if (tipo == 'sala') {
      return salaNombre ?? titulo ?? 'Sala';
    }
    return otro?.nombreVisible ?? titulo ?? 'Conversación';
  }

  Conversacion copyWith({
    int? noLeidos,
    String? ultimoMensajeAt,
    Usuario? otro,
    Mensaje? ultimoMensaje,
    String? titulo,
    String? salaNombre,
  }) {
    return Conversacion(
      id: id,
      tipo: tipo,
      titulo: titulo ?? this.titulo,
      noLeidos: noLeidos ?? this.noLeidos,
      ultimoMensajeAt: ultimoMensajeAt ?? this.ultimoMensajeAt,
      otro: otro ?? this.otro,
      ultimoMensaje: ultimoMensaje ?? this.ultimoMensaje,
      salaNombre: salaNombre ?? this.salaNombre,
    );
  }

  factory Conversacion.fromJson(Map<String, dynamic> json) {
    final sala = asMap(json['sala']);
    return Conversacion(
      id: asInt(json['id']) ?? 0,
      tipo: asString(json['tipo']) ?? 'privada',
      titulo: asString(json['titulo']),
      noLeidos: asInt(json['no_leidos']) ?? 0,
      ultimoMensajeAt: asString(json['ultimo_mensaje_at']),
      otro: json['otro'] is Map ? Usuario.fromJson(asMap(json['otro'])) : null,
      ultimoMensaje: json['ultimo_mensaje'] is Map
          ? Mensaje.fromJson(asMap(json['ultimo_mensaje']))
          : null,
      salaNombre: asString(sala['nombre']),
    );
  }
}

class Bloqueo {
  const Bloqueo({
    required this.id,
    this.motivo,
    required this.usuario,
  });

  final int id;
  final String? motivo;
  final Usuario usuario;

  factory Bloqueo.fromJson(Map<String, dynamic> json) {
    return Bloqueo(
      id: asInt(json['id']) ?? 0,
      motivo: asString(json['motivo']),
      usuario: Usuario.fromJson(asMap(json['usuario'])),
    );
  }
}

class PaisMapa {
  const PaisMapa({
    required this.id,
    required this.nombre,
    this.codigoIso,
    this.emoji,
    this.total = 0,
    this.enLinea = 0,
  });

  final int id;
  final String nombre;
  final String? codigoIso;
  final String? emoji;
  final int total;
  final int enLinea;

  factory PaisMapa.fromJson(Map<String, dynamic> json) {
    return PaisMapa(
      id: asInt(json['id']) ?? 0,
      nombre: asString(json['nombre']) ?? '',
      codigoIso: asString(json['codigo_iso']),
      emoji: asString(json['emoji_bandera']),
      total: asInt(json['total']) ?? 0,
      enLinea: asInt(json['en_linea']) ?? 0,
    );
  }
}

class Sala {
  const Sala({
    required this.id,
    required this.nombre,
    this.descripcion,
    this.miembros = 0,
    this.soyMiembro = false,
    this.conversacionId,
    this.pais,
    this.interes,
  });

  final int id;
  final String nombre;
  final String? descripcion;
  final int miembros;
  final bool soyMiembro;
  final int? conversacionId;
  final CatalogoItem? pais;
  final Interes? interes;

  factory Sala.fromJson(Map<String, dynamic> json) {
    return Sala(
      id: asInt(json['id']) ?? 0,
      nombre: asString(json['nombre']) ?? '',
      descripcion: asString(json['descripcion']),
      miembros: asInt(json['miembros']) ?? 0,
      soyMiembro: asBool(json['soy_miembro']) ?? false,
      conversacionId: asInt(json['conversacion_id']),
      pais: json['pais'] is Map ? CatalogoItem.fromJson(asMap(json['pais'])) : null,
      interes: json['interes'] is Map ? Interes.fromJson(asMap(json['interes'])) : null,
    );
  }
}

class Amistad {
  const Amistad({
    required this.id,
    required this.estado,
    this.soySolicitante = false,
    this.usuario,
  });

  final int id;
  final String estado;
  final bool soySolicitante;
  final Usuario? usuario;

  factory Amistad.fromJson(Map<String, dynamic> json) {
    return Amistad(
      id: asInt(json['id']) ?? 0,
      estado: asString(json['estado']) ?? '',
      soySolicitante: asBool(json['soy_solicitante']) ?? false,
      usuario: json['usuario'] is Map ? Usuario.fromJson(asMap(json['usuario'])) : null,
    );
  }
}

class NotificacionApp {
  const NotificacionApp({
    required this.id,
    required this.titulo,
    this.tipo,
    this.cuerpo,
    this.leidaAt,
    this.creadoAt,
    this.fotoPerfilUrl,
    this.datos = const {},
  });

  final int id;
  final String titulo;
  final String? tipo;
  final String? cuerpo;
  final String? leidaAt;
  final String? creadoAt;
  final String? fotoPerfilUrl;
  final Map<String, dynamic> datos;

  bool get leida => leidaAt != null;
  bool get dePersona =>
      fotoPerfilUrl != null && fotoPerfilUrl!.isNotEmpty ||
      tipo == 'nuevo_mensaje' ||
      tipo == 'solicitud_amistad' ||
      tipo == 'solicitud_aceptada' ||
      tipo == 'invitacion_sala' ||
      usuarioId != null;

  String get nombreAvatar {
    if (tipo == 'nuevo_mensaje' && titulo.isNotEmpty) {
      return titulo;
    }
    if (cuerpo != null && cuerpo!.trim().isNotEmpty) {
      return cuerpo!.trim();
    }
    return titulo;
  }
  bool get esAmistad =>
      tipo == 'solicitud_amistad' || tipo == 'solicitud_aceptada';

  int? get usuarioId => asInt(datos['usuario_id']);
  int? get amistadId => asInt(datos['amistad_id']);
  int? get conversacionId => asInt(datos['conversacion_id']);
  int? get salaId => asInt(datos['sala_id']);
  String? get juego {
    final valor = asString(datos['juego']);
    if (valor == 'crazycat' || valor == 'relampago' || valor == 'dibujo') {
      return valor;
    }
    return null;
  }

  String get ruta {
    if (tipo == 'solicitud_amistad') {
      return '/amigos';
    }
    if (tipo == 'solicitud_aceptada') {
      final id = usuarioId;
      return id == null ? '/amigos' : '/usuario/$id';
    }
    if (tipo == 'invitacion_sala') {
      final juego = this.juego;
      final sala = salaId;
      if (juego != null && sala != null) {
        return '/juegos/$juego/$sala';
      }
    }
    final chat = conversacionId;
    if (chat != null) {
      return '/chat/$chat';
    }
    return '/notificaciones';
  }

  NotificacionApp copyWith({String? leidaAt}) {
    return NotificacionApp(
      id: id,
      titulo: titulo,
      tipo: tipo,
      cuerpo: cuerpo,
      leidaAt: leidaAt ?? this.leidaAt,
      creadoAt: creadoAt,
      fotoPerfilUrl: fotoPerfilUrl,
      datos: datos,
    );
  }

  factory NotificacionApp.fromJson(Map<String, dynamic> json) {
    return NotificacionApp(
      id: asInt(json['id']) ?? 0,
      titulo: asString(json['titulo']) ?? '',
      tipo: asString(json['tipo']),
      cuerpo: asString(json['cuerpo']),
      leidaAt: asString(json['leida_at']),
      creadoAt: asString(json['creado_at']),
      fotoPerfilUrl: asString(json['foto_perfil_url']),
      datos: datosNotificacion(json['datos']),
    );
  }
}
