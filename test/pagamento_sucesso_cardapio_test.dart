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
              }),
              oferecerCardapio: ingresso,
              resgateCortesia: cortesia,
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Ver minha compra'), findsNWidgets(2));
        expect(find.text('Ver item comprado na sua carteira'), findsOneWidget);
        expect(find.text('Voltar para a loja'), findsNothing);
        expect(find.text('Voltar para cardápio'), findsNothing);
        expect(find.text('Sim, ver cardápio'), findsNothing);
        expect(find.byType(ConfetesCelebracao), findsOneWidget);
        await tester.tap(find.text('Ver item comprado na sua carteira'));
        expect(MainNavigationController.abaIndex.value, 2);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets('pagamento cancelado mantém opção de retorno', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(home: PagamentoSucessoScreen(sucesso: false)),
    );
    await tester.pump();
    expect(find.text('Pagamento cancelado pelo cliente'), findsOneWidget);
    expect(find.text('Ir para Home'), findsOneWidget);
    expect(find.text('Ver item comprado na sua carteira'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
