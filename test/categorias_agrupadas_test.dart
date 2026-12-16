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
  testWidgets('abre grupos e seleciona categoria no celular', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final client = MockClient((request) async {
      Object resposta = {};
      if (request.url.path.endsWith('/cardapio-publicado')) {
        resposta = {'categorias': [
          for (final (i, nome) in ['Cervejas lata', 'Porções tradicionais', 'Diversos',
            'Sucos', 'Drinks', 'Lanches', 'Caldos', 'Vinho', 'Espetinhos', 'Refrigerantes'].indexed)
            {'categoria_id': i + 1, 'nmcategoria': nome, 'itens': [
              {'produto_id': i + 1, 'cardapioitem_id': i + 1, 'categoria_id': i + 1,
               'nmproduto': 'Produto ${i + 1}', 'sitproduto': 'ATIVO', 'vrprecoprod': 10}
            ]}
        ]};
      } else if (request.url.path.endsWith('/ofertas') || request.url.path == '/entregas/pendentes' || request.url.path.contains('/grupos/')) {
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
        loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Teste'}),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Conheça o cardápio'), findsOneWidget);
      expect(find.text('Produto 1'), findsOneWidget);
      expect(find.text('Produto 2'), findsOneWidget);
      expect(find.text('Produto 3'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Ver mais produtos'), 300,
        scrollable: find.descendant(of: find.byType(RefreshIndicator), matching: find.byType(Scrollable)).first);
      await tester.tap(find.text('Ver mais produtos'));
      await tester.pumpAndSettle();
      expect(find.text('Produto 10'), findsOneWidget);
      await tester.ensureVisible(find.text('Ver todas'));
      await tester.tap(find.text('Ver todas'));
      await tester.pumpAndSettle();
      expect(find.text('Cervejas'), findsOneWidget);
      expect(find.text('Comidas'), findsOneWidget);
      expect(find.text('Outros'), findsOneWidget);
      await tester.tap(find.text('Porções tradicionais').last);
      await tester.pumpAndSettle();
      expect(find.text('Produto 2'), findsOneWidget);
      expect(find.text('Produto 1'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
