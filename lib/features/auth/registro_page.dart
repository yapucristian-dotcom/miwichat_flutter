import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/app_form.dart';
import 'package:miwichat_flutter/features/auth/formulario_acceso.dart';
import 'package:miwichat_flutter/features/auth/requisitos_contrasena.dart';
import 'package:provider/provider.dart';

class RegistroPage extends StatefulWidget {
  const RegistroPage({super.key});

  @override
  State<RegistroPage> createState() => _RegistroPageState();
}

class _RegistroPageState extends State<RegistroPage> {
  final _usuario = TextEditingController();
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();
  final _confirmacion = TextEditingController();
  bool _cargando = false;
  ApiException? _error;

  @override
  void dispose() {
    _usuario.dispose();
    _correo.dispose();
    _contrasena.dispose();
    _confirmacion.dispose();
    super.dispose();
  }

  Future<void> _crear() async {
    final locales = RequisitosContrasena.errores(_contrasena.text, _confirmacion.text);
    if (locales.isNotEmpty) {
      setState(() {
        _error = ApiException('Revisa la contraseña.', campoErrores: locales);
      });
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    final sesion = context.read<SessionController>();
    try {
      final data = await sesion.api.registro(
        nombreUsuario: _usuario.text.trim(),
        correo: _correo.text.trim(),
        contrasena: _contrasena.text,
        contrasenaConfirmation: _confirmacion.text,
      );
      await sesion.entrarConRespuesta(data);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) {
        setState(() => _cargando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormularioAcceso(
      titulo: 'Crear cuenta',
      descripcion: 'Elige tu nombre de usuario. Después podrás personalizar tu perfil.',
      accion: 'Registrarme',
      alEnviar: _crear,
      cargando: _cargando,
      error: _error,
      campos: [
        AppCampo(
          controller: _usuario,
          etiqueta: 'Nombre de usuario',
          icono: Icons.alternate_email_rounded,
          textInputAction: TextInputAction.next,
          errorText: errorCampo(_error, 'nombre_usuario'),
        ),
        const SizedBox(height: Espacio.base),
        AppCampo(
          controller: _correo,
          etiqueta: 'Correo electrónico',
          icono: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          errorText: errorCampo(_error, 'correo_electronico'),
        ),
        const SizedBox(height: Espacio.base),
        NuevaContrasena(clave: _contrasena, confirmacion: _confirmacion, error: _error),
      ],
      pie: TextButton(
        onPressed: () => context.go('/login'),
        child: const Text('Ya tengo cuenta'),
      ),
    );
  }
}
