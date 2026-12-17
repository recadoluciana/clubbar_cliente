import 'dart:convert';
import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/utils/value_formatters.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final tipo in ['PACOTE', 'PERCENTUAL', 'ROLETA']) {
    testWidgets('opções de $tipo enviam campanha apenas para promoção', (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'cliente_id': 1});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => 'token');
      final enviados = <Map<String, dynamic>>[];
      final giros = <Map<String, dynamic>>[];
      final confirmacoes = <Map<String, dynamic>>[];
      final descartados = <String>[];
      bool giroPendente = false;
      final cliente = MockClient((request) async {
        final path = request.url.path;
        Object data = <String, dynamic>{};
        if (path.endsWith('/cardapio-publicado')) {
          data = {'vendas_habilitadas': true, 'validade_padrao_fichas_dias': 90, 'categorias': [
            {'categoria_id': 1, 'nmcategoria': 'Bebidas', 'itens': [
              {'produto_id': 10, 'cardapioitem_id': 11, 'categoria_id': 1,
               'loja_id': 2, 'organizacao_id': 1, 'nmproduto': 'Produto teste',
               'dsproduto': 'Descrição longa do produto para verificar o limite de duas linhas no cardápio, incluindo detalhes adicionais e informações sobre o preparo da bebida.', 'sitproduto': 'ATIVO', 'vrprecoprod': 9.0}
            ]}
          ]};
        } else if (path.endsWith('/ofertas')) {
          data = [{'produto_id': 10, 'tipo': tipo, 'campanha_id': 42,
            'qtitenspacote': 3, 'vrpacote': 24, 'percentual_desconto': 10,
            'restantes': 99,
            if (tipo == 'ROLETA' && giroPendente) 'resultado_roleta': {'resgate_id': 1, 'percentual_desconto': 0}}];
        } else if (path == '/entregas/pendentes') {
          data = [];
        } else if (path == '/carrinho/itens') {
          data = {'itens': []};
        } else if (path == '/carrinho/qtde_itens_geral') {
          data = {'qt_total': 0};
        } else if (path == '/carrinho/adicionar') {
          enviados.add(Map<String, dynamic>.from(jsonDecode(request.body)));
        } else if (path == '/beneficios-produtos/42/sortear') {
          giros.add(Map<String, dynamic>.from(jsonDecode(request.body)));
          giroPendente = true;
          data = {'resgate_id': 1, 'percentual_desconto': 0};
        } else if (path.endsWith('/confirmar')) {
          confirmacoes.add({'path': path, ...jsonDecode(request.body) as Map});
        } else if (path.endsWith('/dispensar')) {
          descartados.add(path);
        } else if (path.endsWith('/girar-e-adicionar')) {
          fail('Girar não pode adicionar o produto.');
        }
        return http.Response(jsonEncode(data), 200, headers: {'content-type': 'application/json'});
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(home: ProdutosLojaScreen(
          loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste'}))));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Produto teste'));
        await tester.pumpAndSettle();
        expect(find.text('Produto teste'), findsOneWidget);
        final imagem = find.ancestor(
          of: find.byIcon(Icons.fastfood_outlined),
          matching: find.byType(AspectRatio),
        ).first;
        expect(tester.getSize(imagem).width / tester.getSize(imagem).height,
            closeTo(1.6, 0.01));
        final descricao = find.ancestor(of: find.text('Leia mais...'), matching: find.byType(Text)).first;
        expect(descricao, findsOneWidget);
        expect(find.text('Leia mais...'), findsOneWidget);
        expect(tester.getSize(descricao).height, greaterThan(12));
        expect(tester.getSize(descricao).height, lessThan(40));
        expect(tester.getBottomLeft(find.text('Leia mais...')).dy, lessThanOrEqualTo(tester.getBottomLeft(descricao).dy + 1));
        expect(tester.getTopLeft(descricao).dy, greaterThan(tester.getTopLeft(find.text('Produto teste')).dy));
        if (tipo == 'ROLETA') {
          expect(find.text('Você terá 90 dias após a compra para consumir.'), findsNothing);
          final validade = find.text('QR Code válido por 90 dias\napós a compra');
          expect(validade, findsOneWidget);
          expect(find.text('99 restantes'), findsNothing);
          final botao = find.widgetWithText(ElevatedButton, 'Comprar');
          expect(tester.widget<ElevatedButton>(botao).style!.backgroundColor!.resolve({}), Colors.green.shade700);
          expect(tester.getCenter(find.byTooltip('Aumentar quantidade')).dy, closeTo(tester.getCenter(find.text(ValueFormatters.moeda(9))).dy, 3));
          expect(tester.getTopLeft(validade).dy, greaterThan(tester.getBottomLeft(find.widgetWithText(ElevatedButton, 'Comprar')).dy));
          expect(find.bySemanticsLabel('Roleta de descontos'), findsWidgets);
          expect(tester.getTopLeft(find.text('Girar')).dy, lessThan(tester.getTopLeft(find.byIcon(Icons.fastfood_outlined)).dy));
          expect(tester.getTopLeft(find.text('Girar')).dx, greaterThan(tester.getTopLeft(find.text('Produto teste')).dx));
          const produto = {'cliente_id': 1, 'loja_id': 2, 'produto_id': 10, 'cardapioitem_id': 11};
          await tester.tap(find.text('Girar'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          expect(find.text('Girando…'), findsOneWidget);
          expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirmar')).onPressed, isNull);
          final roda = find.descendant(of: find.byType(AlertDialog), matching: find.byType(RotationTransition));
          final antes = tester.widget<RotationTransition>(roda).turns.value;
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.widget<RotationTransition>(roda).turns.value, greaterThan(antes));
          await tester.pump(const Duration(seconds: 3));
          await tester.pump();
          expect(find.text('Sem desconto neste giro'), findsOneWidget);
          await tester.tap(find.text('Cancelar'));
          await tester.pumpAndSettle();
          expect(find.text('Sem desconto'), findsOneWidget);
          await tester.tap(find.text('Sem desconto'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.text('Seu resultado para esta compra'), findsOneWidget);
          expect(find.text('Sem desconto neste giro'), findsOneWidget);
          await tester.tap(find.text('Confirmar'));
          await tester.pumpAndSettle();
          expect(giros, [produto]);
          expect(descartados, isEmpty);
          expect(confirmacoes, [
            {...produto, 'path': '/beneficios-produtos/42/premios/1/confirmar', 'preco_confirmado': '9.00'},
          ]);
          expect(enviados, isEmpty);
          await tester.pumpWidget(const SizedBox.shrink());
          return;
        }
        final amarelo = find.byWidgetPredicate((widget) => widget is DecoratedBox &&
          widget.decoration is BoxDecoration &&
          (widget.decoration as BoxDecoration).color == const Color(0xFFFFD166));
        if (tipo != 'PACOTE') {
        expect(tester.getCenter(find.byTooltip('Aumentar quantidade')).dy,
            lessThan(tester.getCenter(find.text('Comprar promoção')).dy));
        final quantidade = tester.getRect(find.byTooltip('Aumentar quantidade'));
        final adicionar = tester.getRect(find.widgetWithText(ElevatedButton, 'Comprar promoção'));
        expect(quantidade.top,
            greaterThan(tester.getCenter(find.byIcon(Icons.fastfood_outlined)).dy));
        expect(quantidade.center.dx, inInclusiveRange(adicionar.left, adicionar.right));
        }
        if (tipo == 'PACOTE') {
          final botaoVerde = find.widgetWithText(TextButton, 'Comprar promoção');
          expect(botaoVerde, findsOneWidget);
          expect(find.text('3 por ${ValueFormatters.moeda(24)}'), findsNothing);
          final precoNormal = find.text('${ValueFormatters.moeda(9)} por unidade');
          expect(precoNormal, findsOneWidget);
          expect(tester.widget<Text>(precoNormal).style!.decoration, TextDecoration.lineThrough);
          expect(find.text('3 unidades - ${ValueFormatters.moeda(24)}'), findsOneWidget);
          expect(find.text('99 restantes'), findsNothing);
          expect(tester.getTopLeft(precoNormal).dy,
              greaterThan(tester.getCenter(find.byIcon(Icons.fastfood_outlined)).dy));
          expect(tester.getTopLeft(precoNormal).dy,
              greaterThan(tester.getTopLeft(descricao).dy));
          expect(find.widgetWithText(ElevatedButton, 'Comprar'), findsNothing);
          expect(find.byTooltip('Aumentar quantidade'), findsNothing);
          await tester.tap(botaoVerde);
          await tester.pumpAndSettle();
          expect(enviados.last['campanha_id'], 42);
          expect(enviados.last['qt'], 1);
          ScaffoldMessenger.of(tester.element(find.text('Produto teste'))).hideCurrentSnackBar();
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Bebidas'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Bebidas'));
          await tester.pumpAndSettle();
          expect(find.text('Comprar promoção'), findsNothing);
          expect(find.text(ValueFormatters.moeda(9)), findsOneWidget);
          await tester.tap(find.byTooltip('Aumentar quantidade'));
          await tester.pump();
          await tester.tap(find.widgetWithText(ElevatedButton, 'Comprar'));
          await tester.pumpAndSettle();
          expect(enviados.last['campanha_id'], isNull);
          expect(enviados.last['preco_normal'], isTrue);
          expect(enviados.last['qt'], 2);
        } else {
          expect(amarelo, findsNothing);
          expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Comprar promoção'))
              .style!.backgroundColor!.resolve({}), Colors.green.shade700);
          final preco = find.text(ValueFormatters.moeda(8.1));
          expect(find.text('${ValueFormatters.moeda(9)} por unidade'), findsOneWidget);
          expect(preco, findsOneWidget);
          expect(tester.getTopLeft(preco).dy,
              greaterThan(tester.getTopLeft(descricao).dy));
          expect(find.text('Comprar promoção'), findsOneWidget);
          expect(tester.getCenter(find.byTooltip('Aumentar quantidade')).dy,
            lessThan(tester.getCenter(find.text('Comprar promoção')).dy));
          await tester.tap(find.byTooltip('Aumentar quantidade'));
          await tester.pump();
          await tester.tap(find.text('Comprar promoção'));
          await tester.pumpAndSettle();
          expect(enviados.last['campanha_id'], 42);
          expect(enviados.last['qt'], 2);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => cliente);
    });
  }
}
