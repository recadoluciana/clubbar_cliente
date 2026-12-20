import 'dart:convert';

import 'package:clubbar_cliente/screens/home/home_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Home mostra banner e atualiza o estabelecimento ao navegar', (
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
            'urlaudioevento': 'https://example.com/audio.mp3',
            'atracoes': [
              {'atracao_id': 1, 'nmatracao': 'Banda Teste'},
            ],
          },
          {
            'evento_id': 6,
            'loja_id': 8,
            'nmtituloevento': 'Outro evento',
            'dtinicioevento': '2099-12-31T21:00:00',
            'nmloja': 'Outro bar',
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
      final pagina = find.byType(PageView);
      expect(tester.getSize(pagina).height, 210);
      expect(find.text('Festa de teste com título comprido'), findsNothing);
      final nomeLoja = find.text('Bar');
      expect(nomeLoja, findsOneWidget);
      expect(
        tester.getBottomLeft(nomeLoja).dy,
        lessThanOrEqualTo(tester.getTopLeft(pagina).dy),
      );
      expect(tester.getTopRight(nomeLoja).dx, closeTo(320 - 14 - 10, 1));
      final anterior = find.bySemanticsLabel('Evento anterior');
      final proximo = find.bySemanticsLabel('Próximo evento');
      expect(
        tester.getCenter(anterior).dy,
        closeTo(tester.getCenter(pagina).dy, 1),
      );
      expect(
        tester.getCenter(proximo).dy,
        closeTo(tester.getCenter(pagina).dy, 1),
      );
      expect(
        tester.getCenter(anterior).dx,
        lessThan(tester.getCenter(proximo).dx),
      );
      final som = find.byTooltip('Ativar som dos eventos');
      expect(
        tester.getCenter(som).dx,
        greaterThan(tester.getCenter(pagina).dx),
      );
      await tester.tap(proximo);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final outraLoja = find.text('Outro bar');
      expect(outraLoja, findsOneWidget);
      expect(tester.getTopRight(outraLoja).dx, closeTo(320 - 14 - 10, 1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
