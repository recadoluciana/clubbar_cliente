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
  for (final largura in [320.0, 390.0]) {
    testWidgets('navega pelas categorias em tela de $largura pixels', (tester) async {
      tester.view.physicalSize = Size(largura, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'cliente_id': 2});
      const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
      final categorias = List.generate(15, (i) => {
        'categoria_id': i + 1,
        'nmcategoria': 'Categoria ${i + 1}',
        'itens': [{
          'produto_id': i + 1,
          'cardapioitem_id': i + 1,
          'categoria_id': i + 1,
          'nmproduto': 'Produto ${i + 1}',
          'nmproduto_en': 'Product ${i + 1}',
          'dsproduto': 'Descrição ${i + 1}',
          'dsproduto_en': 'Description ${i + 1}',
          'sitproduto': 'ATIVO',
          'vrprecoprod': 10,
        }],
      });
      final client = MockClient((request) async {
        Object resposta = {};
        if (request.url.path.endsWith('/cardapio-publicado')) {
          resposta = {'categorias': categorias};
        } else if (request.url.path.endsWith('/ofertas')) {
          resposta = [{'produto_id': 1, 'tipo': 'PERCENTUAL', 'percentual_desconto': 10}];
        } else if (request.url.path == '/entregas/pendentes') {
          resposta = [];
        } else if (request.url.path == '/carrinho/itens') {
          resposta = {'itens': []};
        } else if (request.url.path == '/carrinho/qtde_itens_geral') {
          resposta = {'qt_total': 0};
        }
        return http.Response(jsonEncode(resposta), 200,
            headers: {'content-type': 'application/json'});
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(home: ProdutosLojaScreen(
          loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Copo a Copo'}),
        )));
        await tester.pumpAndSettle();
        expect(find.text('Produto 1'), findsOneWidget);
        await tester.tap(find.byTooltip('Idioma / Language'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('English'));
        await tester.pumpAndSettle();
        expect(find.text('Product 1'), findsOneWidget);
        expect(find.text('Description 1'), findsOneWidget);
        await tester.tap(find.byTooltip('Idioma / Language'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Português'));
        await tester.pumpAndSettle();
        expect(find.text('Produto 1'), findsOneWidget);
        final botaoCategorias = find.byTooltip('Ver todas as categorias');
        expect(find.text('Categorias'), findsNothing);
        expect(tester.getCenter(botaoCategorias).dx, greaterThan(largura - 60));
        await tester.tap(botaoCategorias);
        await tester.pumpAndSettle();
        expect(find.text('Todas as categorias'), findsOneWidget);
        final ultimaCategoria = find.descendant(
            of: find.byType(BottomSheet), matching: find.text('Categoria 15'));
        await tester.scrollUntilVisible(ultimaCategoria, 300,
            scrollable: find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first);
        await tester.tap(ultimaCategoria);
        await tester.pumpAndSettle();
        expect(find.text('Produto 15'), findsOneWidget);
        expect(find.text('Produto 1'), findsNothing);
        expect(tester.getRect(find.text('Categoria 15')).right, lessThanOrEqualTo(largura));
        await tester.tap(botaoCategorias);
        await tester.pumpAndSettle();
        await tester.tap(find.descendant(of: find.byType(BottomSheet),
            matching: find.text('Promoções/Cortesias')));
        await tester.pumpAndSettle();
        expect(find.text('Produto 1'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'Produto 1');
        await tester.pumpAndSettle();
        expect(find.text('Promoções/Cortesias'), findsNothing);
        expect(find.text('Categoria 1'), findsNothing);
        expect(find.descendant(of: find.byType(RefreshIndicator),
            matching: find.text('Produto 1')), findsOneWidget);
        expect(find.text('Produto 10'), findsOneWidget);
        await tester.tap(find.byTooltip('Limpar pesquisa'));
        await tester.pumpAndSettle();
        expect(find.text('Promoções/Cortesias'), findsOneWidget);
        expect(find.text('Produto 1'), findsOneWidget);
        expect(find.text('Produto 10'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }
}
