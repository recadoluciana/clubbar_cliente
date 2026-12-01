import 'package:clubbar_cliente/models/evento.dart';
import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/cortesias/cortesias_disponiveis_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  testWidgets('identifica cortesias de ingresso e produto', (tester) async {
    await initializeDateFormatting('pt_BR');
    final evento = Evento(id: 1, titulo: 'Evento', data: '2026-12-13T13:00:00', local: '', bannerUrl: '', lojaId: 1, organizacaoId: 1, nomeLoja: 'Produtora');
    final loja = Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Copo a Copo'});
    await tester.pumpWidget(MaterialApp(home: CortesiasDisponiveisScreen(eventos: [evento], lojas: [loja])));
    expect(find.text('Ingresso cortesia disponível'), findsOneWidget);
    expect(find.text('Produto cortesia disponível'), findsOneWidget);
    expect(find.text('Escolha seu convite gratuito'), findsNothing);
    expect(find.text('Copo a Copo'), findsOneWidget);
  });
}
