import 'dart:convert';

import 'package:clubbar_cliente/screens/cadastro/cadastro_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('e-mails diferentes são validados antes do cadastro', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var cadastros = 0;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/register_cliente')) cadastros++;
      return http.Response('[]', 200);
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: CadastroClienteScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Nome'), 'Ana Teste');
      await tester.enterText(find.widgetWithText(TextFormField, 'E-mail'), 'ana@example.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'Confirmar e-mail'), 'outra@example.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), 'teste123');
      await tester.enterText(find.widgetWithText(TextFormField, 'Confirmar senha'), 'teste123');
      await tester.ensureVisible(find.text('Criar conta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Criar conta'));
      await tester.pumpAndSettle();
      expect(find.text('Os e-mails não conferem'), findsOneWidget);
      expect(cadastros, 0);
    }, () => client);
  });

  testWidgets('e-mail cadastrado aparece no campo e some ao editar', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = MockClient((request) async => request.url.path.endsWith('/register_cliente')
        ? http.Response(jsonEncode({'detail': 'E-mail já cadastrado'}), 400)
        : http.Response('[]', 200));
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: CadastroClienteScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Nome'), 'Ana Teste');
      await tester.enterText(find.widgetWithText(TextFormField, 'E-mail'), 'ana@example.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'Confirmar e-mail'), 'ana@example.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), 'teste123');
      await tester.enterText(find.widgetWithText(TextFormField, 'Confirmar senha'), 'teste123');
      await tester.ensureVisible(find.text('Criar conta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Criar conta'));
      await tester.pumpAndSettle();
      expect(find.text('E-mail já cadastrado'), findsWidgets);
      final campo = find.widgetWithText(TextFormField, 'E-mail');
      expect(find.descendant(of: campo, matching: find.text('E-mail já cadastrado')), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'E-mail'), 'outra@example.com');
      await tester.pump();
      expect(find.descendant(of: campo, matching: find.text('E-mail já cadastrado')), findsNothing);
    }, () => client);
  });
}
