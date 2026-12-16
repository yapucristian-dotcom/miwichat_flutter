import 'package:miwichat_flutter/core/models/models.dart';

class ParticipanteRelampago {
  const ParticipanteRelampago({
    required this.usuarioId,
    required this.nombreUsuario,
    this.fotoPerfilUrl,
    this.esAnfitrion = false,
    this.insignia = 'novato',
  });

  final int usuarioId;
  final String nombreUsuario;
  final String? fotoPerfilUrl;
  final bool esAnfitrion;
  final String insignia;

  factory ParticipanteRelampago.fromJson(Map<String, dynamic> json) {
    return ParticipanteRelampago(
      usuarioId: asInt(json['usuario_id']) ?? 0,
      nombreUsuario: asString(json['nombre_usuario']) ?? 'Jugador',
      fotoPerfilUrl: asString(json['foto_perfil_url']),
      esAnfitrion: asBool(json['es_anfitrion']) ?? false,
      insignia: asString(json['insignia']) ?? 'novato',
    );
  }
}

class SalaRelampago {
  const SalaRelampago({
    required this.id,
    required this.nombre,
    required this.estado,
    required this.modo,
    required this.anfitrionId,
    required this.jugadores,
    required this.cupos,
    required this.participantes,
    this.idioma,
    this.pais,
    this.soyAnfitrion = false,
    this.estoyDentro = false,
  });

  final int id;
  final String nombre;
  final String estado;
  final String modo;
  final CatalogoItem? idioma;
  final CatalogoItem? pais;
  final int anfitrionId;
  final int jugadores;
  final int cupos;
  final bool soyAnfitrion;
  final bool estoyDentro;
  final List<ParticipanteRelampago> participantes;

  bool get esperando => estado == 'esperando';
  bool get enJuego => estado == 'en_juego';
  bool get terminada => estado == 'terminada';

  String get etiquetaModo {
    switch (modo) {
      case 'idioma':
        return idioma?.nombre ?? 'Por idioma';
      case 'pais':
        final bandera = pais?.emoji;
        final nombre = pais?.nombre ?? 'Por país';
        return (bandera == null || bandera.isEmpty) ? nombre : '$bandera $nombre';
      default:
        return 'General';
    }
  }

  SalaRelampago copiar({String? estado}) {
    return SalaRelampago(
      id: id,
      nombre: nombre,
      estado: estado ?? this.estado,
      modo: modo,
      idioma: idioma,
      pais: pais,
      anfitrionId: anfitrionId,
      jugadores: jugadores,
      cupos: cupos,
      soyAnfitrion: soyAnfitrion,
      estoyDentro: estoyDentro,
      participantes: participantes,
    );
  }

  factory SalaRelampago.fromJson(Map<String, dynamic> json, {int? yoId}) {
    final participantes = asList(json['participantes'])
        .whereType<Map>()
        .map((item) => ParticipanteRelampago.fromJson(asMap(item)))
        .toList();
    final anfitrionId = asInt(json['anfitrion_id']) ?? 0;
    final idioma = json['idioma'];
    final pais = json['pais'];
    final estoy = yoId != null
        ? participantes.any((item) => item.usuarioId == yoId)
        : asBool(json['estoy_dentro']) ?? false;

    return SalaRelampago(
      id: asInt(json['id']) ?? 0,
      nombre: asString(json['nombre']) ?? 'Sala',
      estado: asString(json['estado']) ?? 'esperando',
      modo: asString(json['modo']) ?? 'general',
      idioma: idioma is Map ? CatalogoItem.fromJson(asMap(idioma)) : null,
      pais: pais is Map ? CatalogoItem.fromJson(asMap(pais)) : null,
      anfitrionId: anfitrionId,
      jugadores: asInt(json['jugadores']) ?? participantes.length,
      cupos: asInt(json['cupos']) ?? 8,
      soyAnfitrion: yoId != null
          ? anfitrionId == yoId
          : asBool(json['soy_anfitrion']) ?? false,
      estoyDentro: estoy,
      participantes: participantes,
    );
  }
}

class PuntoRelampago {
  const PuntoRelampago({
    required this.usuarioId,
    required this.nombreUsuario,
    required this.puntos,
    this.fotoPerfilUrl,
    this.respondio = false,
  });

