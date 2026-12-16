import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:miwichat_flutter/core/chat/chat_inbox_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';

class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final noLeidos = context.watch<ChatInboxController>().totalNoLeidos;
    final indice = navigationShell.currentIndex;
    final estrecho = MediaQuery.sizeOf(context).width < 360;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: navigationShell,
      bottomNavigationBar: SafeArea(
        minimum: EdgeInsets.fromLTRB(
          estrecho ? Espacio.sm : Espacio.md,
          0,
          estrecho ? Espacio.sm : Espacio.md,
          Espacio.md,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Aero.cristal,
            borderRadius: BorderRadius.circular(Aero.radioPanel),
            border: Border.all(color: Aero.blanco),
            boxShadow: Aero.sombraSuave,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Aero.radioPanel),
            child: NavigationBar(
              animationDuration: Aero.duracion(context),
              selectedIndex: indice,
              onDestinationSelected: (index) {
                navigationShell.goBranch(
                  index,
                  initialLocation: index == navigationShell.currentIndex,
                );
              },
              destinations: [
                _destino(
                  indice: indice,
                  posicion: 0,
                  icono: Icons.explore_outlined,
                  etiqueta: 'Descubrir',
                ),
                NavigationDestination(
                  icon: _iconoChats(
                    noLeidos,
                    activo: indice == 1,
                  ),
                  label: 'Chats',
                ),
                _destino(
                  indice: indice,
                  posicion: 2,
                  icono: Icons.sports_esports_outlined,
                  etiqueta: 'Juegos',
                ),
                _destino(
                  indice: indice,
                  posicion: 3,
                  icono: Icons.person_outline_rounded,
                  etiqueta: 'Perfil',
                ),
                _destino(
                  indice: indice,
                  posicion: 4,
                  icono: Icons.settings_outlined,
                  etiqueta: 'Ajustes',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  NavigationDestination _destino({
    required int indice,
    required int posicion,
    required IconData icono,
    required String etiqueta,
  }) {
    final activo = indice == posicion;
    return NavigationDestination(
      icon: _IconoPestana(icono: icono, activo: activo),
      selectedIcon: _IconoPestana(icono: icono, activo: true),
      label: etiqueta,
    );
  }

  Widget _iconoChats(int noLeidos, {required bool activo}) {
    final icono = _IconoPestana(
      icono: Icons.chat_bubble_outline_rounded,
      activo: activo,
    );
    if (noLeidos <= 0) {
      return icono;
    }
    return Badge(
      label: Text(noLeidos > 99 ? '99+' : '$noLeidos'),
      child: icono,
    );
  }
}

class _IconoPestana extends StatelessWidget {
  const _IconoPestana({required this.icono, required this.activo});

  final IconData icono;
  final bool activo;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: activo ? 1.06 : 1,
      duration: Aero.duracion(context, Aero.rapido),
      curve: Curves.easeOut,
      child: Icon(icono),
    );
  }
}
