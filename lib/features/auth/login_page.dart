import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/app_form.dart';
import 'package:miwichat_flutter/features/auth/formulario_acceso.dart';
import 'package:provider/provider.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();
  bool _cargando = false;
  ApiException? _error;

  @override
  void dispose() {
    _correo.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    final sesion = context.read<SessionController>();
    try {
      final data = await sesion.api.login(
        correo: _correo.text.trim(),
        contrasena: _contrasena.text,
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
    final textos = Theme.of(context).textTheme;
    return FormularioAcceso(
      esLogin: true,
      titulo: '¡Hola de nuevo!',
      descripcion: 'Entra para chatear, jugar y conocer gente.',
      accion: 'Iniciar sesión',
      alEnviar: _entrar,
      cargando: _cargando,
      error: _error,
      campos: [
        AppCampo(
          controller: _correo,
          etiqueta: 'Correo electrónico',
          icono: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          errorText: errorCampo(_error, 'correo_electronico'),
        ),
        const SizedBox(height: Espacio.base),
        CampoContrasena(
          controller: _contrasena,
          etiqueta: 'Contraseña',
          error: errorCampo(_error, 'contrasena'),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => context.push('/recuperar'),
            child: const Text('Olvidé mi contraseña'),
          ),
        ),
      ],
      alternativa: OutlinedButton.icon(
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Google aún no está disponible. Usa tu correo y contraseña.')),
          );
        },
        icon: const Icon(Icons.g_mobiledata_rounded, size: 28),
        label: const Text('Continuar con Google'),
      ),
      pie: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('¿No tienes cuenta?', style: textos.bodyMedium),
          TextButton(
            onPressed: () => context.push('/registro'),
            child: const Text('Regístrate'),
          ),
        ],
      ),
    );
  }
}
