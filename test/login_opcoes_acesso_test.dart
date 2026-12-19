import 'package:clubbar_cliente/screens/cadastro/cadastro_screen.dart';
import 'package:clubbar_cliente/screens/esqueceu_senha/esqueceu_senha_screen.dart';
import 'package:clubbar_cliente/screens/login/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const textoCadastro = 'Cadastrar e criar conta';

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
      final email = find.widgetWithText(TextField, 'E-mail');
      expect(email, findsOneWidget);
      expect(find.widgetWithText(TextField, 'Senha'), findsOneWidget);
      final jaTenhoCadastro = find.text('Já tenho cadastro');
      final naoTenhoCadastro = find.text('Não tenho cadastro');
      final botaoCadastro = find.widgetWithText(ElevatedButton, textoCadastro);
      final separador = find.text('ou (com ou sem cadastro)');
      final google = find.text('Entrar com o Google');
      expect(find.text('Entrar com a Apple'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Termos de Uso'), findsOneWidget);
      expect(
        find.widgetWithText(TextButton, 'Política de Privacidade'),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(email).dy,
        greaterThan(tester.getBottomLeft(jaTenhoCadastro).dy),
      );
      expect(
        tester.getTopLeft(naoTenhoCadastro).dy,
        greaterThan(tester.getBottomLeft(find.text('Entrar')).dy),
      );
      expect(
        tester.getTopLeft(botaoCadastro).dy,
        greaterThan(tester.getBottomLeft(naoTenhoCadastro).dy),
      );
      expect(
        tester.getTopLeft(google).dy,
        greaterThan(tester.getBottomLeft(separador).dy),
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

  testWidgets(
    'o botão abre o cadastro e retorna ao mesmo formulário de login',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
      final botao = find.widgetWithText(ElevatedButton, textoCadastro);
      await tester.ensureVisible(botao);
      await tester.tap(botao);
      await tester.pumpAndSettle();
      final cadastro = find.byType(CadastroClienteScreen);
      expect(cadastro, findsOneWidget);
      expect(find.text('Cadastre-se e crie sua conta'), findsOneWidget);

      Navigator.of(tester.element(cadastro)).pop(true);
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen, skipOffstage: false), findsOneWidget);
      expect(find.widgetWithText(TextField, 'E-mail'), findsOneWidget);
      expect(find.text('Agora faça login para continuar.'), findsOneWidget);
    },
  );
}
