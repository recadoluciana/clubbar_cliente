import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/detalhe_loja/detalhe_loja_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/pagamento_sucesso_screen.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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
        expect(find.text('Pagamento realizado com sucesso'), findsOneWidget);
        expect(find.text('Voltar ao cardápio'), ingresso ? findsNothing : findsOneWidget);
        expect(find.text('Sim, ver cardápio'), ingresso ? findsOneWidget : findsNothing);
        expect(find.text('Não, voltar para a loja'), ingresso ? findsOneWidget : findsNothing);
        expect(find.text('Deseja conhecer nossa lista de produtos à venda para este evento/bar?'), ingresso ? findsOneWidget : findsNothing);
        final opcao = find.text(!ingresso ? 'Voltar ao cardápio' : verCardapio ? 'Sim, ver cardápio' : 'Não, voltar para a loja');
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
