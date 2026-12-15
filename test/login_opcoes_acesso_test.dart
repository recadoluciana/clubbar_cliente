import 'package:clubbar_cliente/screens/cadastro/cadastro_screen.dart';
import 'package:clubbar_cliente/screens/esqueceu_senha/esqueceu_senha_screen.dart';
import 'package:clubbar_cliente/screens/login/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final largura in [320.0, 390.0]) {
    testWidgets('escolhe acesso ou cadastro em $largura pixels', (
      tester,
    ) async {
      tester.view.physicalSize = Size(largura, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
      expect(find.text('Já tenho cadastro'), findsOneWidget);
      expect(find.text('Sou novo por aqui'), findsOneWidget);
      expect(find.text('Entrar com Google'), findsNothing);
      expect(find.text('Entre no Clubbar'), findsNothing);
      expect(find.text('Termos de Uso'), findsOneWidget);

      await tester.tap(find.text('Já tenho cadastro'));
      await tester.pump();
      expect(find.text('Entrar com Google'), findsOneWidget);
      expect(find.text('Entrar com Apple'), findsOneWidget);
      expect(find.text('Entrar com e-mail'), findsOneWidget);
      expect(find.text('Cadastrar com e-mail'), findsNothing);

      await tester.tap(find.text('Sou novo por aqui'));
      await tester.pump();
      expect(find.text('Cadastrar com Google'), findsOneWidget);
      expect(find.text('Cadastrar com Apple'), findsOneWidget);
      expect(find.text('Cadastrar com e-mail'), findsOneWidget);
      expect(find.text('Entrar com e-mail'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('login por e-mail permite recuperar senha e cadastrar', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.tap(find.text('Já tenho cadastro'));
    await tester.pump();
    await tester.tap(find.text('Entrar com e-mail'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'E-mail'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Senha'), findsOneWidget);
    await tester.tap(find.text('Esqueceu a senha?'));
    await tester.pumpAndSettle();
    expect(find.byType(EsqueceuSenhaScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(EsqueceuSenhaScreen))).pop();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Criar conta com e-mail'));
    await tester.tap(find.text('Criar conta com e-mail'));
    await tester.pumpAndSettle();
    expect(find.byType(CadastroClienteScreen), findsOneWidget);
  });

  testWidgets('novo cliente abre cadastro por e-mail', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.tap(find.text('Sou novo por aqui'));
    await tester.pump();
    await tester.ensureVisible(find.text('Cadastrar com e-mail'));
    await tester.tap(find.text('Cadastrar com e-mail'));
    await tester.pumpAndSettle();
    expect(find.byType(CadastroClienteScreen), findsOneWidget);
  });

  testWidgets('voltar da tela de e-mail mostra opções de acesso', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.tap(find.text('Já tenho cadastro'));
    await tester.pump();
    await tester.tap(find.text('Entrar com e-mail'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back).first);
    await tester.pumpAndSettle();
    expect(find.text('Como você quer entrar?'), findsOneWidget);
    expect(find.text('Entrar com Google'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });
}
