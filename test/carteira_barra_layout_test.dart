import 'package:clubbar_cliente/screens/carteira/carteira_fichas_loja_screen.dart';
import 'package:clubbar_cliente/screens/login/login_screen.dart';
import 'package:clubbar_cliente/screens/perfil/perfil_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final logado in [true, false]) {
    testWidgets(
      'barra das fichas mostra atualizar antes de ${logado ? 'Perfil' : 'Login'}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(MainNavigationController.limparTelasInternas);
        SharedPreferences.setMockInitialValues(
          logado ? {'cliente_id': 3, 'nmcliente': 'Ana Silva'} : {},
        );
        FlutterSecureStorage.setMockInitialValues(
          logado ? {'access_token': 'sessao-teste'} : {},
        );
        var atualizacoes = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: CarteiraFichasLojaScreen(
              nomeLoja: 'Loja de teste',
              logoLoja: '',
              nomeCliente: 'Ana Silva',
              itens: const [],
              onAtualizar: () async {
                atualizacoes++;
                return [];
              },
              onVoltar: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        final atualizar = find.byTooltip('Atualizar carteira');
        final sessao = find.widgetWithText(TextButton, logado ? 'Ana' : 'Login');
        final voltar = tester.getRect(find.byIcon(Icons.arrow_back));
        final carteira = tester.getRect(
          find.byIcon(Icons.account_balance_wallet_rounded),
        );
        final titulo = tester.getRect(find.text('Minha Carteira'));
        expect(voltar.right, lessThan(carteira.left));
        expect(carteira.right, lessThan(titulo.left));
        expect(titulo.right, lessThan(tester.getRect(atualizar).left));
        expect(
          tester.getRect(atualizar).right,
          lessThanOrEqualTo(tester.getRect(sessao).left),
        );
        expect(tester.getRect(sessao).right, closeTo(320, 8));
        expect(tester.takeException(), isNull);

        await tester.tap(atualizar);
        await tester.pumpAndSettle();
        expect(atualizacoes, 2);

        await tester.tap(sessao);
        if (logado) {
          expect(MainNavigationController.telaInterna.value, isA<PerfilScreen>());
        } else {
          await tester.pumpAndSettle();
          expect(find.byType(LoginScreen), findsOneWidget);
        }
      },
    );
  }
}
