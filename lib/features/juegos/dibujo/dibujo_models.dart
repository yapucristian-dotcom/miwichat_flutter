import 'package:miwichat_flutter/core/models/models.dart';

class ParticipanteDibujo {
  const ParticipanteDibujo({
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

  factory ParticipanteDibujo.fromJson(Map<String, dynamic> json) {
    return ParticipanteDibujo(
      usuarioId: asInt(json['usuario_id']) ?? 0,
      nombreUsuario: asString(json['nombre_usuario']) ?? 'Jugador',
      fotoPerfilUrl: asString(json['foto_perfil_url']),
      esAnfitrion: asBool(json['es_anfitrion']) ?? false,
      insignia: asString(json['insignia']) ?? 'novato',
    );
  }
}

class SalaDibujo {
  const SalaDibujo({
    required this.id,
    required this.nombre,
    required this.estado,
    required this.rondas,
    required this.anfitrionId,
    required this.jugadores,
    required this.cupos,
    required this.participantes,
    this.soyAnfitrion = false,
    this.estoyDentro = false,
  });

  final int id;
  final String nombre;
  final String estado;
  final int rondas;
  final int anfitrionId;
  final int jugadores;
  final int cupos;
  final bool soyAnfitrion;
  final bool estoyDentro;
  final List<ParticipanteDibujo> participantes;

  bool get esperando => estado == 'esperando';
  bool get enJuego => estado == 'en_juego';
  bool get terminada => estado == 'terminada';

  String get etiquetaRondas => '$rondas rondas';

  SalaDibujo copiar({String? estado}) {
    return SalaDibujo(
      id: id,
      nombre: nombre,
      estado: estado ?? this.estado,
      rondas: rondas,
      anfitrionId: anfitrionId,
      jugadores: jugadores,
      cupos: cupos,
      soyAnfitrion: soyAnfitrion,
      estoyDentro: estoyDentro,
      participantes: participantes,
    );
  }

  factory SalaDibujo.fromJson(Map<String, dynamic> json, {int? yoId}) {
    final participantes = asList(json['participantes'])
        .whereType<Map>()
        .map((item) => ParticipanteDibujo.fromJson(asMap(item)))
        .toList();
    final anfitrionId = asInt(json['anfitrion_id']) ?? 0;
    final estoy = yoId != null
        ? participantes.any((item) => item.usuarioId == yoId)
        : asBool(json['estoy_dentro']) ?? false;

    return SalaDibujo(
      id: asInt(json['id']) ?? 0,
      nombre: asString(json['nombre']) ?? 'Sala',
      estado: asString(json['estado']) ?? 'esperando',
      rondas: asInt(json['rondas']) ?? 6,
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

class PuntoDibujo {
  const PuntoDibujo({
    required this.usuarioId,
    required this.nombreUsuario,
    required this.puntos,
    this.fotoPerfilUrl,
    this.dibuja = false,
  });

  final int usuarioId;
  final String nombreUsuario;
  final int puntos;
  final String? fotoPerfilUrl;
  final bool dibuja;

  factory PuntoDibujo.fromJson(Map<String, dynamic> json) {
    return PuntoDibujo(
      usuarioId: asInt(json['usuario_id']) ?? 0,
      nombreUsuario: asString(json['nombre_usuario']) ?? 'Jugador',
      puntos: asInt(json['puntos']) ?? 0,
      fotoPerfilUrl: asString(json['foto_perfil_url']),
      dibuja: asBool(json['dibuja']) ?? false,
    );
  }
}

class TrazoDibujo {
  const TrazoDibujo({
    required this.id,
    required this.color,
    required this.grosor,
    required this.puntos,
    this.cid,
  });

  /// Positivo: confirmado por el servidor. Negativo: provisional, pintado
  /// antes de que el servidor lo confirme (el valor es -milisegundos de
  /// cuando se creo, para poder descartar los que nunca se confirman).
  final int id;
  final String color;
  final int grosor;
  final List<({double x, double y})> puntos;

  /// Identificador que le puso el cliente que lo dibujo. Une el trazo
  /// provisional (por `client-trazo` o local) con el confirmado.
  final String? cid;

  bool get provisional => id <= 0;

  factory TrazoDibujo.fromJson(Map<String, dynamic> json) {
    return TrazoDibujo(
      id: asInt(json['id']) ?? 0,
      color: asString(json['color']) ?? '#1A1A1A',
      grosor: asInt(json['grosor']) ?? 4,
      puntos: asList(json['puntos']).whereType<Map>().map((item) {
        final mapa = asMap(item);
        return (x: asDouble(mapa['x']) ?? 0, y: asDouble(mapa['y']) ?? 0);
      }).toList(),
      cid: asString(json['cid']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'color': color,
        'grosor': grosor,
        'puntos': [
          for (final punto in puntos) {'x': punto.x, 'y': punto.y},
        ],
        'cid': ?cid,
      };
}

class PartidaDibujo {
  const PartidaDibujo({
    required this.fase,
    required this.ronda,
    required this.total,
    required this.dibujanteId,
    required this.soyDibujante,
    required this.pista,
    required this.puntos,
    required this.ganadores,
    this.dibujanteNombre,
    this.palabra,
    this.acertadorId,
    this.acertadorNombre,
    this.cierraAt,
    this.revelaHasta,
  });

  final String fase;
  final int ronda;
  final int total;
  final int dibujanteId;
  final String? dibujanteNombre;
  final bool soyDibujante;
  final String? palabra;
  final String pista;
  final int? acertadorId;
  final String? acertadorNombre;
  final DateTime? cierraAt;
  final DateTime? revelaHasta;
  final List<PuntoDibujo> puntos;
  final List<int> ganadores;

  bool get esDibujo => fase == 'dibujo';
  bool get esResultado => fase == 'resultado';
  bool get esFin => fase == 'fin';

  PartidaDibujo copiar({String? palabra, bool? soyDibujante}) {
    return PartidaDibujo(
      fase: fase,
      ronda: ronda,
      total: total,
      dibujanteId: dibujanteId,
      dibujanteNombre: dibujanteNombre,
      soyDibujante: soyDibujante ?? this.soyDibujante,
      palabra: palabra ?? this.palabra,
      pista: pista,
      acertadorId: acertadorId,
      acertadorNombre: acertadorNombre,
      cierraAt: cierraAt,
      revelaHasta: revelaHasta,
      puntos: puntos,
      ganadores: ganadores,
    );
  }

  factory PartidaDibujo.fromJson(Map<String, dynamic> json) {
    return PartidaDibujo(
      fase: asString(json['fase']) ?? 'dibujo',
      ronda: asInt(json['ronda']) ?? 1,
      total: asInt(json['total']) ?? 6,
      dibujanteId: asInt(json['dibujante_id']) ?? 0,
      dibujanteNombre: asString(json['dibujante_nombre']),
      soyDibujante: asBool(json['soy_dibujante']) ?? false,
      palabra: asString(json['palabra']),
      pista: asString(json['pista']) ?? '',
      acertadorId: asInt(json['acertador_id']),
      acertadorNombre: asString(json['acertador_nombre']),
      cierraAt: DateTime.tryParse(asString(json['cierra_at']) ?? ''),
      revelaHasta: DateTime.tryParse(asString(json['revela_hasta']) ?? ''),
      puntos: asList(json['puntos'])
          .whereType<Map>()
          .map((item) => PuntoDibujo.fromJson(asMap(item)))
          .toList(),
      ganadores: asList(json['ganadores'])
          .map((item) => asInt(item))
          .whereType<int>()
          .toList(),
    );
  }
}

class ChatDibujo {
  const ChatDibujo({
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

  factory ChatDibujo.fromJson(Map<String, dynamic> json) {
    return ChatDibujo(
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
