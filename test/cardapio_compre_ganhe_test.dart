import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('compra promocional fica separada da compra normal', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 2});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final envios = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      final path = request.url.path;
      Object resposta = <String, dynamic>{};
      if (path.endsWith('/cardapio-publicado')) {
        resposta = {'cardapio_id': 10, 'vendas_habilitadas': true, 'categorias': [
          {'categoria_id': 1, 'nmcategoria': 'Cervejas', 'itens': [
            {'produto_id': 10, 'cardapioitem_id': 11, 'categoria_id': 1,
              'loja_id': 8, 'organizacao_id': 6, 'nmproduto': 'Heineken',
              'sitproduto': 'ATIVO', 'vrprecoprod': 15.0}
          ]}
        ]};
      } else if (path.endsWith('/ofertas')) {
        resposta = [{'produto_id': 10, 'tipo': 'COMPRE_GANHE', 'campanha_id': 45,
          'produto_brinde_id': 10, 'nmproduto_brinde': 'Heineken'}];
      } else if (path == '/carrinho/adicionar') {
        envios.add(Map<String, dynamic>.from(jsonDecode(request.body)));
      } else if (path == '/entregas/pendentes') {
        resposta = [];
      } else if (path == '/carrinho/itens') {
        resposta = {'itens': []};
      } else if (path == '/carrinho/qtde_itens_geral') {
        resposta = {'qt_total': 0};
      }
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: ProdutosLojaScreen(
        loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Copo a Copo'}),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Heineken'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ElevatedButton, 'Comprar'), findsNothing);
      expect(find.byTooltip('Aumentar quantidade'), findsOneWidget);
      expect(find.text('Tipo de benefício: Compre e ganhe'), findsNothing);
      expect(find.text('Compre 1 e ganhe outro'), findsOneWidget);
      final promocao = find.widgetWithText(ElevatedButton, 'Comprar promoção');
      expect(promocao, findsOneWidget);
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      await tester.tap(promocao);
      await tester.pumpAndSettle();
      expect(envios.single['campanha_id'], 45);
      expect(envios.single['qt'], 2);
      await tester.tap(find.text('Cervejas'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ElevatedButton, 'Comprar'), findsOneWidget);
      expect(find.byTooltip('Aumentar quantidade'), findsOneWidget);
      expect(find.text('Compre 1 e ganhe outro'), findsNothing);
      expect(find.text('Comprar promoção'), findsNothing);
    }, () => client);
  });
}
