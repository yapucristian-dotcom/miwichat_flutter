import 'package:miwichat_flutter/core/models/models.dart';

class ParticipanteCrazycat {
  const ParticipanteCrazycat({
    required this.usuarioId,
    required this.nombreUsuario,
    required this.equipo,
    required this.slot,
    this.fotoPerfilUrl,
    this.esAnfitrion = false,
    this.insignia = 'novato',
  });

  final int usuarioId;
  final String nombreUsuario;
  final int equipo;
  final int slot;
  final String? fotoPerfilUrl;
  final bool esAnfitrion;
  final String insignia;

  factory ParticipanteCrazycat.fromJson(Map<String, dynamic> json) {
    return ParticipanteCrazycat(
      usuarioId: asInt(json['usuario_id']) ?? 0,
      nombreUsuario: asString(json['nombre_usuario']) ?? 'Jugador',
      equipo: asInt(json['equipo']) ?? 0,
      slot: asInt(json['slot']) ?? 0,
      fotoPerfilUrl: asString(json['foto_perfil_url']),
      esAnfitrion: asBool(json['es_anfitrion']) ?? false,
      insignia: asString(json['insignia']) ?? 'novato',
    );
  }
}

class SalaCrazycat {
  const SalaCrazycat({
    required this.id,
    required this.nombre,
    required this.estado,
    required this.anfitrionId,
    required this.jugadores,
    required this.cupos,
    required this.participantes,
    this.semilla,
    this.soyAnfitrion = false,
    this.miSlot,
    this.miEquipo,
  });

  final int id;
  final String nombre;
  final String estado;
  final int anfitrionId;
  final int jugadores;
  final int cupos;
  final int? semilla;
  final bool soyAnfitrion;
  final int? miSlot;
  final int? miEquipo;
  final List<ParticipanteCrazycat> participantes;

  bool get esperando => estado == 'esperando';
  bool get enJuego => estado == 'en_juego';
  bool get terminada => estado == 'terminada';

  bool get hayAmbosEquipos {
    var azul = false;
    var rosa = false;
    for (final item in participantes) {
      if (item.equipo == 0) {
        azul = true;
      } else {
        rosa = true;
      }
      if (azul && rosa) {
        return true;
      }
    }
    return false;
  }

  List<ParticipanteCrazycat> delEquipo(int equipo) =>
      participantes.where((item) => item.equipo == equipo).toList();

  SalaCrazycat copiar({String? estado}) {
    return SalaCrazycat(
      id: id,
      nombre: nombre,
      estado: estado ?? this.estado,
      anfitrionId: anfitrionId,
      jugadores: jugadores,
      cupos: cupos,
      semilla: semilla,
      soyAnfitrion: soyAnfitrion,
      miSlot: miSlot,
      miEquipo: miEquipo,
      participantes: participantes,
    );
  }

  factory SalaCrazycat.fromJson(Map<String, dynamic> json, {int? yoId}) {
    final participantes = asList(json['participantes'])
        .whereType<Map>()
        .map((item) => ParticipanteCrazycat.fromJson(asMap(item)))
        .toList();
    final anfitrionId = asInt(json['anfitrion_id']) ?? 0;
    ParticipanteCrazycat? mio;
    if (yoId != null) {
      for (final item in participantes) {
        if (item.usuarioId == yoId) {
          mio = item;
          break;
        }
      }
    }

    return SalaCrazycat(
      id: asInt(json['id']) ?? 0,
      nombre: asString(json['nombre']) ?? 'Sala',
      estado: asString(json['estado']) ?? 'esperando',
      anfitrionId: anfitrionId,
      jugadores: asInt(json['jugadores']) ?? participantes.length,
      cupos: asInt(json['cupos']) ?? 8,
      semilla: asInt(json['semilla']),
      soyAnfitrion: yoId != null
          ? anfitrionId == yoId
          : asBool(json['soy_anfitrion']) ?? false,
      miSlot: yoId != null ? mio?.slot : asInt(json['mi_slot']),
      miEquipo: yoId != null ? mio?.equipo : asInt(json['mi_equipo']),
      participantes: participantes,
    );
  }
}
