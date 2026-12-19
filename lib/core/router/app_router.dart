import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/features/auth/formulario_acceso.dart';
import 'package:miwichat_flutter/features/auth/login_page.dart';
import 'package:miwichat_flutter/features/auth/recuperar_page.dart';
import 'package:miwichat_flutter/features/auth/registro_page.dart';
import 'package:miwichat_flutter/features/chat/chats_page.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_lobby_page.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_salas_page.dart';
import 'package:miwichat_flutter/features/juegos/mini_juegos_page.dart';
import 'package:miwichat_flutter/features/juegos/rabbit/rabbit_lobby_page.dart';
import 'package:miwichat_flutter/features/juegos/rabbit/rabbit_local_page.dart';
import 'package:miwichat_flutter/features/juegos/rabbit/rabbit_salas_page.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_lobby_page.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_salas_page.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_lobby_page.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_salas_page.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_lobby_page.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_salas_page.dart';
import 'package:miwichat_flutter/features/discovery/descubrir_page.dart';
import 'package:miwichat_flutter/features/home/home_shell.dart';
import 'package:miwichat_flutter/features/map/mapa_page.dart';
import 'package:miwichat_flutter/features/profile/onboarding_page.dart';
import 'package:miwichat_flutter/features/profile/perfil_page.dart';
import 'package:miwichat_flutter/features/settings/ajustes_page.dart';
import 'package:miwichat_flutter/features/settings/amigos_page.dart';
import 'package:miwichat_flutter/features/settings/notificaciones_page.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

GoRouter crearRouter(SessionController sesion) {
  return GoRouter(
    navigatorKey: appNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: sesion,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final uri = state.uri;

      if (!sesion.listo) {
        return loc == '/splash' ? null : '/splash';
      }

      if (uri.scheme == 'miwichat' && uri.host == 'chat') {
        final id = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : '';
        if (id.isNotEmpty) {
          if (!sesion.autenticado) {
            return '/login';
          }
          if (sesion.necesitaOnboarding) {
            return '/onboarding';
          }
          final dest = '/chat/$id';
          if (loc != dest) {
            return dest;
          }
        }
      }

      final esAuth = loc == '/login' ||
          loc == '/registro' ||
          loc == '/recuperar' ||
          loc == '/restablecer';

      if (!sesion.autenticado) {
        return esAuth ? null : '/login';
      }
      if (sesion.necesitaOnboarding) {
        return loc == '/onboarding' ? null : '/onboarding';
      }
      if (esAuth || loc == '/onboarding' || loc == '/splash') {
        return '/descubrir';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const InicioMiwi(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(path: '/registro', builder: (context, state) => const RegistroPage()),
      GoRoute(path: '/recuperar', builder: (context, state) => const RecuperarPage()),
      GoRoute(
        path: '/restablecer',
        builder: (context, state) => RestablecerPage(
          correoInicial: state.extra is String ? state.extra as String : null,
        ),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingPage(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return HomeShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/descubrir',
                builder: (context, state) => const DescubrirPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/chats',
                builder: (context, state) => const ChatsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/juegos',
                builder: (context, state) => const MiniJuegosPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/perfil',
                builder: (context, state) => const PerfilPage(),
                routes: [
                  GoRoute(
                    path: 'editar',
                    builder: (context, state) => const EditarPerfilPage(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/ajustes',
                builder: (context, state) => const AjustesPage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/chat/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          return ChatPage(conversacionId: id);
        },
      ),
      GoRoute(
        path: '/usuario/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          return UsuarioPublicoPage(usuarioId: id);
        },
      ),
      GoRoute(path: '/mapa', builder: (context, state) => const MapaPage()),
      GoRoute(
        path: '/juegos/crazycat',
        builder: (context, state) => const CrazycatSalasPage(),
        routes: [
          GoRoute(
            path: 'local',
            builder: (context, state) => const CrazycatLocalPage(),
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
              return CrazycatLobbyPage(salaId: id);
            },
          ),
        ],
      ),
      GoRoute(
        path: '/juegos/relampago',
        builder: (context, state) => const RelampagoSalasPage(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
              return RelampagoLobbyPage(salaId: id);
            },
          ),
        ],
      ),
      GoRoute(
        path: '/juegos/verdad',
        builder: (context, state) => const VerdadSalasPage(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
              return VerdadLobbyPage(salaId: id);
            },
          ),
        ],
      ),
      GoRoute(
        path: '/juegos/rabbit',
        builder: (context, state) => const RabbitSalasPage(),
        routes: [
          GoRoute(
            path: 'local',
            builder: (context, state) => const RabbitLocalPage(),
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
              return RabbitLobbyPage(salaId: id);
            },
          ),
        ],
      ),
      GoRoute(
        path: '/juegos/dibujo',
        builder: (context, state) => const DibujoSalasPage(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
              return DibujoLobbyPage(salaId: id);
            },
          ),
        ],
      ),
      GoRoute(path: '/amigos', builder: (context, state) => const AmigosPage()),
      GoRoute(
        path: '/notificaciones',
        builder: (context, state) => const NotificacionesPage(),
      ),
    ],
  );
}
