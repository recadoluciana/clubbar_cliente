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
      expect(find.text('Entre no Clubbar'), findsOneWidget);
      expect(
        find.text('Para fazer seu pedido, entre ou crie uma conta.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Assim, suas compras e fichas ficam guardadas na sua carteira.',
        ),
        findsOneWidget,
      );
      expect(find.text('Login'), findsNothing);
      expect(
        find.text('Cadastrar ou entrar com a conta Google'),
        findsOneWidget,
      );
      expect(find.text('Continuar com Apple'), findsOneWidget);
      expect(find.text('Entrar com e-mail'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('Entrar com e-mail'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'E-mail'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Senha'), findsOneWidget);
      expect(find.text('Esqueceu a senha?'), findsOneWidget);
      await tester.ensureVisible(find.text('Criar conta com e-mail'));
      await tester.pumpAndSettle();
      expect(
        find.text('Cadastrar ou entrar com a conta Google'),
        findsOneWidget,
      );
      expect(find.text('Continuar com Apple'), findsOneWidget);
      expect(find.text('Criar conta com e-mail'), findsOneWidget);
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
    await tester.tap(find.text('Entrar com e-mail'));
    await tester.pumpAndSettle();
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
