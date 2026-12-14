import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/utils/value_formatters.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('oculta cortesia esgotada sem ocultar outra oferta ou o produto', (tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'cliente_id': 2});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));

    var restantes = 1;
    final client = MockClient((request) async {
      Object resposta = <String, dynamic>{};
      if (request.url.path.endsWith('/cardapio-publicado')) {
        resposta = {'cardapio_id': 10, 'vendas_habilitadas': true, 'categorias': [
          {'categoria_id': 1, 'nmcategoria': 'Cervejas', 'itens': [
            {'produto_id': 10, 'cardapioitem_id': 11, 'categoria_id': 1,
             'loja_id': 8, 'organizacao_id': 6, 'nmproduto': 'Original',
             'sitproduto': 'ATIVO', 'vrprecoprod': 21.0},
          ]},
        ]};
      } else if (request.url.path.endsWith('/ofertas')) {
        resposta = [
          {'produto_id': 10, 'tipo': 'CORTESIA', 'campanha_id': 1,
           'nmcampanha': 'Original cortesia', 'restantes': restantes,
           'disponivel_para_cliente': false},
          {'produto_id': 10, 'tipo': 'PACOTE', 'campanha_id': 2,
           'nmcampanha': 'Balde Original', 'qtitenspacote': 3, 'vrpacote': 50},
        ];
      } else if (request.url.path == '/entregas/pendentes') {
        resposta = [];
      } else if (request.url.path == '/carrinho/qtde_itens_geral') {
        resposta = {'qt_total': 0};
      }
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: ProdutosLojaScreen(
        loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Loja teste'}),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Original cortesia'), findsOneWidget);
      expect(find.text('Balde Original'), findsOneWidget);

      restantes = 0;
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(find.text('Original cortesia'), findsNothing);
      expect(find.text('Balde Original'), findsOneWidget);
      await tester.tap(find.text('Cervejas'));
      await tester.pumpAndSettle();
      expect(find.text('Original'), findsOneWidget);
      expect(find.text(ValueFormatters.moeda(21)), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
