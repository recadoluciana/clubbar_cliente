import 'package:clubbar_cliente/screens/cadastro/cadastro_screen.dart';
import 'package:clubbar_cliente/screens/esqueceu_senha/esqueceu_senha_screen.dart';
import 'package:clubbar_cliente/screens/login/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final largura in [320.0, 390.0]) {
    testWidgets('tela de acesso explica as opções em $largura pixels', (
      tester,
    ) async {
      tester.view.physicalSize = Size(largura, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
      expect(find.text('Seja bem-vindo!'), findsOneWidget);
      expect(find.text('Login'), findsNothing);
      expect(find.widgetWithText(TextField, 'E-mail'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Senha'), findsOneWidget);
      expect(find.text('Esqueceu a senha?'), findsOneWidget);
      await tester.ensureVisible(find.text('Criar conta com e-mail'));
      await tester.pumpAndSettle();
      expect(find.text('Cadastrar ou entrar com a conta Google'), findsOneWidget);
      expect(find.text('Cadastrar ou entrar com Apple'), findsOneWidget);
      expect(find.text('Criar conta com e-mail'), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(OutlinedButton, 'Criar conta com e-mail'),
          matching: find.text('Sem precisar de uma conta Google ou Apple.'),
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Termos de Uso'));
      expect(find.text('Termos de Uso'), findsOneWidget);
      expect(find.text('Política de Privacidade'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('abre o cadastro por e-mail e a recuperação de senha', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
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
}
