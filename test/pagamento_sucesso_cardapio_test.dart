import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/detalhe_loja/detalhe_loja_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/pagamento_sucesso_screen.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/widgets/confetes_celebracao.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('ingresso avulso não oferece cashback ou cardápio sem loja', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: PagamentoSucessoScreen(
      oferecerCardapio: true, cashbackGerado: 1,
    )));
    await tester.pump();
    expect(find.text('Compra realizada com sucesso!'), findsOneWidget);
    expect(find.text('Ingresso(s) disponível(is) em sua carteira.'), findsOneWidget);
    expect(find.textContaining('cashback'), findsNothing);
    expect(find.text('Sim, ver cardápio'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Carteira'), findsOneWidget);
    expect(find.text('Cora responde'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final (ingresso, cortesia) in [(true, true), (false, true), (true, false), (false, false)]) {
    testWidgets('mesma celebração para ingresso=$ingresso cortesia=$cortesia', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(MaterialApp(home: PagamentoSucessoScreen(
        lojaDestino: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Loja teste'}),
        oferecerCardapio: ingresso,
        resgateCortesia: cortesia,
      )));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ConfetesCelebracao), findsOneWidget);
      expect(find.text('🎉'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.text('Carteira'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Cora responde'), findsOneWidget);
      expect(find.text(cortesia ? 'Resgate realizado com sucesso!' : 'Compra realizada com sucesso!'), findsOneWidget);
      expect(find.text(cortesia
          ? ingresso ? 'Ingresso disponível em sua carteira.' : 'Produto disponível em sua carteira.'
          : ingresso ? 'Ingresso(s) disponível(is) em sua carteira.' : 'Produto(s) disponível(is) em sua carteira.'), findsOneWidget);
      expect(find.text('Voltar à loja'), ingresso ? findsNothing : findsOneWidget);
      expect(find.text('Não, voltar à loja'), ingresso ? findsOneWidget : findsNothing);
      if (ingresso && cortesia) {
        expect(find.text('Deseja ver a lista de produtos à venda e eventuais promoções e cortesias nesta loja?'), findsOneWidget);
        expect(find.text('Sim, ver cardápio'), findsOneWidget);
      }
      expect(find.byWidgetPredicate((widget) => widget is CustomPaint && widget.painter is ConfetesPainter), findsOneWidget);
      await tester.tap(find.text('Carteira'));
      expect(MainNavigationController.abaIndex.value, 2);
      expect(MainNavigationController.telaInterna.value, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      MainNavigationController.irParaHome();
    });
  }

  for (final cortesia in [true, false]) {
    testWidgets('cashback só aparece em compra (cortesia: $cortesia)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(MaterialApp(home: PagamentoSucessoScreen(
        lojaDestino: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Loja teste'}),
        oferecerCardapio: false,
        resgateCortesia: cortesia,
        cashbackGerado: 0.30,
      )));
      await tester.pump();
      expect(find.textContaining('Você ganhou R\$ 0,30 de cashback'), cortesia ? findsNothing : findsOneWidget);
      if (!cortesia) {
        expect(find.textContaining('para usar nas próximas compras nesta loja'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  for (final caso in ['produto', 'ingresso_cardapio', 'ingresso_loja']) {
    testWidgets('pagamento concluído: $caso', (tester) async {
      final ingresso = caso != 'produto';
      final verCardapio = caso != 'ingresso_loja';
      SharedPreferences.setMockInitialValues({});
      MainNavigationController.limparTelasInternas();
      addTearDown(MainNavigationController.limparTelasInternas);
      final loja = Loja.fromJson({
        'loja_id': 2,
        'organizacao_id': 1,
        'nmloja': 'Loja teste',
      });
      final cliente = MockClient((_) async => http.Response(
        jsonEncode(<String, dynamic>{}),
        200,
        headers: {'content-type': 'application/json'},
      ));
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          home: PagamentoSucessoScreen(lojaDestino: loja, oferecerCardapio: ingresso),
        ));
        await tester.pump();
        expect(find.text('Compra realizada com sucesso!'), findsOneWidget);
        expect(find.text('Voltar ao cardápio'), ingresso ? findsNothing : findsOneWidget);
        expect(find.text('Sim, ver cardápio'), ingresso ? findsOneWidget : findsNothing);
        expect(find.text('Não, voltar à loja'), ingresso ? findsOneWidget : findsNothing);
        expect(find.text('Deseja ver a lista de produtos à venda e eventuais promoções e cortesias nesta loja/evento?'), ingresso ? findsOneWidget : findsNothing);
        expect(find.text('Deseja ver a lista de produtos à venda e eventuais promoções e cortesias nesta loja?'), findsNothing);
        final opcao = find.text(!ingresso ? 'Voltar ao cardápio' : verCardapio ? 'Sim, ver cardápio' : 'Não, voltar à loja');
        await tester.ensureVisible(opcao);
        await tester.pump();
        await tester.tap(opcao);
        expect(
          MainNavigationController.telaInterna.value,
          verCardapio ? isA<ProdutosLojaScreen>() : isA<DetalheLojaScreen>(),
        );
        if (verCardapio) {
          MainNavigationController.fecharTelaInterna();
          expect(MainNavigationController.telaInterna.value, isA<DetalheLojaScreen>());
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => cliente);
    });
  }
}
