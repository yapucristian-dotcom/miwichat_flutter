import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/session/session_store.dart';
import 'package:miwichat_flutter/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('muestra la pantalla de iniciar sesion sin token', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    late final SessionController sesion;
    final api = ApiClient(tokenProvider: () => sesion.token);
    sesion = SessionController(api: api, store: SessionStore());
    await sesion.iniciar();

    await tester.pumpWidget(MiwiChatApp(session: sesion));
    await tester.pumpAndSettle();

    expect(find.text('Iniciar sesión'), findsWidgets);
  });
}
