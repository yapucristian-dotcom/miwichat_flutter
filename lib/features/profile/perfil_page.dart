import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_form.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/galeria_fotos.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:provider/provider.dart';

const _etiquetasNivel = {
  'basico': 'Básico',
  'intermedio': 'Intermedio',
  'avanzado': 'Avanzado',
  'nativo': 'Nativo',
};

class PerfilPage extends StatelessWidget {
  const PerfilPage({super.key});

  @override
  Widget build(BuildContext context) {
    final usuario = context.watch<SessionController>().usuario;
    if (usuario == null) {
      return const Scaffold(body: EstadoCarga());
    }
    final perfil = usuario.perfil;
    final ubicacion = [perfil.ciudad?.nombre, perfil.pais?.nombre]
        .whereType<String>()
        .where((texto) => texto.isNotEmpty)
        .join(', ');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tu perfil'),
        actions: [
          IconButton(
            tooltip: 'Ajustes',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.go('/ajustes'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(Espacio.base),
        children: [
          Cristal(
            padding: const EdgeInsets.fromLTRB(
              Espacio.lg,
              Espacio.lg,
              Espacio.lg,
              Espacio.base,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Aero.naranjaRico, width: 3),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: UserAvatar(usuario: usuario, radio: 48),
                    ),
                  ),
                ),
                const SizedBox(height: Espacio.md),
                Text(
                  usuario.nombreVisible,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(
                  '@${usuario.nombreUsuario}',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
                ),
                if (ubicacion.isNotEmpty) ...[
                  const SizedBox(height: Espacio.sm),
                  Text(ubicacion, textAlign: TextAlign.center),
                ],
                const SizedBox(height: Espacio.base),
                OutlinedButton(
                  onPressed: () => context.push('/perfil/editar'),
                  child: const Text('Editar perfil'),
                ),
                if (perfil.biografia != null && perfil.biografia!.isNotEmpty) ...[
                  const SizedBox(height: Espacio.base),
                  Text(perfil.biografia!, textAlign: TextAlign.center),
                ],
                if (usuario.idiomas.isNotEmpty) ...[
                  const SizedBox(height: Espacio.base),
                  Wrap(
                    spacing: Espacio.sm,
                    runSpacing: Espacio.sm,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final idioma in usuario.idiomas)
                        Chip(
                          label: Text(
                            [
                              idioma.nombre,
                              if ((idioma.nivel ?? '').isNotEmpty)
                                _etiquetasNivel[idioma.nivel] ?? idioma.nivel,
                              if (idioma.esPrincipal) 'principal',
                            ].join(' · '),
                          ),
                        ),
                    ],
                  ),
                ],
                if (usuario.intereses.isNotEmpty) ...[
                  const SizedBox(height: Espacio.base),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Mis intereses',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: Espacio.sm),
                  Wrap(
                    spacing: Espacio.sm,
                    runSpacing: Espacio.sm,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final interes in usuario.intereses)
                        Chip(
                          label: Text(
                            '${interes.emoji ?? ''} ${interes.nombre}'.trim(),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (usuario.fotos.isNotEmpty) ...[
            const SizedBox(height: Espacio.base),
            GaleriaFotos(fotos: usuario.fotos),
          ],
          const SizedBox(height: Espacio.base),
          Cristal(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _FilaPerfil(
                  icono: Icons.person_outline_rounded,
                  titulo: 'Cuenta',
                  onTap: () => context.go('/ajustes'),
                ),
                const Divider(height: 1),
                _FilaPerfil(
                  icono: Icons.lock_outline_rounded,
                  titulo: 'Privacidad',
                  onTap: () => context.go('/ajustes'),
                ),
                const Divider(height: 1),
                _FilaPerfil(
                  icono: Icons.notifications_none_rounded,
                  titulo: 'Notificaciones',
                  onTap: () => context.push('/notificaciones'),
                ),
                const Divider(height: 1),
                _FilaPerfil(
                  icono: Icons.group_outlined,
                  titulo: 'Amigos',
                  onTap: () => context.push('/amigos'),
                ),
              ],
            ),
          ),
          const SizedBox(height: Espacio.md),
          TextButton.icon(
            onPressed: () async {
              await context.read<SessionController>().cerrarSesion();
              if (context.mounted) {
                context.go('/login');
              }
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Cerrar sesión'),
            style: TextButton.styleFrom(foregroundColor: Aero.error),
          ),
        ],
      ),
    );
  }
}

class _FilaPerfil extends StatelessWidget {
  const _FilaPerfil({
    required this.icono,
    required this.titulo,
    required this.onTap,
  });

  final IconData icono;
  final String titulo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icono, color: Aero.acento),
      title: Text(titulo),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}

class EditarPerfilPage extends StatefulWidget {
  const EditarPerfilPage({super.key});

  @override
  State<EditarPerfilPage> createState() => _EditarPerfilPageState();
}

class _EditarPerfilPageState extends State<EditarPerfilPage> {
  late final TextEditingController _nombre;
  late final TextEditingController _biografia;
  bool _guardando = false;
  bool _subiendoFoto = false;

  @override
  void initState() {
    super.initState();
    final perfil = context.read<SessionController>().usuario?.perfil;
    _nombre = TextEditingController(text: perfil?.nombreMostrar ?? '');
    _biografia = TextEditingController(text: perfil?.biografia ?? '');
  }

  @override
  void dispose() {
    _nombre.dispose();
    _biografia.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    final sesion = context.read<SessionController>();
    try {
      await sesion.api.actualizarPerfil({
        'nombre_mostrar': _nombre.text.trim(),
        'biografia': _biografia.text.trim(),
      });
      await sesion.refrescarUsuario();
      if (mounted) {
        context.pop();
      }
    } on ApiException catch (error) {
      if (mounted) {
        mostrarError(context, error);
      }
    } finally {
      if (mounted) {
        setState(() => _guardando = false);
      }
    }
  }

  Future<void> _foto() async {
    final archivo = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (archivo == null || !mounted) {
      return;
    }
    setState(() => _subiendoFoto = true);
    final sesion = context.read<SessionController>();
    try {
      await sesion.api.subirFotoPerfil(archivo.path);
      await sesion.refrescarUsuario();
    } on ApiException catch (error) {
      if (mounted) {
        mostrarError(context, error);
      }
    } finally {
      if (mounted) {
        setState(() => _subiendoFoto = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final usuario = context.watch<SessionController>().usuario;
    return Scaffold(
      appBar: AppBar(title: const Text('Editar perfil')),
      body: ListView(
        padding: const EdgeInsets.all(Espacio.lg),
        children: [
          if (usuario != null) ...[
            Center(child: UserAvatar(usuario: usuario, radio: 44)),
            const SizedBox(height: Espacio.base),
          ],
          Cristal(
            padding: const EdgeInsets.all(Espacio.base),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCampo(
                  controller: _nombre,
                  etiqueta: 'Nombre a mostrar',
                  icono: Icons.badge_outlined,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: Espacio.md),
                AppCampo(
                  controller: _biografia,
                  etiqueta: 'Biografía',
                  maxLines: 4,
                ),
                const SizedBox(height: Espacio.base),
                OutlinedButton.icon(
                  onPressed: _subiendoFoto || _guardando ? null : _foto,
                  icon: _subiendoFoto
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(_subiendoFoto ? 'Subiendo foto…' : 'Añadir foto'),
                ),
                const SizedBox(height: Espacio.lg),
                BotonCarga(
                  onPressed: _guardar,
                  texto: 'Guardar',
                  cargando: _guardando,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
