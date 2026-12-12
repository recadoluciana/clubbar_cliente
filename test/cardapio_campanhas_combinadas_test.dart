import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/screens/carrinho/carrinho_screen.dart';
import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/utils/value_formatters.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final largura in [320.0, 500.0]) {
  testWidgets('as quatro campanhas ficam visíveis e independentes em $largura', (tester) async {
    final mesmoProduto = largura == 320.0;
    final textoCompreGanhe = mesmoProduto
        ? 'Compre 1 e ganhe outro'
        : 'Compre 1 e ganhe Chaveiro';
    tester.view.physicalSize = Size(largura, 1000);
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
          {'categoria_id': 1, 'nmcategoria': 'Bebidas', 'itens': [
            {'produto_id': 10, 'cardapioitem_id': 11, 'categoria_id': 1,
              'loja_id': 8, 'organizacao_id': 6, 'nmproduto': 'Chá gelado',
              'dsproduto': 'Chá refrescante', 'sitproduto': 'ATIVO', 'vrprecoprod': 3.0}
          ]}
        ]};
      } else if (path.endsWith('/ofertas')) {
        expect(request.url.queryParameters['cardapio_id'], '10');
        resposta = [
          {'produto_id': 10, 'tipo': 'PERCENTUAL', 'campanha_id': 41, 'percentual_desconto': 10, 'mostrar_fim_cardapio': true, 'dthrfim': '2026-12-25T18:00:00', 'consumo_inicio': '17:00', 'consumo_fim': '20:00', 'consumo_dias': [4]},
          {'produto_id': 10, 'tipo': 'PACOTE', 'campanha_id': 42, 'qtitenspacote': 3, 'vrpacote': 7, 'mostrar_fim_cardapio': true, 'dthrfim': '2026-12-30T20:00:00'},
          {'produto_id': 10, 'tipo': 'ROLETA', 'campanha_id': 43, 'mostrar_fim_cardapio': true, 'dthrfim': '2026-12-31T17:41:00'},
          {'produto_id': 10, 'tipo': 'CORTESIA', 'campanha_id': 44, 'disponivel_para_cliente': false, 'restantes': 5, 'mostrar_fim_cardapio': true, 'dthrfim': '2026-12-15T14:32:00'},
          {'produto_id': 10, 'tipo': 'COMPRE_GANHE', 'campanha_id': 45, 'produto_brinde_id': mesmoProduto ? '10' : 20, 'nmproduto_brinde': mesmoProduto ? 'Chá gelado' : 'Chaveiro'},
        ];
      } else if (path == '/carrinho/adicionar') {
        envios.add(Map<String, dynamic>.from(jsonDecode(request.body)));
      } else if (path == '/entregas/pendentes') {
        resposta = [];
      } else if (path == '/carrinho/itens') {
        resposta = {'carrinho_id': 5, 'itens': envios.map((e) => {
          'produto_id': 10, 'nmproduto': 'Chá gelado', 'qt': e['qt'],
          'vrprecofinal': 3, 'vrprecoprod': 3,
        }).toList()};
      } else if (path == '/carrinho/qtde_itens_geral') {
        resposta = {'qt_total': 0};
      }
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      MainNavigationController.limparTelasInternas();
      MainNavigationController.abrirTela(ProdutosLojaScreen(
        loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Copo a Copo'}),
      ));
      await tester.pumpWidget(const MaterialApp(home: MainNavigationScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Chá gelado'), findsOneWidget);
      await tester.tap(find.text('Bebidas'));
      await tester.pumpAndSettle();
      expect(find.text(ValueFormatters.moeda(3)), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Comprar'), findsOneWidget);
      expect(find.text('Cortesia'), findsNothing);
      expect(find.text('Resgatar cortesia'), findsNothing);
      await tester.tap(find.text('Promoções/Cortesias'));
      await tester.pumpAndSettle();
      final condicao = find.text('Promoção válida para retirada/consumo apenas às quintas-feiras, das 17:00 às 20:00');
      expect(condicao, findsOneWidget);
      expect(tester.getSize(condicao).width, greaterThan(largura - 70));
      expect(tester.getTopLeft(condicao).dy, greaterThan(tester.getBottomLeft(find.widgetWithText(ElevatedButton, 'Comprar')).dy));
      expect(find.text('Home'), findsNothing);
      expect(find.text('Carteira'), findsNothing);
      expect(find.text('Cora responde'), findsNothing);
      final compraVazia = find.widgetWithText(FilledButton, 'Minha compra');
      expect(compraVazia, findsOneWidget);
      final botaoVazio = tester.widget<FilledButton>(compraVazia);
      expect(botaoVazio.onPressed, isNull);
      expect(botaoVazio.style?.backgroundColor?.resolve({WidgetState.disabled}), Colors.grey.shade300);
      expect(find.textContaining('Válida até'), findsNWidgets(4));
      final preco = find.byWidgetPredicate((widget) => widget is Text &&
        widget.textSpan?.toPlainText().contains(ValueFormatters.moeda(3)) == true &&
        widget.textSpan?.toPlainText().contains(ValueFormatters.moeda(2.7)) == true);
      expect(preco, findsOneWidget);
      expect(find.text('Girar'), findsOneWidget);
      expect(find.text('Cortesia'), findsOneWidget);
      final quantidade = find.byTooltip('Aumentar quantidade');
      final adicionar = find.widgetWithText(ElevatedButton, 'Comprar');
      expect(tester.widget<ElevatedButton>(adicionar).style!.backgroundColor!.resolve({}), Colors.green.shade700);
      final aviso = find.text('1 resgate por pessoa e por promoção.');
      expect(tester.getCenter(quantidade).dy, lessThan(tester.getCenter(adicionar).dy));
      expect(tester.getTopLeft(adicionar).dx, greaterThan(tester.getTopLeft(aviso).dx));
      expect(tester.getTopLeft(adicionar).dy, lessThan(tester.getBottomLeft(aviso).dy));
      expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Resgatar cortesia')).onPressed, isNull);
      final pacote = find.textContaining('3 por ${ValueFormatters.moeda(7)}');
      final cortesia = find.widgetWithText(ElevatedButton, 'Resgatar cortesia');
      expect(pacote, findsOneWidget);
      expect(tester.getCenter(pacote).dx, lessThan(tester.getCenter(cortesia).dx));
      expect(find.text('Tipo de benefício: Promoção por quantidade'), findsOneWidget);
      expect(find.text('Tipo de benefício: Compre e ganhe'), findsOneWidget);
      final botaoPacote = find.widgetWithText(TextButton, 'Comprar promoção');
      final botaoCompreGanhe = find.widgetWithText(ElevatedButton, 'Comprar promoção');
      final prazoPacote = find.text('Válida até 30/12/2026 às 20:00');
      final prazoCortesia = find.text('Válida até 15/12/2026 às 14:32 (5 restantes)');
      final prazoRoleta = find.text('Válida até 31/12/2026 às 17:41');
      final prazoDesconto = find.text('Válida até 25/12/2026 às 18:00');
      expect(prazoPacote, findsOneWidget);
      expect(prazoCortesia, findsOneWidget);
      expect(tester.getTopLeft(prazoPacote).dy, greaterThan(tester.getBottomLeft(pacote).dy));
      expect(tester.getTopLeft(prazoCortesia).dy, greaterThan(tester.getBottomLeft(cortesia).dy));
      expect(tester.getTopLeft(prazoRoleta).dy, greaterThan(tester.getBottomLeft(find.text('Girar')).dy));
      expect(tester.getTopLeft(prazoDesconto).dy, greaterThan(tester.getBottomLeft(adicionar).dy));
      expect(tester.getCenter(prazoCortesia).dx, closeTo(tester.getCenter(cortesia).dx, 5));
      expect(find.text(textoCompreGanhe), findsOneWidget);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Comprar'));
      await tester.pumpAndSettle();
      expect(envios.single['campanha_id'], 41);
      expect(envios.single['qt'], 1);
      expect(find.text('Minha compra (1)'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Minha compra (1)')).onPressed, isNotNull);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Minha compra (1)')).style?.backgroundColor?.resolve({}), Colors.blue.shade700);
      final mensagem = find.byType(SnackBar);
      expect(mensagem, findsOneWidget);
      expect(tester.getBottomLeft(mensagem).dy, lessThanOrEqualTo(tester.getTopLeft(find.widgetWithText(FilledButton, 'Minha compra (1)')).dy));
      expect(tester.widget<SnackBar>(mensagem).duration, const Duration(seconds: 2));
      ScaffoldMessenger.of(tester.element(mensagem)).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.tap(botaoPacote);
      await tester.pumpAndSettle();
      expect(envios.last['campanha_id'], 42);
      expect(envios.last['qt'], 1);
      ScaffoldMessenger.of(tester.element(find.byType(SnackBar))).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.ensureVisible(botaoCompreGanhe);
      await tester.tap(botaoCompreGanhe);
      await tester.pumpAndSettle();
      expect(envios.last['campanha_id'], 45);
      expect(envios.last['qt'], 1);
      expect(find.text('Minha compra (3)'), findsOneWidget);
      await tester.tap(find.text('Minha compra (3)'));
      await tester.pumpAndSettle();
      expect(find.byType(CarrinhoScreen), findsOneWidget);
      expect(find.text('Escolher forma de pagamento'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      MainNavigationController.limparTelasInternas();
    }, () => client);
  });
  }
}
