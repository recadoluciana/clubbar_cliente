import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('volta dos detalhes para a mesma categoria e posição, inclusive ao comprar', (tester) async {
    tester.view.physicalSize = const Size(600, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'cliente_id': 2});
    FlutterSecureStorage.setMockInitialValues({'access_token': 'token'});
    final itens = List.generate(12, (i) => {
      'produto_id': i + 1, 'cardapioitem_id': i + 1, 'categoria_id': 2,
      'nmproduto': 'Produto ${i + 1}', 'sitproduto': 'ATIVO', 'vrprecoprod': 10,
    });
    final cardapio = {'categorias': [
      {'categoria_id': 1, 'nmcategoria': 'Outros', 'itens': [
        {'produto_id': 99, 'categoria_id': 1, 'nmproduto': 'Outro', 'sitproduto': 'ATIVO', 'vrprecoprod': 10}
      ]},
      {'categoria_id': 2, 'nmcategoria': 'Bebidas', 'itens': itens},
    ]};
    var adicionado = false;
    final client = MockClient((request) async {
      Object resposta = {};
      if (request.url.path.endsWith('/cardapio-publicado')) {
        resposta = cardapio;
      } else if (request.url.path == '/lojas/dados_loja/8') {
        resposta = {'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Copo a Copo'};
      } else if (request.url.path.endsWith('/ofertas') || request.url.path == '/entregas/pendentes') {
        resposta = [];
      } else if (request.url.path == '/carrinho/adicionar') {
        adicionado = true;
      } else if (request.url.path == '/carrinho/itens') {
        resposta = {'itens': adicionado ? [{'qt': 1}] : []};
      } else if (request.url.path == '/carrinho/qtde_itens_geral') {
        resposta = {'qt_total': adicionado ? 1 : 0};
      }
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(0.8)),
        child: ProdutosLojaScreen(
          loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Copo a Copo'}),
        ),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bebidas'));
      await tester.pumpAndSettle();
      final lista = find.descendant(of: find.byType(RefreshIndicator), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.text('Produto 10'), 250, scrollable: lista);
      await tester.pumpAndSettle();
      final card = find.ancestor(of: find.text('Produto 10'), matching: find.byType(Material)).first;
      final imagem = find.descendant(of: card, matching: find.byIcon(Icons.fastfood_outlined));
      await tester.ensureVisible(imagem);
      await tester.pumpAndSettle();
      final antes = tester.getTopLeft(find.text('Produto 10')).dy;
      await tester.tap(imagem);
      await tester.pumpAndSettle();
      expect(find.text('Comprar 1'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Produto 10')).dy, closeTo(antes, 1));
      expect(find.text('Outro'), findsNothing);
      await tester.tap(find.descendant(of: find.ancestor(of: find.text('Produto 10'), matching: find.byType(Material)).first, matching: find.byIcon(Icons.fastfood_outlined)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comprar 1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(adicionado, isTrue);
      expect(tester.getTopLeft(find.text('Produto 10')).dy, closeTo(antes, 1));
      expect(find.text('Minha compra (1)'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
