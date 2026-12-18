import 'package:clubbar_cliente/screens/cadastro/cadastro_screen.dart';
import 'package:clubbar_cliente/screens/esqueceu_senha/esqueceu_senha_screen.dart';
import 'package:clubbar_cliente/screens/login/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const textoCadastro = 'Fazer cadastro e criar conta por e-mail e senha';

void main() {
  for (final largura in [320.0, 390.0]) {
    testWidgets('login abre direto em ${largura.toInt()} pixels', (
      tester,
    ) async {
      tester.view.physicalSize = Size(largura, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      expect(find.text('Login'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'E-mail'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Senha'), findsOneWidget);
      expect(find.text('Já tenho cadastro'), findsNothing);
      expect(find.text('Sou novo por aqui'), findsNothing);
      expect(find.text('Como você quer entrar?'), findsNothing);
      expect(find.text('Entrar com e-mail'), findsNothing);
      expect(find.widgetWithText(TextButton, textoCadastro), findsOneWidget);
      expect(find.text('Ou'), findsOneWidget);
      expect(find.text('Entrar com Google'), findsOneWidget);
      expect(find.text('Entrar com Apple'), findsOneWidget);
      expect(find.text('Termos de Uso'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Entrar com Google')).dy,
        greaterThan(tester.getBottomLeft(find.text('Ou')).dy),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a recuperação de senha volta ao login aberto', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.tap(find.text('Esqueceu a senha?'));
    await tester.pumpAndSettle();
    final recuperacao = find.byType(EsqueceuSenhaScreen);
    expect(recuperacao, findsOneWidget);

    Navigator.of(tester.element(recuperacao)).pop();
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'E-mail'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Senha'), findsOneWidget);
  });

  testWidgets('o link abre o cadastro e retorna ao mesmo formulário de login', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    final link = find.text(textoCadastro);
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    final cadastro = find.byType(CadastroClienteScreen);
    expect(cadastro, findsOneWidget);
    expect(find.text('Cadastre-se e crie sua conta'), findsOneWidget);

    Navigator.of(tester.element(cadastro)).pop(true);
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen, skipOffstage: false), findsOneWidget);
    expect(find.widgetWithText(TextField, 'E-mail'), findsOneWidget);
    expect(find.text('Agora faça login para continuar.'), findsOneWidget);
  });
}
