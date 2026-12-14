import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/detalhe_evento/detalhe_evento_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('link de evento encerrado não exibe detalhes nem ações', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 1});
    final client = MockClient((request) async {
      final Object resposta = request.url.path == '/eventos/10'
          ? {
              'evento_id': 10,
              'nmtituloevento': 'Evento de teste',
              'dtinicioevento': '2020-01-01T13:00:00',
              'dtfimevento': '2020-01-01T23:00:00',
              'statusevento': 'ATIVO',
            }
          : [];
      return http.Response(jsonEncode(resposta), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        home: DetalheEventoScreen(
          eventoId: 10,
          loja: Loja.fromJson({'loja_id': 5, 'organizacao_id': 1, 'nmloja': 'Casa'}),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Este evento já terminou e não está mais disponível.'), findsOneWidget);
      expect(find.text('Evento de teste'), findsNothing);
      expect(find.text('Comprar ingresso'), findsNothing);
      expect(find.text('Resgatar cortesia'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
