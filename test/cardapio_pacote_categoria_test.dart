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
  testWidgets('Xeque Mate: pacote nas ofertas e avulso na categoria e na busca', (tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'cliente_id': 2});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final envios = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      Object resposta = <String, dynamic>{};
      if (request.url.path.endsWith('/cardapio-publicado')) {
        resposta = {'cardapio_id': 10, 'vendas_habilitadas': true, 'validade_padrao_fichas_dias': 90, 'categorias': [
          {'categoria_id': 1, 'nmcategoria': 'Bebidas', 'itens': [
            {'produto_id': 10, 'cardapioitem_id': 11, 'categoria_id': 1, 'loja_id': 8,
             'organizacao_id': 6, 'nmproduto': 'Xeque Mate', 'sitproduto': 'ATIVO', 'vrprecoprod': 25.0}
          ]}
        ]};
      } else if (request.url.path.endsWith('/ofertas')) {
        resposta = [{'produto_id': 10, 'tipo': 'PACOTE', 'campanha_id': 42, 'qtitenspacote': 5, 'vrpacote': 99.50,
          'mostrar_fim_cardapio': true, 'dthrfim': '2027-01-07T12:00:00'}];
      } else if (request.url.path == '/carrinho/adicionar') {
        envios.add(Map<String, dynamic>.from(jsonDecode(request.body)));
      } else if (request.url.path == '/entregas/pendentes') {
        resposta = [];
      } else if (request.url.path == '/carrinho/itens') {
        resposta = {'itens': []};
      } else if (request.url.path == '/carrinho/qtde_itens_geral') {
        resposta = {'qt_total': 0};
      }
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: ProdutosLojaScreen(
        loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Oh! Madalena'}),
      )));
      await tester.pumpAndSettle();
      expect(find.text('5 unidades - ${ValueFormatters.moeda(99.5)}'), findsNothing);
      await tester.tap(find.text('Xeque Mate'));
      await tester.pumpAndSettle();
      expect(find.text('5 unidades - ${ValueFormatters.moeda(99.5)}'), findsOneWidget);
      expect(find.text('Você terá 90 dias após a compra para consumir.'), findsNothing);
      final botaoPromocao = find.text('Comprar promoção');
      final validadeQr = find.text('QR Code válido por 90 dias\napós a compra');
      expect(validadeQr, findsOneWidget);
      expect(tester.getTopLeft(validadeQr).dy, greaterThan(tester.getBottomLeft(botaoPromocao).dy));
      expect(find.text('Promoção válida até 07/01/2027, 12:00'), findsOneWidget);
      await tester.tap(find.text('Comprar promoção'));
      await tester.pumpAndSettle();
      expect(envios.last['campanha_id'], 42);
      await tester.tap(find.text('Bebidas'));
      await tester.pumpAndSettle();
      expect(find.text(ValueFormatters.moeda(25)), findsOneWidget);
      expect(find.text('Comprar promoção'), findsNothing);
      final precoAvulso = tester.getRect(find.text(ValueFormatters.moeda(25)));
      final aumentar = tester.getRect(find.byTooltip('Aumentar quantidade'));
      expect(aumentar.center.dy, closeTo(precoAvulso.center.dy, 3));
      expect(aumentar.left, greaterThan(precoAvulso.right));
      await tester.tap(find.widgetWithText(ElevatedButton, 'Comprar'));
      await tester.pumpAndSettle();
      expect(envios.last['preco_normal'], isTrue);
      expect(envios.last['campanha_id'], isNull);
      await tester.enterText(find.byType(TextField), 'Xeque');
      await tester.pumpAndSettle();
      expect(find.text('Xeque Mate'), findsNWidgets(2));
      expect(find.text(ValueFormatters.moeda(25)), findsOneWidget);
      expect(find.text('5 unidades - ${ValueFormatters.moeda(99.5)}'), findsOneWidget);
      final cardBuscaPromocional = find.ancestor(
        of: find.text('5 unidades - ${ValueFormatters.moeda(99.5)}'),
        matching: find.byType(Material),
      ).first;
      expect(find.descendant(of: cardBuscaPromocional, matching: find.text('QR Code válido por 90 dias\napós a compra')), findsOneWidget);
      expect(find.descendant(of: cardBuscaPromocional, matching: find.text('Você terá 90 dias após a compra para consumir.')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
