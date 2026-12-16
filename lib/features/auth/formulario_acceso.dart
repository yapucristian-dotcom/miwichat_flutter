import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_form.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/logo_miwi.dart';
import 'package:miwichat_flutter/features/auth/requisitos_contrasena.dart';

class InicioMiwi extends StatelessWidget {
  const InicioMiwi({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LogoMiwi(alto: 112),
                SizedBox(height: Espacio.base),
                EstadoCarga(mensaje: 'Preparando MIWI…'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Marco común de acceso. La pantalla conserva sus controladores y su envío.
class FormularioAcceso extends StatelessWidget {
  const FormularioAcceso({
    super.key,
    required this.titulo,
    required this.descripcion,
    required this.campos,
    required this.accion,
    required this.alEnviar,
    required this.cargando,
    this.error,
    this.pie,
    this.alternativa,
    this.esLogin = false,
  });

  final String titulo;
  final String descripcion;
  final List<Widget> campos;
  final String accion;
  final VoidCallback alEnviar;
  final bool cargando;
  final ApiException? error;
  final Widget? pie;
  final Widget? alternativa;
  final bool esLogin;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final volver = !esLogin && Navigator.canPop(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, area) {
            final compacto = area.maxWidth < 360 || area.maxHeight < 600;
            final margen = compacto ? Espacio.md : Espacio.lg;
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: area.maxHeight),
                child: Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 488),
                    padding: EdgeInsets.all(margen),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: volver ? 48 : 0),
                              child: LogoMiwi(alto: compacto ? 60 : (esLogin ? 100 : 76)),
                            ),
                            if (volver)
                              const Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: BackButton(),
                              ),
                          ],
                        ),
                        if (esLogin) ...[
                          const SizedBox(height: Espacio.sm),
                          Text(
                            'Conoce · Juega · Socializa',
                            textAlign: TextAlign.center,
                            style: textos.titleSmall?.copyWith(color: Aero.secundaria),
                          ),
                        ],
                        SizedBox(height: compacto ? Espacio.md : Espacio.lg),
                        Cristal(
                          padding: EdgeInsets.all(compacto ? Espacio.base : Espacio.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(titulo, style: textos.headlineSmall),
                              ),
                              const SizedBox(height: Espacio.sm),
                              Text(descripcion, style: textos.bodyMedium?.copyWith(color: Aero.secundaria)),
                              const SizedBox(height: Espacio.lg),
                              ...campos,
                              if (error != null && error!.campoErrores.isEmpty) ...[
                                const SizedBox(height: Espacio.md),
                                Semantics(
                                  liveRegion: true,
                                  child: Text(error!.mensaje, style: textos.bodyMedium?.copyWith(color: Aero.error)),
                                ),
                              ],
                              SizedBox(height: esLogin ? Espacio.sm : Espacio.lg),
                              BotonCarga(onPressed: alEnviar, texto: accion, cargando: cargando),
                              if (alternativa != null) ...[
                                const SizedBox(height: Espacio.base),
                                alternativa!,
                              ],
                            ],
                          ),
                        ),
                        if (pie != null) ...[
                          const SizedBox(height: Espacio.sm),
                          pie!,
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class CampoContrasena extends StatefulWidget {
  const CampoContrasena({
    super.key,
    required this.controller,
    required this.etiqueta,
    this.error,
    this.accion = TextInputAction.done,
  });

  final TextEditingController controller;
  final String etiqueta;
  final String? error;
  final TextInputAction accion;

  @override
  State<CampoContrasena> createState() => _CampoContrasenaState();
}

class _CampoContrasenaState extends State<CampoContrasena> {
  bool _oculta = true;

  @override
  Widget build(BuildContext context) {
    return AppCampo(
      controller: widget.controller,
      etiqueta: widget.etiqueta,
      obscureText: _oculta,
      textInputAction: widget.accion,
      errorText: widget.error,
      icono: Icons.lock_outline_rounded,
      sufijo: IconButton(
        tooltip: _oculta ? 'Mostrar contraseña' : 'Ocultar contraseña',
        icon: Icon(_oculta ? Icons.visibility_outlined : Icons.visibility_off_outlined),
        onPressed: () => setState(() => _oculta = !_oculta),
      ),
    );
  }
}

/// La comprobación de requisitos solo se muestra con el foco en este grupo.
class NuevaContrasena extends StatefulWidget {
  const NuevaContrasena({
    super.key,
    required this.clave,
    required this.confirmacion,
    this.etiqueta = 'Contraseña',
    this.error,
  });

  final TextEditingController clave;
  final TextEditingController confirmacion;
  final String etiqueta;
  final ApiException? error;

  @override
  State<NuevaContrasena> createState() => _NuevaContrasenaState();
}

class _NuevaContrasenaState extends State<NuevaContrasena> {
  bool _editando = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      onFocusChange: (foco) => setState(() => _editando = foco),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CampoContrasena(
            controller: widget.clave,
            etiqueta: widget.etiqueta,
            accion: TextInputAction.next,
            error: errorCampo(widget.error, 'contrasena'),
          ),
          const SizedBox(height: Espacio.base),
          CampoContrasena(
            controller: widget.confirmacion,
            etiqueta: 'Confirmar contraseña',
            error: errorCampo(widget.error, 'contrasena_confirmation'),
          ),
          if (_editando) ...[
            const SizedBox(height: Espacio.md),
            ListenableBuilder(
              listenable: Listenable.merge([widget.clave, widget.confirmacion]),
              builder: (context, _) => RequisitosContrasena(
                contrasena: widget.clave.text,
                confirmacion: widget.confirmacion.text,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
