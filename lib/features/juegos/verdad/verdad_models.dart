import 'package:miwichat_flutter/core/models/models.dart';

class ParticipanteVerdad {
  const ParticipanteVerdad({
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

  factory ParticipanteVerdad.fromJson(Map<String, dynamic> json) {
    return ParticipanteVerdad(
      usuarioId: asInt(json['usuario_id']) ?? 0,
      nombreUsuario: asString(json['nombre_usuario']) ?? 'Jugador',
      fotoPerfilUrl: asString(json['foto_perfil_url']),
      esAnfitrion: asBool(json['es_anfitrion']) ?? false,
      insignia: asString(json['insignia']) ?? 'novato',
    );
  }
}

class SalaVerdad {
  const SalaVerdad({
    required this.id,
    required this.nombre,
    required this.estado,
    required this.rondas,
    required this.anfitrionId,
    required this.jugadores,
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
  final List<ParticipanteVerdad> participantes;
  final bool soyAnfitrion;
  final bool estoyDentro;

  bool get esperando => estado == 'esperando';
  bool get enJuego => estado == 'en_juego';
  bool get terminada => estado == 'terminada';

  factory SalaVerdad.fromJson(Map<String, dynamic> json, {int? yoId}) {
    final participantes = asList(json['participantes'])
        .whereType<Map>()
        .map((item) => ParticipanteVerdad.fromJson(asMap(item)))
        .toList();
    final anfitrionId = asInt(json['anfitrion_id']) ?? 0;
    final estoy = yoId != null
        ? participantes.any((item) => item.usuarioId == yoId)
        : asBool(json['estoy_dentro']) ?? false;
    return SalaVerdad(
      id: asInt(json['id']) ?? 0,
      nombre: asString(json['nombre']) ?? 'Sala',
      estado: asString(json['estado']) ?? 'esperando',
      rondas: asInt(json['rondas']) ?? 1,
      anfitrionId: anfitrionId,
      jugadores: asInt(json['jugadores']) ?? participantes.length,
      participantes: participantes,
      soyAnfitrion: yoId != null ? anfitrionId == yoId : asBool(json['soy_anfitrion']) ?? false,
      estoyDentro: estoy,
    );
  }
}

class CartaVerdad {
  const CartaVerdad({
    required this.id,
    required this.usuarioId,
    required this.nombreUsuario,
    required this.modalidad,
    required this.estado,
    this.textoCarta,
    this.tipoRespuesta,
    this.respuesta,
    this.url,
    this.mime,
  });

  final int id;
  final int usuarioId;
  final String nombreUsuario;
  final String modalidad;
  final String estado;
  final String? textoCarta;
  final String? tipoRespuesta;
  final String? respuesta;
  final String? url;
  final String? mime;

  bool get esReto => modalidad == 'reto';
  bool get esFoto => tipoRespuesta == 'foto';
  bool get esVideo => tipoRespuesta == 'video';
  bool get esAudio => tipoRespuesta == 'audio';

  factory CartaVerdad.fromJson(Map<String, dynamic> json) {
    return CartaVerdad(
      id: asInt(json['id']) ?? 0,
      usuarioId: asInt(json['usuario_id']) ?? 0,
      nombreUsuario: asString(json['nombre_usuario']) ?? 'Jugador',
      modalidad: asString(json['modalidad']) ?? 'verdad',
      estado: asString(json['estado']) ?? '',
      textoCarta: asString(json['texto_carta']),
      tipoRespuesta: asString(json['tipo_respuesta']),
      respuesta: asString(json['respuesta']),
      url: asString(json['url']),
      mime: asString(json['mime']),
    );
  }
}

class PartidaVerdad {
  const PartidaVerdad({
    required this.sala,
    required this.rondas,
    required this.vuelta,
    required this.categorias,
    required this.consentidos,
    required this.respuestas,
    this.fase,
    this.turnoUsuarioId,
    this.turnoNombre,
    this.venceAt,
    this.eroticaDisponible = false,
    this.pasesUsados = 0,
    this.pasesMaximos = 2,
    this.carta,
  });

  final SalaVerdad sala;
  final String? fase;
  final int? turnoUsuarioId;
  final String? turnoNombre;
  final DateTime? venceAt;
  final int vuelta;
  final int rondas;
  final List<String> categorias;
  final bool eroticaDisponible;
  final List<int> consentidos;
  final int pasesUsados;
  final int pasesMaximos;
  final CartaVerdad? carta;
  final List<CartaVerdad> respuestas;

  bool get esFin => fase == 'fin';

  factory PartidaVerdad.fromJson(Map<String, dynamic> json, {int? yoId}) {
    return PartidaVerdad(
      sala: SalaVerdad.fromJson(asMap(json['sala']), yoId: yoId),
      fase: asString(json['fase']),
      turnoUsuarioId: asInt(json['turno_usuario_id']),
      turnoNombre: asString(json['turno_nombre']),
      venceAt: DateTime.tryParse(asString(json['vence_at']) ?? '')?.toLocal(),
      vuelta: asInt(json['vuelta']) ?? 0,
      rondas: asInt(json['rondas']) ?? 1,
      categorias: asList(json['categorias']).map((item) => item.toString()).toList(),
      eroticaDisponible: asBool(json['erotica_disponible']) ?? false,
      consentidos: asList(json['consentidos']).map((item) => asInt(item) ?? 0).toList(),
      pasesUsados: asInt(json['pases_usados']) ?? 0,
      pasesMaximos: asInt(json['pases_maximos']) ?? 2,
      carta: json['carta'] is Map ? CartaVerdad.fromJson(asMap(json['carta'])) : null,
      respuestas: asList(json['respuestas'])
          .whereType<Map>()
          .map((item) => CartaVerdad.fromJson(asMap(item)))
          .toList(),
    );
  }
}
