import 'package:miwichat_flutter/core/models/models.dart';

class ParticipanteRabbit {
  const ParticipanteRabbit({
    required this.usuarioId,
    required this.nombreUsuario,
    required this.slot,
    this.fotoPerfilUrl,
    this.esAnfitrion = false,
    this.insignia = 'novato',
  });

  final int usuarioId;
  final String nombreUsuario;
  final int slot;
  final String? fotoPerfilUrl;
  final bool esAnfitrion;
  final String insignia;

  factory ParticipanteRabbit.fromJson(Map<String, dynamic> json) {
    return ParticipanteRabbit(
      usuarioId: asInt(json['usuario_id']) ?? 0,
      nombreUsuario: asString(json['nombre_usuario']) ?? 'Jugador',
      slot: asInt(json['slot']) ?? 0,
      fotoPerfilUrl: asString(json['foto_perfil_url']),
      esAnfitrion: asBool(json['es_anfitrion']) ?? false,
      insignia: asString(json['insignia']) ?? 'novato',
    );
  }
}

class SalaRabbit {
  const SalaRabbit({
    required this.id,
    required this.nombre,
    required this.estado,
    required this.modo,
    required this.anfitrionId,
    required this.jugadores,
    required this.cupos,
    required this.participantes,
    this.semilla,
    this.soyAnfitrion = false,
    this.estoyDentro = false,
  });

  final int id;
  final String nombre;
  final String estado;
  final String modo;
  final int? semilla;
  final int anfitrionId;
  final int jugadores;
  final int cupos;
  final bool soyAnfitrion;
  final bool estoyDentro;
  final List<ParticipanteRabbit> participantes;

  bool get esperando => estado == 'esperando';
  bool get enJuego => estado == 'en_juego';
  bool get terminada => estado == 'terminada';
  bool get competitivo => modo == 'competitivo';

  String get etiquetaModo => competitivo ? 'Competitivo' : 'Cooperativo';

  int slotDe(int? usuarioId) {
    if (usuarioId == null) {
      return 0;
    }
    for (final participante in participantes) {
      if (participante.usuarioId == usuarioId) {
        return participante.slot;
      }
    }
    return 0;
  }

  SalaRabbit copiar({String? estado}) {
    return SalaRabbit(
      id: id,
      nombre: nombre,
      estado: estado ?? this.estado,
      modo: modo,
      semilla: semilla,
      anfitrionId: anfitrionId,
      jugadores: jugadores,
      cupos: cupos,
      soyAnfitrion: soyAnfitrion,
      estoyDentro: estoyDentro,
      participantes: participantes,
    );
  }

  factory SalaRabbit.fromJson(Map<String, dynamic> json, {int? yoId}) {
    final participantes = asList(json['participantes'])
        .whereType<Map>()
        .map((item) => ParticipanteRabbit.fromJson(asMap(item)))
        .toList()
      ..sort((a, b) => a.slot.compareTo(b.slot));
    final anfitrionId = asInt(json['anfitrion_id']) ?? 0;
    final estoy = yoId != null
        ? participantes.any((item) => item.usuarioId == yoId)
        : asBool(json['estoy_dentro']) ?? false;

    return SalaRabbit(
      id: asInt(json['id']) ?? 0,
      nombre: asString(json['nombre']) ?? 'Sala',
      estado: asString(json['estado']) ?? 'esperando',
      modo: asString(json['modo']) ?? 'cooperativo',
      semilla: asInt(json['semilla']),
      anfitrionId: anfitrionId,
      jugadores: asInt(json['jugadores']) ?? participantes.length,
      cupos: asInt(json['cupos']) ?? 4,
      soyAnfitrion: yoId != null
          ? anfitrionId == yoId
          : asBool(json['soy_anfitrion']) ?? false,
      estoyDentro: estoy,
      participantes: participantes,
    );
  }
}
