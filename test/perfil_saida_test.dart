import 'package:clubbar_cliente/screens/login/login_screen.dart';
import 'package:clubbar_cliente/screens/perfil/perfil_screen.dart';
import 'package:clubbar_cliente/services/auth_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Sair encerra a sessão e abre o login com um toque', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 3});
    FlutterSecureStorage.setMockInitialValues({'access_token': 'sessao-teste'});
    final cliente = MockClient((_) async {
      return http.Response(
        '{"nmcliente":"Cliente de teste"}',
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: PerfilScreen()));
      await tester.pumpAndSettle();
      final sair = find.text('Sair');
      await tester.scrollUntilVisible(sair, 150);
      await tester.tap(sair);
      await tester.pumpAndSettle();

      expect(find.text('Sair da conta?'), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(await AuthStorage().obterToken(), isNull);
      expect(await AuthStorage().obterClienteId(), isNull);
    }, () => cliente);
  });
}
