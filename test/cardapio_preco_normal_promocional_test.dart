import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/utils/value_formatters.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('compra normal e promocional têm preços e condições separados', (tester) async {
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
      final path = request.url.path;
      Object resposta = <String, dynamic>{};
      if (path.endsWith('/cardapio-publicado')) {
        resposta = {'cardapio_id': 10, 'vendas_habilitadas': true, 'validade_padrao_fichas_dias': 90, 'categorias': [
          {'categoria_id': 1, 'nmcategoria': 'Caipirinhas', 'nmcategoria_en': 'Caipirinha cocktails', 'itens': [
            {'produto_id': 520, 'cardapioitem_id': 11, 'categoria_id': 1,
             'loja_id': 8, 'organizacao_id': 6, 'nmproduto': 'Caipirinha - cachaça - limão',
             'dsproduto': 'Caipirinha de cachaça com limão. Consulte as opções de frutas e os acréscimos disponíveis para preparar sua bebida.',
             'sitproduto': 'ATIVO', 'vrprecoprod': 28.0}
          ]}
        ]};
      } else if (path.endsWith('/ofertas')) {
        resposta = [
          {'produto_id': 520, 'tipo': 'PERCENTUAL', 'campanha_id': 48,
           'percentual_desconto': 28.93, 'consumo_inicio': '17:00',
           'consumo_fim': '20:00', 'consumo_dias': [4]}
        ];
      } else if (path == '/carrinho/adicionar') {
        envios.add(Map<String, dynamic>.from(jsonDecode(request.body)));
      } else if (path == '/entregas/pendentes') {
        resposta = [];
      } else if (path == '/carrinho/itens') {
        resposta = {'carrinho_id': 5, 'itens': []};
      } else if (path == '/carrinho/qtde_itens_geral') {
        resposta = {'qt_total': 0};
      }
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      MainNavigationController.limparTelasInternas();
      MainNavigationController.abrirTela(ProdutosLojaScreen(
        loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Oh! Madalena'}),
      ));
      await tester.pumpWidget(const MaterialApp(home: MainNavigationScreen()));
      await tester.pumpAndSettle();
      final condicao = find.text('Retirada apenas às quintas-feiras, das 17:00 às 20:00');
      await tester.enterText(find.byType(TextField), 'cai');
      await tester.pumpAndSettle();
      expect(find.text('Caipirinha - cachaça - limão'), findsNWidgets(2));
      expect(find.text(ValueFormatters.moeda(28)), findsOneWidget);
      expect(find.text(ValueFormatters.moeda(19.90)), findsOneWidget);
      expect(condicao, findsOneWidget);
      expect(tester.widget<Text>(condicao).style?.fontWeight, FontWeight.w600);
      expect(find.text('Você terá 90 dias após a compra para consumir.'), findsNothing);
      final botoesBusca = find.widgetWithText(ElevatedButton, 'Comprar');
      expect(botoesBusca, findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Comprar promoção'), findsOneWidget);
      final quantidadesBusca = find.byTooltip('Aumentar quantidade');
      expect(quantidadesBusca, findsNWidgets(2));
      await tester.tap(quantidadesBusca.first);
      await tester.pump();
      await tester.tap(botoesBusca.last);
      await tester.pumpAndSettle();
      expect(envios.single['campanha_id'], isNull);
      expect(envios.single['ignorar_beneficio_automatico'], true);
      expect(envios.single['qt'], 1);
      envios.clear();
      await tester.tap(find.byTooltip('Limpar pesquisa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Caipirinha - cachaça - limão'));
      await tester.pumpAndSettle();
      expect(find.text('Leia mais...'), findsOneWidget);
      await tester.tap(find.text('Leia mais...'));
      await tester.pumpAndSettle();
      expect(find.text('Ler menos'), findsOneWidget);
      expect(tester.widget<Text>(find.textContaining('Consulte as opções')).maxLines, isNull);
      await tester.tap(find.text('Ler menos'));
      await tester.pumpAndSettle();
      expect(find.text('Leia mais...'), findsOneWidget);
      expect(condicao, findsOneWidget);
      expect(find.text('Você terá 90 dias após a compra para consumir.'), findsNothing);
      final precoPromocional = find.text(ValueFormatters.moeda(19.90));
      expect(precoPromocional, findsOneWidget);
      final quantidade = find.byTooltip('Aumentar quantidade');
      expect(tester.getCenter(precoPromocional).dy, closeTo(tester.getCenter(quantidade).dy, 12));
      expect(tester.getCenter(quantidade).dx, greaterThan(tester.getCenter(precoPromocional).dx));
      final botaoPromocao = find.widgetWithText(ElevatedButton, 'Comprar promoção');
      expect(tester.getSize(botaoPromocao).width, greaterThan(250));
      expect(find.text('QR Code válido por 90 dias\napós a compra'), findsOneWidget);
      expect(tester.getTopLeft(condicao).dy, lessThan(tester.getTopLeft(find.text('QR Code válido por 90 dias\napós a compra')).dy));
      await tester.tap(botaoPromocao);
      await tester.pumpAndSettle();
      expect(envios.single['campanha_id'], 48);
      expect(envios.single['ignorar_beneficio_automatico'], false);
      await tester.tap(find.text('Caipirinhas'));
      await tester.pumpAndSettle();
      expect(condicao, findsNothing);
      expect(find.text(ValueFormatters.moeda(28)), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'cai');
      await tester.pumpAndSettle();
      expect(find.text(ValueFormatters.moeda(28)), findsOneWidget);
      expect(find.text(ValueFormatters.moeda(19.90)), findsOneWidget);
      await tester.tap(find.byTooltip('Limpar pesquisa'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Comprar'));
      await tester.pumpAndSettle();
      expect(envios.last['campanha_id'], isNull);
      expect(envios.last['ignorar_beneficio_automatico'], true);
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Caipirinha cocktails'), findsOneWidget);
      expect(find.text('Caipirinhas'), findsNothing);
      await tester.tap(find.text('Português'));
      await tester.pumpAndSettle();
      expect(find.text('Caipirinhas'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      MainNavigationController.limparTelasInternas();
    }, () => client);
  });
}
