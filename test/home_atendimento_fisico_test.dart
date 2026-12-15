import 'dart:convert';

import 'package:clubbar_cliente/screens/home/home_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Home oculta produtora na lista, mantendo seu evento', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final client = MockClient((request) async {
      Object body = [];
      if (request.url.path == '/lojas/listar_todas_ativas') {
        body = [
          {'loja_id': 3, 'nmloja': 'Produtora Binatto', 'atendimentofisico': 'N'},
          {'loja_id': 4, 'nmloja': 'Bar teste', 'atendimentofisico': 'S'},
          {'loja_id': 5, 'nmloja': 'Bar legado'},
        ];
      } else if (request.url.path == '/campanhas-doacao/participantes') {
        body = {'participantes': []};
      } else if (request.url.path == '/eventos/proximos') {
        body = [
          {'evento_id': 5, 'loja_id': 3, 'nmtituloevento': 'Evento da produtora',
           'dtinicioevento': '2099-12-31T20:00:00', 'nmloja': 'Produtora Binatto'},
        ];
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Evento da produtora'), findsOneWidget);
      expect(find.text('Produtora Binatto'), findsNWidgets(2)); // dados do evento
      expect(find.text('Bar teste'), findsOneWidget);
      expect(find.text('Bar legado'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Binatto');
      await tester.pump();
      expect(find.text('Nenhum bar ou casa noturna encontrado.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
