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
  for (final largura in [320.0, 500.0]) {
    testWidgets('produtos em duas colunas com compra em $largura pixels', (tester) async {
      tester.view.physicalSize = Size(largura, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'cliente_id': 2});
      const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
      final envios = <Map<String, dynamic>>[];
      final cliente = MockClient((request) async {
        final path = request.url.path;
        Object resposta = <String, dynamic>{};
        if (path.endsWith('/cardapio-publicado')) {
          resposta = {'cardapio_id': 10, 'vendas_habilitadas': true, 'categorias': [
            {'categoria_id': 1, 'nmcategoria': 'Bebidas', 'itens': [
              {
                'produto_id': 101,
                'cardapioitem_id': 11,
                'categoria_id': 1,
                'loja_id': 8,
                'organizacao_id': 6,
                'nmproduto': 'Suco de laranja',
                'dsproduto': 'Suco feito com laranjas',
                'sitproduto': 'ATIVO',
                'vrprecoprod': 12.0,
                'urlfotoproduto': 'https://example.invalid/suco.png',
              },
              {'produto_id': 102, 'cardapioitem_id': 12, 'categoria_id': 1, 'loja_id': 8, 'organizacao_id': 6, 'nmproduto': 'Água mineral', 'dsproduto': 'Sem gás', 'sitproduto': 'ATIVO', 'vrprecoprod': 8.0},
            ]},
          ]};
        } else if (path.endsWith('/ofertas') || path == '/entregas/pendentes') {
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
        await tester.pumpWidget(MaterialApp(home: ProdutosLojaScreen(
          loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Loja teste'}),
        )));
        await tester.pumpAndSettle();
        final primeiro = tester.getRect(find.text('Suco de laranja'));
        final segundo = tester.getRect(find.text('Água mineral'));
        expect(primeiro.top, segundo.top);
        expect(primeiro.left, lessThan(segundo.left));
        expect(find.text('Suco feito com laranjas'), findsOneWidget);
        expect(find.text('Sem gás'), findsOneWidget);
        expect(find.text(ValueFormatters.moeda(12)), findsOneWidget);
        expect(find.text(ValueFormatters.moeda(8)), findsOneWidget);
        final foto = tester.widget<Image>(
          find.byWidgetPredicate(
            (widget) => widget is Image &&
                widget.image is NetworkImage &&
                (widget.image as NetworkImage).url.endsWith('/suco.png'),
          ),
        );
        expect(foto.fit, BoxFit.contain);
        expect(find.widgetWithText(ElevatedButton, 'Comprar'), findsNWidgets(2));
        await tester.tap(find.byTooltip('Aumentar quantidade').first);
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Comprar').first);
        await tester.pumpAndSettle();
        expect(envios.single['qt'], 2);
        expect(envios.single['ignorar_beneficio_automatico'], true);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => cliente);
    });
  }
}
