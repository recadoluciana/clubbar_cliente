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
    tester.view.physicalSize = const Size(500, 1200);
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
        resposta = {'cardapio_id': 10, 'vendas_habilitadas': true, 'categorias': [
          {'categoria_id': 1, 'nmcategoria': 'Mini porções', 'itens': [
            {'produto_id': 1, 'cardapioitem_id': 11, 'categoria_id': 1, 'loja_id': 8,
             'organizacao_id': 6, 'nmproduto': 'Pastel', 'sitproduto': 'ATIVO', 'vrprecoprod': 33.0},
            {'produto_id': 2, 'cardapioitem_id': 12, 'categoria_id': 1, 'loja_id': 8,
             'organizacao_id': 6, 'nmproduto': 'Coxinha', 'sitproduto': 'ATIVO', 'vrprecoprod': 22.0},
          ]}
        ]};
      } else if (path.endsWith('/grupos/lojas/8/ativas')) {
        resposta = [{'grupo_id': 5, 'nome': 'Campanha Mini', 'inicio': '2020-01-01T00:00:00',
          'urlimagem': '/uploads/campanhas/8/test.png', 'itens': [
          {'produto_id': 1, 'grupoitem_id': 6, 'preco_promocional': 25},
          {'produto_id': 2, 'grupoitem_id': 7, 'preco_promocional': null},
        ]}];
      } else if (path.endsWith('/ofertas')) {
        resposta = [{'produto_id': 1, 'tipo': 'PERCENTUAL', 'campanha_id': 48, 'percentual_desconto': 10}];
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
      expect(find.text('Pastel'), findsNWidgets(2));
      expect(find.text('Coxinha'), findsOneWidget);
      expect(find.text('Campanha Mini'), findsNWidgets(2));
      expect(find.byWidgetPredicate((widget) => widget is Image &&
          widget.image is NetworkImage &&
          (widget.image as NetworkImage).url.endsWith('/uploads/campanhas/8/test.png')), findsNWidgets(2));
      expect(find.text('Promoção: ${ValueFormatters.moeda(25)}'), findsOneWidget);
      expect(find.text('Promoção: ${ValueFormatters.moeda(29.7)}'), findsOneWidget);
      final card = find.ancestor(of: find.text('Promoção: ${ValueFormatters.moeda(25)}'), matching: find.byType(Material)).first;
      await tester.tap(find.descendant(of: card, matching: find.widgetWithText(ElevatedButton, 'Comprar')));
      await tester.pumpAndSettle();
      expect(envios.single['grupoitem_id'], 6);
      expect(envios.single['campanha_id'], isNull);
      final segundoCard = find.ancestor(of: find.text('Coxinha'), matching: find.byType(Material)).first;
      await tester.tap(find.descendant(of: segundoCard, matching: find.widgetWithText(ElevatedButton, 'Comprar')));
      await tester.pumpAndSettle();
      expect(envios.last['grupoitem_id'], 7);
      await tester.tap(find.text('Mini porções'));
      await tester.pumpAndSettle();
      expect(find.text(ValueFormatters.moeda(33)), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      MainNavigationController.limparTelasInternas();
    }, () => client);
  });
}
