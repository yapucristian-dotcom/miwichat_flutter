import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:provider/provider.dart';

const quienOpcionesAjustes = [
  ('todos', 'Todos'),
  ('solo_amigos', 'Solo amigos'),
  ('conversacion_existente', 'Conversación existente'),
  ('nadie', 'Nadie'),
];

class AjustesPage extends StatefulWidget {
  const AjustesPage({super.key});

  @override
  State<AjustesPage> createState() => _AjustesPageState();
}

class _AjustesPageState extends State<AjustesPage> {
  Preferencias? _prefs;
  List<Bloqueo> _bloqueos = [];
  String? _error;
  bool _cargando = true;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    final api = context.read<SessionController>().api;
    try {
      final prefs = await api.preferencias();
      final bloqueos = await api.bloqueos();
      if (!mounted) {
        return;
      }
      setState(() {
        _prefs = prefs;
        _bloqueos = bloqueos;
        _cargando = false;
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.detalle;
        _cargando = false;
      });
    }
  }

  Future<void> _guardar(Preferencias prefs) async {
    setState(() {
      _prefs = prefs;
      _guardando = true;
    });
    try {
      final guardadas = await context
          .read<SessionController>()
          .api
          .actualizarPreferencias(prefs.toJson());
      if (!mounted) {
        return;
      }
      setState(() => _prefs = guardadas);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    } finally {
      if (mounted) {
        setState(() => _guardando = false);
      }
    }
  }

  Future<void> _cambiarNacimiento(SessionController sesion) async {
    final ahora = DateTime.now();
    final actual = leerFechaNacimiento(sesion.usuario?.perfil.fechaNacimiento);
    final primera = DateTime(1900, 1, 2);
    final limite = DateTime(ahora.year - 18, ahora.month, ahora.day);
    final inicio =
        actual == null || actual.isBefore(primera) || actual.isAfter(limite)
        ? DateTime(ahora.year - 20, ahora.month, ahora.day)
        : actual;
    final fecha = await showDatePicker(
      context: context,
      helpText: 'Fecha de nacimiento',
      firstDate: primera,
      lastDate: limite,
      initialDate: inicio,
    );
    if (fecha == null || !mounted) return;
    final texto =
        '${fecha.year.toString().padLeft(4, '0')}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}';
    if (texto == actual?.toIso8601String().split('T').first) return;
    setState(() => _guardando = true);
    try {
      await sesion.api.actualizarPerfil({'fecha_nacimiento': texto});
      await sesion.refrescarUsuario();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Fecha de nacimiento actualizada.')),
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _desbloquear(Bloqueo bloqueo) async {
    try {
      await context.read<SessionController>().api.desbloquear(
        bloqueo.usuario.id,
      );
      await _cargar();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _cerrarSesion(SessionController sesion) async {
    await sesion.cerrarSesion();
    if (mounted) {
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final sesion = context.watch<SessionController>();
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Ajustes')),
      body: _cuerpo(sesion),
    );
  }

  Widget _cuerpo(SessionController sesion) {
    if (_cargando) {
      return const EstadoCarga(mensaje: 'Cargando ajustes...');
    }
    if (_error != null || _prefs == null) {
      return EstadoError(
        mensaje: _error ?? 'No se pudieron cargar',
        onReintentar: _cargar,
      );
    }
    return CuerpoAjustes(
      prefs: _prefs!,
      bloqueos: _bloqueos,
      nacimiento: sesion.usuario?.perfil.fechaNacimiento,
      guardando: _guardando,
      onNacimiento: () => _cambiarNacimiento(sesion),
      onGuardar: _guardar,
      onDesbloquear: _desbloquear,
      onAmigos: () => context.push('/amigos'),
      onNotificaciones: () => context.push('/notificaciones'),
      onCerrarSesion: () => _cerrarSesion(sesion),
    );
  }
}

class CuerpoAjustes extends StatelessWidget {
  const CuerpoAjustes({
    super.key,
    required this.prefs,
    required this.bloqueos,
    required this.nacimiento,
    required this.guardando,
    required this.onNacimiento,
    required this.onGuardar,
    required this.onDesbloquear,
    required this.onAmigos,
    required this.onNotificaciones,
    required this.onCerrarSesion,
  });

  final Preferencias prefs;
  final List<Bloqueo> bloqueos;
  final String? nacimiento;
  final bool guardando;
  final VoidCallback onNacimiento;
  final ValueChanged<Preferencias> onGuardar;
  final ValueChanged<Bloqueo> onDesbloquear;
  final VoidCallback onAmigos;
  final VoidCallback onNotificaciones;
  final VoidCallback onCerrarSesion;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Espacio.base,
        Espacio.sm,
        Espacio.base,
        Espacio.lg,
      ),
      children: [
        const _TituloGrupo('Cuenta'),
        Cristal(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.cake_outlined),
            title: const Text('Fecha de nacimiento'),
            subtitle: Text(textoNacimiento(nacimiento)),
            trailing: const Icon(Icons.edit_outlined),
            onTap: guardando ? null : onNacimiento,
          ),
        ),
        const SizedBox(height: Espacio.lg),
        const _TituloGrupo('Visibilidad'),
        Cristal(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('Mostrarme en Descubrir'),
                value: prefs.mostrarEnDescubrimiento,
                onChanged: (value) =>
                    onGuardar(prefs.copyWith(mostrarEnDescubrimiento: value)),
              ),
              SwitchListTile(
                title: const Text('Mostrarme en el mapa'),
                value: prefs.mostrarEnMapa,
                onChanged: (value) =>
                    onGuardar(prefs.copyWith(mostrarEnMapa: value)),
              ),
              SwitchListTile(
                title: const Text('Mostrar que estoy en línea'),
                value: prefs.mostrarEstadoOnline,
                onChanged: (value) =>
                    onGuardar(prefs.copyWith(mostrarEstadoOnline: value)),
              ),
              SwitchListTile(
                title: const Text('Mostrar último visto'),
                value: prefs.mostrarUltimoVisto,
                onChanged: (value) =>
                    onGuardar(prefs.copyWith(mostrarUltimoVisto: value)),
              ),
            ],
          ),
        ),
        const SizedBox(height: Espacio.lg),
        const _TituloGrupo('Privacidad multimedia'),
        Cristal(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('Permitir imágenes'),
                value: prefs.permitirImagenes,
                onChanged: (value) =>
                    onGuardar(prefs.copyWith(permitirImagenes: value)),
              ),
              SwitchListTile(
                title: const Text('Permitir vídeos'),
                value: prefs.permitirVideos,
                onChanged: (value) =>
                    onGuardar(prefs.copyWith(permitirVideos: value)),
              ),
              SwitchListTile(
                title: const Text('Permitir audios'),
                value: prefs.permitirAudios,
                onChanged: (value) =>
                    onGuardar(prefs.copyWith(permitirAudios: value)),
              ),
              SwitchListTile(
                title: const Text('Permitir archivos'),
                value: prefs.permitirArchivos,
                onChanged: (value) =>
                    onGuardar(prefs.copyWith(permitirArchivos: value)),
              ),
              _QuienPuede(
                titulo: 'Quién puede enviarme imágenes',
                valor: prefs.quienPuedeEnviarImagenes,
                onChanged: (value) =>
                    onGuardar(prefs.copyWith(quienPuedeEnviarImagenes: value)),
              ),
              _QuienPuede(
                titulo: 'Quién puede enviarme vídeos',
                valor: prefs.quienPuedeEnviarVideos,
                onChanged: (value) =>
                    onGuardar(prefs.copyWith(quienPuedeEnviarVideos: value)),
              ),
            ],
          ),
        ),
        if (guardando)
          const Padding(
            padding: EdgeInsets.only(top: Espacio.md),
            child: LinearProgressIndicator(),
          ),
        const SizedBox(height: Espacio.lg),
        const _TituloGrupo('Usuarios bloqueados'),
        if (bloqueos.isEmpty)
          const Cristal(
            child: Text('Nadie bloqueado.'),
          )
        else
          for (final bloqueo in bloqueos) ...[
            Cristal(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: UserAvatar(usuario: bloqueo.usuario, radio: 18),
                title: Text(bloqueo.usuario.nombreVisible),
                trailing: TextButton(
                  onPressed: () => onDesbloquear(bloqueo),
                  child: const Text('Desbloquear'),
                ),
              ),
            ),
            const SizedBox(height: Espacio.sm),
          ],
        const SizedBox(height: Espacio.lg),
        const _TituloGrupo('Avisos y amigos'),
        Cristal(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                title: const Text('Amigos'),
                leading: const Icon(Icons.people_outline),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: onAmigos,
              ),
              ListTile(
                title: const Text('Notificaciones'),
                leading: const Icon(Icons.notifications_outlined),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: onNotificaciones,
              ),
            ],
          ),
        ),
        const SizedBox(height: Espacio.lg),
        Cristal(
          padding: EdgeInsets.zero,
          child: ListTile(
            title: Text(
              'Cerrar sesión',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(color: Aero.error),
            ),
            leading: const Icon(Icons.logout, color: Aero.error),
            onTap: onCerrarSesion,
          ),
        ),
      ],
    );
  }
}

