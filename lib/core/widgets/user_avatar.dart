import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    this.usuario,
    this.url,
    this.nombre,
    this.radio = 24,
    this.online,
  });

  final Usuario? usuario;
  final String? url;
  final String? nombre;
  final double radio;
  final bool? online;

  @override
  Widget build(BuildContext context) {
    final foto = (url ?? usuario?.fotoUrl ?? '').trim();
    final nombreVisible = (nombre ?? usuario?.nombreVisible ?? '').trim();
    final estaOnline = online ?? usuario?.online ?? false;
    final diametroEstado = (radio * 0.48).clamp(8.0, 18.0);
    return Semantics(
      image: true,
      label: [
        if (nombreVisible.isNotEmpty) nombreVisible,
        if (estaOnline) 'En línea',
      ].join(', '),
      excludeSemantics: true,
      child: Stack(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Aero.blanco,
            ),
            child: CircleAvatar(
              radius: radio,
              backgroundColor: Aero.durazno,
              foregroundImage: foto.isEmpty ? null : NetworkImage(foto),
              // Si la foto no carga se mantiene la inicial que hay detrás.
              onForegroundImageError: foto.isEmpty ? null : (_, _) {},
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  nombreVisible.isEmpty
                      ? '?'
                      : nombreVisible.characters.first.toUpperCase(),
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(fontSize: radio * 0.8),
                ),
              ),
            ),
          ),
          if (estaOnline)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: diametroEstado,
                height: diametroEstado,
                decoration: BoxDecoration(
                  color: Aero.conectado,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
