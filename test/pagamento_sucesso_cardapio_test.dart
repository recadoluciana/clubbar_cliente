import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/pagamento_sucesso_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/widgets/confetes_celebracao.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final (ingresso, cortesia) in [
    (true, true),
    (false, true),
    (true, false),
    (false, false),
  ]) {
    testWidgets(
      'abre carteira após sucesso: ingresso=$ingresso, cortesia=$cortesia',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        MainNavigationController.irParaHome();
        addTearDown(MainNavigationController.irParaHome);
        await tester.pumpWidget(
          MaterialApp(
            home: PagamentoSucessoScreen(
              lojaDestino: Loja.fromJson({
                'loja_id': 2,
                'organizacao_id': 1,
                'nmloja': 'Loja teste',
                'exibemensagemcompra': true,
              }),
              ingresso: ingresso,
              produtoResgatado: !ingresso && cortesia ? 'Água Mineral' : null,
              cashbackGerado: 1.50,
              resgateCortesia: cortesia,
            ),
          ),
        );
        await tester.pump();
        expect(
          find.text(
            cortesia
                ? 'Resgate realizado com sucesso!'
                : 'Compra realizada com sucesso!',
          ),
          findsOneWidget,
        );
        final mensagem = switch ((ingresso, cortesia)) {
          (true, true) => 'Ingresso disponível em sua carteira.',
          (false, true) => 'Produto Água Mineral disponível em sua carteira.',
          (true, false) => 'Ingresso(s) disponível(is) em sua carteira.',
          (false, false) => 'Produto(s) disponível(is) em sua carteira.',
        };
        expect(find.text(mensagem), findsOneWidget);
        expect(
          find.textContaining(RegExp(r'Você ganhou R\$\s+1,50 de cashback')),
          !ingresso && !cortesia ? findsOneWidget : findsNothing,
        );
        expect(find.text('Ir para carteira'), findsOneWidget);
        expect(find.text('Voltar à loja'), findsOneWidget);
        expect(find.text('Voltar ao cardápio'), findsNothing);
        expect(
          find.text('Ver cardápio'),
          ingresso ? findsOneWidget : findsNothing,
        );
        expect(find.byType(ConfetesCelebracao), findsOneWidget);
        await tester.tap(find.text('Ir para carteira'));
        expect(MainNavigationController.abaIndex.value, 2);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  for (final atendimentoFisico in [true, false]) {
    testWidgets('oculta cashback sem preferência ou sem estabelecimento', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        MaterialApp(
          home: PagamentoSucessoScreen(
            lojaDestino: Loja.fromJson({
              'loja_id': 2,
              'nmloja': 'Loja teste',
              'atendimentofisico': atendimentoFisico,
              'exibemensagemcompra': !atendimentoFisico,
            }),
            ingresso: !atendimentoFisico,
            cashbackGerado: 1.50,
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('cashback'), findsNothing);
      expect(find.text('Ver cardápio'), findsNothing);
      expect(
        find.text('Ir para Home'),
        atendimentoFisico ? findsNothing : findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('pagamento cancelado mantém opção de retorno', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(home: PagamentoSucessoScreen(sucesso: false)),
    );
    await tester.pump();
    expect(find.text('Pagamento cancelado pelo cliente'), findsOneWidget);
    expect(find.text('Ir para Home'), findsOneWidget);
    expect(find.text('Ir para carteira'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
