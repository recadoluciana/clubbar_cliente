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
  testWidgets('compra promocional fica separada da compra normal', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'cliente_id': 2});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final envios = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      final path = request.url.path;
      Object resposta = <String, dynamic>{};
      if (path.endsWith('/cardapio-publicado')) {
        resposta = {'cardapio_id': 10, 'validade_padrao_fichas_dias': 90,
          'vendas_habilitadas': true, 'categorias': [
          {'categoria_id': 1, 'nmcategoria': 'Cervejas', 'itens': [
            {'produto_id': 10, 'cardapioitem_id': 11, 'categoria_id': 1,
              'loja_id': 8, 'organizacao_id': 6, 'nmproduto': 'Heineken',
              'sitproduto': 'ATIVO', 'vrprecoprod': 15.0}
          ]}
        ]};
      } else if (path.endsWith('/ofertas')) {
        resposta = [{'produto_id': 10, 'tipo': 'COMPRE_GANHE', 'nome': 'Double Heineken', 'campanha_id': 45,
          'validade_ticket_dias': 7, 'mostrar_fim_cardapio': true,
          'dthrfim': '2027-01-07T12:00:00', 'restantes': 2,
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
      expect(find.text('Compre 1 e ganhe outro'), findsOneWidget);
      expect(find.textContaining('90 dias'), findsNothing);
      await tester.tap(find.text('Double Heineken'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ElevatedButton, 'Comprar'), findsNothing);
      expect(find.byTooltip('Aumentar quantidade'), findsOneWidget);
      expect(find.text('Tipo de benefício: Compre e ganhe'), findsNothing);
      final beneficio = find.text('Compre 1 e ganhe outro');
      expect(beneficio, findsOneWidget);
      expect(tester.getTopLeft(beneficio).dy, greaterThan(tester.getBottomLeft(find.text('Double Heineken')).dy));
      expect(tester.getBottomLeft(beneficio).dy, lessThan(tester.getTopLeft(find.text('Heineken')).dy));
      final promocao = find.widgetWithText(ElevatedButton, 'Comprar promoção');
      expect(promocao, findsOneWidget);
      final validade = find.text('QR Code válido por 7 dias\napós a compra');
      expect(validade, findsOneWidget);
      expect(find.text('Você terá 7 dias após a compra para consumir.'), findsNothing);
      expect(tester.getTopLeft(validade).dy, greaterThan(tester.getBottomLeft(promocao).dy));
      expect(find.text('Promoção válida até 07/01/2027, 12:00'), findsOneWidget);
      expect(find.textContaining('restantes'), findsNothing);
      final preco = find.text(ValueFormatters.moeda(15));
      final aumentar = find.byTooltip('Aumentar quantidade');
      expect(tester.getCenter(preco).dy, closeTo(tester.getCenter(aumentar).dy, 3));
      expect(tester.getCenter(aumentar).dx, greaterThan(tester.getCenter(preco).dx));
      expect(tester.getSize(promocao).width, greaterThan(200));
      await tester.ensureVisible(promocao);
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      await tester.tap(promocao);
      await tester.pumpAndSettle();
      expect(envios.single['campanha_id'], 45);
      expect(envios.single['qt'], 2);
      await tester.ensureVisible(find.text('Cervejas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cervejas'));
      await tester.pumpAndSettle();
      expect(validade, findsNothing);
      expect(find.widgetWithText(ElevatedButton, 'Comprar'), findsOneWidget);
      expect(find.byTooltip('Aumentar quantidade'), findsOneWidget);
      expect(find.text('Compre 1 e ganhe outro'), findsNothing);
      expect(find.text('Comprar promoção'), findsNothing);
    }, () => client);
  });
}
