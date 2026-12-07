import 'package:clubbar_cliente/screens/pagamento/cartao_salvo_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final usarSalvo in [false, true]) {
    testWidgets('exibe cartões e devolve a escolha $usarSalvo em tela pequena', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      bool? resposta;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
        TextButton(onPressed: () async {
          resposta = await showDialog<bool>(context: context, builder: (_) => const CartaoSalvoDialog(cartoes: [
            {'bandeira': 'visa', 'final': '1234'},
            {'bandeira': 'master', 'final': '9876'},
          ]));
        }, child: const Text('Abrir')),
      ))));
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('VISA •••• 1234'), findsOneWidget);
      expect(find.text('MASTER •••• 9876'), findsOneWidget);
      expect(find.text('Escolha um dos cartões salvos na próxima tela:'), findsOneWidget);
      await tester.tap(find.text(usarSalvo ? 'Usar cartão salvo' : 'Outro cartão'));
      await tester.pumpAndSettle();
      expect(resposta, usarSalvo);
      expect(tester.takeException(), isNull);
    });
  }
}
