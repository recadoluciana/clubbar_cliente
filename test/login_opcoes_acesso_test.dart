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
      expect(find.text('Entrar com Google'), findsOneWidget);
      expect(find.text('Entrar com Apple'), findsOneWidget);
      expect(find.text('Entrar com e-mail'), findsOneWidget);
      expect(find.text('Quero me cadastrar'), findsOneWidget);
      final google = find.widgetWithText(OutlinedButton, 'Entrar com Google');
      final apple = find.widgetWithText(OutlinedButton, 'Entrar com Apple');
      final email = find.widgetWithText(OutlinedButton, 'Entrar com e-mail');
      final cadastro = find.widgetWithText(
        ElevatedButton,
        'Quero me cadastrar',
      );
      expect(tester.getTopLeft(cadastro).dy, tester.getTopLeft(email).dy);
      expect(tester.getTopLeft(apple).dy, tester.getTopLeft(google).dy);
      expect(
        tester.getTopLeft(email).dy,
        greaterThan(tester.getBottomLeft(apple).dy),
      );
      expect(tester.getSize(email).width, tester.getSize(google).width);
      expect(tester.getSize(google).height, greaterThanOrEqualTo(72));
      expect(tester.getTopLeft(google).dx, tester.getTopLeft(email).dx);
      expect(
        tester.getTopLeft(apple).dx,
        greaterThan(tester.getTopLeft(google).dx),
      );
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Criar conta com e-mail'), findsNothing);
      expect(find.text('Primeira vez aqui?'), findsNothing);
      await tester.ensureVisible(find.text('Entrar com e-mail'));
      await tester.tap(find.text('Entrar com e-mail'));
      await tester.pumpAndSettle();
      expect(find.text('Já tenho cadastro'), findsOneWidget);
      expect(find.text('Quero me cadastrar'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('Já tenho cadastro'));
      await tester.pumpAndSettle();
      expect(
        find.text('Informe seu e-mail e sua senha para entrar.'),
        findsOneWidget,
      );
      expect(find.text('Como você quer entrar?'), findsNothing);
      expect(find.widgetWithText(TextField, 'E-mail'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Senha'), findsOneWidget);
      expect(find.text('Esqueceu a senha?'), findsOneWidget);
      await tester.ensureVisible(find.text('Criar conta com e-mail'));
      await tester.pumpAndSettle();
      expect(find.text('Entrar com Google'), findsNothing);
      expect(find.text('Entrar com Apple'), findsNothing);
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
    await tester.ensureVisible(find.text('Entrar com e-mail'));
    await tester.tap(find.text('Entrar com e-mail'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Já tenho cadastro'));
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

  testWidgets('a escolha de cadastro abre a tela de cadastro', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.tap(find.text('Entrar com e-mail'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quero me cadastrar'));
    await tester.pumpAndSettle();
    expect(find.byType(CadastroClienteScreen), findsOneWidget);
  });

  testWidgets('o botão destacado abre diretamente o cadastro', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.ensureVisible(find.text('Quero me cadastrar'));
    await tester.tap(find.text('Quero me cadastrar'));
    await tester.pumpAndSettle();
    expect(find.byType(CadastroClienteScreen), findsOneWidget);
  });

  testWidgets('voltar da tela de e-mail mostra as opções de acesso', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.tap(find.text('Entrar com e-mail'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back).first);
    await tester.pumpAndSettle();
    expect(find.text('Como você quer entrar?'), findsOneWidget);
    expect(find.text('Entrar com Google'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });
}