class _TituloGrupo extends StatelessWidget {
  const _TituloGrupo(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Espacio.sm),
      child: Text(texto, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

class _QuienPuede extends StatelessWidget {
  const _QuienPuede({
    required this.titulo,
    required this.valor,
    required this.onChanged,
  });

  final String titulo;
  final String valor;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final actual = quienOpcionesAjustes.any((opcion) => opcion.$1 == valor)
        ? valor
        : quienOpcionesAjustes.first.$1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Espacio.base,
        Espacio.sm,
        Espacio.base,
        Espacio.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(titulo, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: Espacio.sm),
          DropdownButton<String>(
            value: actual,
            isExpanded: true,
            items: [
              for (final opcion in quienOpcionesAjustes)
                DropdownMenuItem(value: opcion.$1, child: Text(opcion.$2)),
            ],
            onChanged: (nuevo) {
              if (nuevo != null) {
                onChanged(nuevo);
              }
            },
          ),
        ],
      ),
    );
  }
}

String textoNacimiento(String? texto) {
  final fecha = leerFechaNacimiento(texto);
  if (fecha == null) {
    return 'Sin fecha. Toca para indicarla. Hay que tener 18 años.';
  }
  final dia =
      '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';
  return '$dia · ${edadNacimiento(fecha)} años';
}

DateTime? leerFechaNacimiento(String? texto) {
  if (texto == null || texto.isEmpty) return null;
  return DateTime.tryParse(texto.split('T').first);
}

int edadNacimiento(DateTime nacimiento) {
  final ahora = DateTime.now();
  var edad = ahora.year - nacimiento.year;
  final yaCumplio =
      ahora.month > nacimiento.month ||
      (ahora.month == nacimiento.month && ahora.day >= nacimiento.day);
  if (!yaCumplio) edad--;
  return edad;
}
