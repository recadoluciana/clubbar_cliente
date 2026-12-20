import 'dart:convert';

import 'package:clubbar_cliente/screens/perfil/perfil_screen.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('aviso e validação do nome ficam na mesma confirmação', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 3, 'nmcliente': 'Ana Maria'});
    FlutterSecureStorage.setMockInitialValues({'access_token': 'token'});
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/clientes/me' && request.method == 'DELETE') {
        return http.Response(jsonEncode({'detail': 'Exclusão simulada'}), 409,
            headers: {'content-type': 'application/json'});
      }
      return http.Response(jsonEncode({'nmcliente': 'Ana Maria', 'emailcliente': 'teste@example.com'}), 200,
          headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: PerfilScreen()));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Excluir minha conta'),
        150,
        scrollable: find.byType(Scrollable),
      );
      await tester.tap(find.text('Excluir minha conta'));
      await tester.pumpAndSettle();
      expect(find.text('Seu acesso será encerrado e seus dados pessoais e produtos e ingressos em sua carteira serão excluídos, sem estorno de valores pagos.'), findsOneWidget);
      final retorno = find.text('Você poderá retornar fazendo novo cadastro.');
      expect(retorno, findsOneWidget);
      expect(tester.widget<Text>(retorno).style?.color, Colors.green);
      expect(find.text('Tem certeza de que quer excluir sua conta?'), findsOneWidget);
      expect(find.text('Digite o primeiro nome de seu cadastro'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Maria');
      await tester.tap(find.text('Excluir conta'));
      await tester.pumpAndSettle();
      expect(find.text('O primeiro nome não corresponde ao cadastro.'), findsOneWidget);
      expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
      await tester.enterText(find.byType(TextField), 'ana');
      await tester.tap(find.text('Excluir conta'));
      await tester.pumpAndSettle();
      final exclusao = requests.where((r) => r.method == 'DELETE').single;
      expect(jsonDecode(exclusao.body), {'primeiro_nome': 'ana'});
    }, () => client);
  });
}
