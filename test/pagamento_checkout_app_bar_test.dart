import 'package:clubbar_cliente/widgets/pagamento_checkout_app_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('barra de cartão mostra o estabelecimento e atualiza o prazo', (tester) async {
    final tempo = ValueNotifier(const Duration(minutes: 8, seconds: 42));
    addTearDown(tempo.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      appBar: PagamentoCheckoutAppBar(nomeLoja: 'Forró do X', tempoReserva: tempo),
    )));
    expect(find.text('Pagamento - Forró do X'), findsOneWidget);
    expect(find.text('08:42'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    tempo.value = const Duration(minutes: 7, seconds: 41);
    await tester.pump();
    expect(find.text('07:41'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('barra sem reserva não exibe cronômetro', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      appBar: PagamentoCheckoutAppBar(nomeLoja: 'Loja'),
    )));
    expect(find.text('Pagamento - Loja'), findsOneWidget);
    expect(find.byIcon(Icons.timer_outlined), findsNothing);
  });
}
