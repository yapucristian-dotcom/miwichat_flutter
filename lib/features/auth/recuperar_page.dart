import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/app_form.dart';
import 'package:miwichat_flutter/features/auth/formulario_acceso.dart';
import 'package:miwichat_flutter/features/auth/requisitos_contrasena.dart';
import 'package:provider/provider.dart';

class RecuperarPage extends StatefulWidget {
  const RecuperarPage({super.key});

  @override
  State<RecuperarPage> createState() => _RecuperarPageState();
}

class _RecuperarPageState extends State<RecuperarPage> {
  final _correo = TextEditingController();
  bool _cargando = false;
  ApiException? _error;

  @override
  void dispose() {
    _correo.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      await context.read<SessionController>().api.recuperar(_correo.text.trim());
      if (!mounted) {
        return;
      }
      context.push('/restablecer', extra: _correo.text.trim());
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted) {
        setState(() => _cargando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormularioAcceso(
      titulo: 'Recuperar contraseña',
      descripcion:
          'Te enviaremos un código de 6 dígitos si el correo está registrado. No revelamos si la cuenta existe.',
      accion: 'Enviar código',
      alEnviar: _enviar,
      cargando: _cargando,
      error: _error,
      campos: [
        AppCampo(
          controller: _correo,
          etiqueta: 'Correo electrónico',
          icono: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          errorText: errorCampo(_error, 'correo_electronico'),
        ),
      ],
    );
  }
}

class RestablecerPage extends StatefulWidget {
  const RestablecerPage({super.key, this.correoInicial});

  final String? correoInicial;

  @override
  State<RestablecerPage> createState() => _RestablecerPageState();
}

class _RestablecerPageState extends State<RestablecerPage> {
  late final TextEditingController _correo;
  final _codigo = TextEditingController();
  final _contrasena = TextEditingController();
  final _confirmacion = TextEditingController();
  bool _cargando = false;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _correo = TextEditingController(text: widget.correoInicial ?? '');
  }

  @override
  void dispose() {
    _correo.dispose();
    _codigo.dispose();
    _contrasena.dispose();
    _confirmacion.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final locales = RequisitosContrasena.errores(
      _contrasena.text,
      _confirmacion.text,
    );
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
    try {
      await context.read<SessionController>().api.restablecer(
        correo: _correo.text.trim(),
        codigo: _codigo.text.trim(),
        contrasena: _contrasena.text,
        contrasenaConfirmation: _confirmacion.text,
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contraseña actualizada. Ya puedes entrar.')),
      );
      context.go('/login');
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted) {
        setState(() => _cargando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormularioAcceso(
      titulo: 'Restablecer contraseña',
      descripcion:
          'Escribe el código de 6 dígitos y elige una contraseña nueva.',
      accion: 'Guardar',
      alEnviar: _guardar,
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
        AppCampo(
          controller: _codigo,
          etiqueta: 'Código de 6 dígitos',
          icono: Icons.pin_outlined,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          errorText: errorCampo(_error, 'codigo'),
        ),
        const SizedBox(height: Espacio.base),
        NuevaContrasena(
          clave: _contrasena,
          confirmacion: _confirmacion,
          etiqueta: 'Nueva contraseña',
          error: _error,
        ),
      ],
    );
  }
}
