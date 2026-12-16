import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:provider/provider.dart';

Future<void> invitarAmigosASala({
  required BuildContext context,
  required String juego,
  required int salaId,
  required Set<int> yaDentro,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) {
      return _InvitarAmigosSalaSheet(
        juego: juego,
        salaId: salaId,
        yaDentro: yaDentro,
      );
    },
  );
}

class _InvitarAmigosSalaSheet extends StatefulWidget {
  const _InvitarAmigosSalaSheet({
    required this.juego,
    required this.salaId,
    required this.yaDentro,
  });

  final String juego;
  final int salaId;
  final Set<int> yaDentro;

  @override
  State<_InvitarAmigosSalaSheet> createState() => _InvitarAmigosSalaSheetState();
}

class _InvitarAmigosSalaSheetState extends State<_InvitarAmigosSalaSheet> {
  bool _cargando = true;
  String? _error;
  List<Amistad> _amigos = [];
  final Set<int> _enviados = {};
  final Set<int> _enviando = {};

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
    try {
      final amigos = await context.read<SessionController>().api.amistades();
      if (!mounted) {
        return;
      }
      setState(() {
        _amigos = amigos;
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

  Future<void> _invitar(Usuario amigo) async {
    if (_enviando.contains(amigo.id) || _enviados.contains(amigo.id)) {
      return;
    }
    setState(() => _enviando.add(amigo.id));
    try {
      await context.read<SessionController>().api.invitarASala(
            widget.juego,
            widget.salaId,
            amigo.id,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _enviando.remove(amigo.id);
        _enviados.add(amigo.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Invitación enviada a ${amigo.nombreVisible}.')),
      );
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _enviando.remove(amigo.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.detalle)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.62,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Espacio.lg,
                Espacio.xs,
                Espacio.lg,
                Espacio.sm,
              ),
              child: Text(
                'Invitar amigos',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Expanded(child: _cuerpo()),
          ],
        ),
      ),
    );
  }

  Widget _cuerpo() {
    if (_cargando) {
      return const EstadoCarga();
    }
    if (_error != null) {
      return EstadoError(mensaje: _error!, onReintentar: _cargar);
    }
    if (_amigos.isEmpty) {
      return const EstadoVacio(
        titulo: 'Aún no tienes amigos',
        detalle: 'Agrégalos desde su perfil para poder invitarlos a la sala.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      itemCount: _amigos.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final amigo = _amigos[index].usuario;
        if (amigo == null) {
          return const SizedBox.shrink();
        }
        final dentro = widget.yaDentro.contains(amigo.id);
        final enviado = _enviados.contains(amigo.id);
        final ocupado = _enviando.contains(amigo.id);
        return ListTile(
          leading: UserAvatar(usuario: amigo, radio: 20),
          title: Text(
            amigo.nombreVisible,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          subtitle: Text(
            dentro
                ? 'Ya está en la sala'
                : enviado
                    ? 'Invitación enviada'
                    : 'Toca para invitar',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Aero.secundaria),
          ),
          trailing: dentro || enviado
              ? Icon(
                  dentro ? Icons.check_circle : Icons.mark_email_read_outlined,
                  color: Aero.acento,
                )
              : ocupado
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : IconButton(
                      tooltip: 'Invitar',
                      onPressed: () => _invitar(amigo),
                      icon: const Icon(Icons.send_outlined),
                    ),
        );
      },
    );
  }
}
