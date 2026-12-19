import 'dart:convert';

import 'package:clubbar_cliente/screens/dados_pessoais/dados_pessoais_screen.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('avisa no rodapé se o CPF for inválido e permite apagar o CPF', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'access_token': 'token-teste'});

    final alteracoes = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      expect(request.url.path, '/clientes/me');
      if (request.method == 'PUT') {
        alteracoes.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('{}', 200);
      }
      expect(request.method, 'GET');
      return http.Response(
        jsonEncode({
          'nmcliente': 'Pessoa Teste',
          'emailcliente': 'teste@example.com',
          'nrcpfcliente': '52998224725',
        }),
        200,
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: DadosPessoaisScreen()));
      await tester.pumpAndSettle();
      final rolagem = find.byType(Scrollable).first;
      final salvar = find.text('Salvar alterações');
      final cpf = find.widgetWithText(TextFormField, 'CPF');

      expect(find.text('CPF *'), findsNothing);
      expect(find.text('529.982.247-25'), findsOneWidget);
      await tester.enterText(cpf, '123');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        salvar.hitTestable(),
        220,
        scrollable: rolagem,
      );
      await tester.pumpAndSettle();
      expect(cpf.hitTestable(), findsNothing);
      await tester.tap(salvar);
      await tester.pumpAndSettle();

      final rodape = find.byType(SnackBar);
      final aviso = find.text('CPF inválido');
      expect(aviso, findsOneWidget);
      expect(find.descendant(of: rodape, matching: aviso), findsOneWidget);
      expect(tester.getBottomLeft(rodape).dy, closeTo(600, 1));
      expect(alteracoes, isEmpty);

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        cpf.hitTestable(),
        -220,
        scrollable: rolagem,
      );
      await tester.pumpAndSettle();
      await tester.enterText(cpf, '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        salvar.hitTestable(),
        220,
        scrollable: rolagem,
      );
      await tester.pumpAndSettle();
      await tester.tap(salvar);
      await tester.pumpAndSettle();

      expect(alteracoes.single, containsPair('nrcpfcliente', null));
      expect(alteracoes.single, isNot(contains('emailcliente')));
      expect(find.text('Dados atualizados com sucesso.'), findsOneWidget);
    }, () => client);
  });
}