  final int usuarioId;
  final String nombreUsuario;
  final int puntos;
  final String? fotoPerfilUrl;
  final bool respondio;

  factory PuntoRelampago.fromJson(Map<String, dynamic> json) {
    return PuntoRelampago(
      usuarioId: asInt(json['usuario_id']) ?? 0,
      nombreUsuario: asString(json['nombre_usuario']) ?? 'Jugador',
      puntos: asInt(json['puntos']) ?? 0,
      fotoPerfilUrl: asString(json['foto_perfil_url']),
      respondio: asBool(json['respondio']) ?? false,
    );
  }
}

class PartidaRelampago {
  const PartidaRelampago({
    required this.fase,
    required this.ronda,
    required this.total,
    required this.enunciado,
    required this.opciones,
    required this.puntos,
    required this.ganadores,
    this.correcta,
    this.cierraAt,
    this.revelaHasta,
    this.ganadorRondaId,
    this.miRespuesta,
    this.miAcierto,
  });

  final String fase;
  final int ronda;
  final int total;
  final String enunciado;
  final List<String> opciones;
  final int? correcta;
  final DateTime? cierraAt;
  final DateTime? revelaHasta;
  final int? ganadorRondaId;
  final List<PuntoRelampago> puntos;
  final int? miRespuesta;
  final bool? miAcierto;
  final List<int> ganadores;

  bool get esPregunta => fase == 'pregunta';
  bool get esResultado => fase == 'resultado';
  bool get esFin => fase == 'fin';

  PartidaRelampago copiar({int? miRespuesta, bool? miAcierto}) {
    return PartidaRelampago(
      fase: fase,
      ronda: ronda,
      total: total,
      enunciado: enunciado,
      opciones: opciones,
      correcta: correcta,
      cierraAt: cierraAt,
      revelaHasta: revelaHasta,
      ganadorRondaId: ganadorRondaId,
      puntos: puntos,
      miRespuesta: miRespuesta ?? this.miRespuesta,
      miAcierto: miAcierto ?? this.miAcierto,
      ganadores: ganadores,
    );
  }

  factory PartidaRelampago.fromJson(Map<String, dynamic> json) {
    return PartidaRelampago(
      fase: asString(json['fase']) ?? 'pregunta',
      ronda: asInt(json['ronda']) ?? 1,
      total: asInt(json['total']) ?? 10,
      enunciado: asString(json['enunciado']) ?? '',
      opciones: asList(json['opciones']).map((item) => '$item').toList(),
      correcta: asInt(json['correcta']),
      cierraAt: DateTime.tryParse(asString(json['cierra_at']) ?? ''),
      revelaHasta: DateTime.tryParse(asString(json['revela_hasta']) ?? ''),
      ganadorRondaId: asInt(json['ganador_ronda_id']),
      puntos: asList(json['puntos'])
          .whereType<Map>()
          .map((item) => PuntoRelampago.fromJson(asMap(item)))
          .toList(),
      miRespuesta: asInt(json['mi_respuesta']),
      miAcierto: asBool(json['mi_acierto']),
      ganadores: asList(json['ganadores'])
          .map((item) => asInt(item))
          .whereType<int>()
          .toList(),
    );
  }
}

class ChatRelampago {
  const ChatRelampago({
    required this.id,
    required this.usuarioId,
    required this.nombreUsuario,
    required this.tipo,
    this.texto,
    this.url,
    this.duracion,
    this.cid,
  });

  final int id;
  final int usuarioId;
  final String nombreUsuario;
  final String tipo;
  final String? texto;
  final String? url;
  final int? duracion;
  final String? cid;

  bool get esAudio => tipo == 'say_audio';

  factory ChatRelampago.fromJson(Map<String, dynamic> json) {
    return ChatRelampago(
      id: asInt(json['id']) ?? 0,
      usuarioId: asInt(json['usuario_id']) ?? 0,
      nombreUsuario: asString(json['nombre_usuario']) ?? 'Jugador',
      tipo: asString(json['tipo']) ?? 'say',
      texto: asString(json['texto']),
      url: asString(json['url']),
      duracion: asInt(json['duracion']),
      cid: asString(json['cid']),
    );
  }
}
