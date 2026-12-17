import 'dart:convert';
import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/utils/value_formatters.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('campanha com produtos e preço próprio não acumula outra promoção', (tester) async {
    tester.view.physicalSize = const Size(320, 1200);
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
        resposta = {'cardapio_id': 10, 'validade_padrao_fichas_dias': 30,
          'vendas_habilitadas': true, 'categorias': [
          {'categoria_id': 1, 'nmcategoria': 'Mini porções', 'itens': [
            {'produto_id': 1, 'cardapioitem_id': 11, 'categoria_id': 1, 'loja_id': 8,
             'organizacao_id': 6, 'nmproduto': 'Pastel', 'sitproduto': 'ATIVO', 'vrprecoprod': 33.0},
            {'produto_id': 2, 'cardapioitem_id': 12, 'categoria_id': 1, 'loja_id': 8,
             'organizacao_id': 6, 'nmproduto': 'Coxinha', 'sitproduto': 'ATIVO', 'vrprecoprod': 22.0},
            {'produto_id': 3, 'cardapioitem_id': 13, 'categoria_id': 1, 'loja_id': 8,
             'organizacao_id': 6, 'nmproduto': 'Calabresa', 'sitproduto': 'ATIVO', 'vrprecoprod': 49.9,
             'tipodesconto': 'VALOR', 'vrdesconto': 5, 'vrprecofinal': 44.9, 'descontoativo': true},
            {'produto_id': 4, 'cardapioitem_id': 14, 'categoria_id': 1, 'loja_id': 8,
             'organizacao_id': 6, 'nmproduto': 'Batata', 'sitproduto': 'ATIVO', 'vrprecoprod': 39.9},
          ]}
        ]};
      } else if (path.endsWith('/grupos/lojas/8/ativas')) {
        resposta = [{'grupo_id': 5, 'nome': 'Campanha Mini', 'inicio': '2020-01-01T00:00:00', 'validade_ticket_dias': 14,
          'urlimagem': '/uploads/campanhas/8/test.png', 'itens': [
          {'produto_id': 1, 'grupoitem_id': 6, 'preco_promocional': 25},
          {'produto_id': 2, 'grupoitem_id': 7, 'preco_promocional': null},
          {'produto_id': 3, 'grupoitem_id': 8, 'preco_promocional': null},
        ]}];
      } else if (path.endsWith('/ofertas')) {
        resposta = [{'produto_id': 1, 'tipo': 'PERCENTUAL', 'campanha_id': 48, 'nmcampanha': 'Desconto Pastel', 'percentual_desconto': 10},
          {'produto_id': 4, 'tipo': 'VALOR', 'campanha_id': 49, 'nmcampanha': 'Desconto Batata', 'valor_desconto': 5}];
      } else if (path == '/entregas/pendentes') {
        resposta = [];
      } else if (path == '/carrinho/adicionar') {
        envios.add(Map<String, dynamic>.from(jsonDecode(request.body)));
      } else if (path == '/carrinho/itens') {
        resposta = {'carrinho_id': 5, 'itens': []};
      } else if (path == '/carrinho/qtde_itens_geral') {
        resposta = {'qt_total': 0};
      }
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      MainNavigationController.limparTelasInternas();
      MainNavigationController.abrirTela(ProdutosLojaScreen(loja: Loja.fromJson(
          {'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Oh! Madalena'})));
      await tester.pumpWidget(const MaterialApp(home: MainNavigationScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Pastel'), findsNothing);
      expect(find.text('Campanha Mini'), findsOneWidget);
      expect(find.text('Produtos em promoção'), findsNothing);
      expect(find.byWidgetPredicate((widget) => widget is Image &&
          widget.image is NetworkImage &&
          (widget.image as NetworkImage).url.endsWith('/uploads/campanhas/8/test.png')), findsOneWidget);
      await tester.tap(find.text('Campanha Mini'));
      await tester.pumpAndSettle();
      expect(find.text('Pastel'), findsOneWidget);
      expect(find.text('Coxinha'), findsOneWidget);
      expect(find.text('Você terá 30 dias após a compra para consumir.'), findsNothing);
      expect(find.text('QR Code válido por 14 dias\napós a compra'), findsNWidgets(3));
      final pastel = tester.getTopLeft(find.text('Pastel'));
      final coxinha = tester.getTopLeft(find.text('Coxinha'));
      expect(coxinha.dx, greaterThan(pastel.dx));
      expect(coxinha.dy, pastel.dy);
      expect(tester.takeException(), isNull);
      expect(find.text('Promoção: ${ValueFormatters.moeda(29.7)}'), findsNothing);
      expect(find.text('Calabresa'), findsOneWidget);
      expect(find.text('Promoção: ${ValueFormatters.moeda(44.9)}'), findsNothing);
      expect(find.text('Batata'), findsNothing);
      final card = find.ancestor(of: find.text('Pastel'), matching: find.byType(Material)).first;
      final comprar = find.descendant(of: card, matching: find.widgetWithText(ElevatedButton, 'Comprar promoção'));
      expect(tester.getSize(comprar).width, closeTo(tester.getSize(card).width - 24, 1));
      await tester.tap(comprar);
      await tester.pumpAndSettle();
      expect(envios.single['campanha_id'], isNull);
      expect(envios.single['grupoitem_id'], 6);
      final segundoCard = find.ancestor(of: find.text('Coxinha'), matching: find.byType(Material)).first;
      await tester.tap(find.descendant(of: segundoCard, matching: find.widgetWithText(ElevatedButton, 'Comprar promoção')));
      await tester.pumpAndSettle();
      expect(envios.last['grupoitem_id'], 7);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      final cardCalabresa = find.ancestor(of: find.text('Calabresa'), matching: find.byType(Material)).first;
      final comprarCalabresa = find.descendant(of: cardCalabresa, matching: find.widgetWithText(ElevatedButton, 'Comprar promoção'));
      await tester.ensureVisible(comprarCalabresa);
      await tester.pumpAndSettle();
      await tester.tap(comprarCalabresa);
      await tester.pumpAndSettle();
      expect(envios.last['produto_id'], 3);
      expect(envios.last['grupoitem_id'], 8);
      await tester.tap(find.byIcon(Icons.arrow_back).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desconto Pastel'));
      await tester.pumpAndSettle();
      expect(find.text(ValueFormatters.moeda(29.7)), findsOneWidget);
      expect(find.text('Coxinha'), findsNothing);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Comprar promoção'));
      await tester.pumpAndSettle();
      expect(envios.last['campanha_id'], 48);
      expect(envios.last['grupoitem_id'], isNull);
      await tester.tap(find.byIcon(Icons.arrow_back).first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Mini porções'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mini porções'));
      await tester.pumpAndSettle();
      expect(find.text(ValueFormatters.moeda(33)), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      MainNavigationController.limparTelasInternas();
    }, () => client);
  });
}
