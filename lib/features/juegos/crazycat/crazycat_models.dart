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
    this.mobile = 'ovillotanque',
    this.coraza = false,
    this.listo = false,
    this.dano = 0,
    this.disparos = 0,
    this.aciertos = 0,
    this.oro = 0,
    this.xp = 0,
  });

  final int usuarioId;
  final String nombreUsuario;
  final int equipo;
  final int slot;
  final String? fotoPerfilUrl;
  final bool esAnfitrion;
  final String insignia;
  final String mobile;
  final bool coraza;
  final bool listo;
  final int dano;
  final int disparos;
  final int aciertos;
  final int oro;
  final int xp;

  factory ParticipanteCrazycat.fromJson(Map<String, dynamic> json) {
    return ParticipanteCrazycat(
      usuarioId: asInt(json['usuario_id']) ?? 0,
      nombreUsuario: asString(json['nombre_usuario']) ?? 'Jugador',
      equipo: asInt(json['equipo']) ?? 0,
      slot: asInt(json['slot']) ?? 0,
      fotoPerfilUrl: asString(json['foto_perfil_url']),
      esAnfitrion: asBool(json['es_anfitrion']) ?? false,
      insignia: asString(json['insignia']) ?? 'novato',
      mobile: asString(json['mobile']) ?? 'ovillotanque',
      coraza: asBool(json['coraza']) ?? false,
      listo: asBool(json['listo']) ?? false,
      dano: asInt(json['dano']) ?? 0,
      disparos: asInt(json['disparos']) ?? 0,
      aciertos: asInt(json['aciertos']) ?? 0,
      oro: asInt(json['oro']) ?? 0,
      xp: asInt(json['xp']) ?? 0,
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
    this.mapa = 'crazy',
    this.segundosTurno = 50,
    this.versionReglas = 1,
    this.ssSiempre = false,
    this.modo = '4v4',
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
  final String mapa;
  final int segundosTurno;
  final int versionReglas;
  final bool ssSiempre;
  final String modo;

  int get cuposPorEquipo => switch (modo) {
        '1v1' => 1,
        '2v2' => 2,
        '3v3' => 3,
        _ => 4,
      };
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
      mapa: mapa,
      segundosTurno: segundosTurno,
      versionReglas: versionReglas,
      ssSiempre: ssSiempre,
      modo: modo,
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
      mapa: asString(json['mapa']) ?? 'crazy',
      segundosTurno: asInt(json['segundos_turno']) ?? 50,
      versionReglas: asInt(json['version_reglas']) ?? 1,
      ssSiempre: asBool(json['ss_siempre']) ?? false,
      modo: asString(json['modo']) ?? '4v4',
      participantes: participantes,
    );
  }
}
