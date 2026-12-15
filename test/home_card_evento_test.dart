import 'dart:convert';

import 'package:clubbar_cliente/screens/home/home_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Home mostra card compacto com cortesias do evento', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      canal,
      (_) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        canal,
        null,
      ),
    );
    final requisicoes = <Uri>[];
    final client = MockClient((request) async {
      requisicoes.add(request.url);
      final path = request.url.path;
      Object body = [];
      if (path == '/eventos/proximos') {
        body = [
          {
            'evento_id': 5,
            'loja_id': 7,
            'nmtituloevento': 'Festa de teste com título comprido',
            'dtinicioevento': '2099-12-31T20:00:00',
            'nmlocalevento': 'Casa',
            'nmloja': 'Bar',
            'atracoes': [{'atracao_id': 1, 'nmatracao': 'Banda Teste'}],
          },
        ];
      } else if (path == '/eventos/5/lotes') {
        body = [
          {
            'lote_id': 1,
            'evento_id': 5,
            'nmlote': 'Lote',
            'situacao': 'ATIVO',
            'qttotallote': 10,
            'qtvendidalote': 0,
            'precos': [
              {'tipopreco': 'CORTESIA', 'vrpreco': 0, 'situacao': 'ATIVO'},
            ],
          },
        ];
      } else if (path == '/lojas/7/cardapio-publicado') {
        body = {
          'cardapio_id': 11,
          'vendas_habilitadas': true,
          'categorias': [
            {
              'itens': [
                {'produto_id': 3, 'sitproduto': 'ATIVO', 'vrprecoprod': 5},
              ],
            },
          ],
        };
      } else if (path == '/beneficios-produtos/lojas/7/ofertas') {
        body = [
          {'produto_id': 3, 'tipo': 'CORTESIA', 'restantes': 4},
        ];
      }
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Festa de teste com título comprido'), findsOneWidget);
      expect(find.text('CORTESIA DE INGRESSO'), findsOneWidget);
      expect(find.text('CORTESIA DE PRODUTO'), findsOneWidget);
      expect(find.text('Banda Teste'), findsOneWidget);
      expect(find.descendant(of: find.byType(PageView), matching: find.text('Bar')), findsOneWidget);
      expect(tester.getTopLeft(find.text('Bar')).dy,
          lessThan(tester.getTopLeft(find.text('Festa de teste com título comprido')).dy));
      expect(tester.getTopRight(find.text('Bar')).dx,
          greaterThan(tester.getTopRight(find.text('Banda Teste')).dx));
      expect(tester.getTopLeft(find.text('Banda Teste')).dx,
          greaterThanOrEqualTo(tester.getTopLeft(find.text('Festa de teste com título comprido')).dx));
      expect(tester.getTopLeft(find.text('Banda Teste')).dy,
          greaterThan(tester.getTopLeft(find.text('CORTESIA DE PRODUTO')).dy));
      expect(requisicoes.any((url) => url.path == '/lojas/7/cardapio-publicado' && url.queryParameters['evento_id'] == '5'), isTrue);
      expect(requisicoes.any((url) => url.path == '/beneficios-produtos/lojas/7/ofertas' && url.queryParameters['cardapio_id'] == '11'), isTrue);
      final pagina = find.byType(PageView);
      expect(tester.getSize(pagina).height, 210);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
