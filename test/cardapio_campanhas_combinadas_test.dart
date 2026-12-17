import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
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
          {'produto_id': 10, 'tipo': 'PERCENTUAL', 'nome': 'Desconto', 'campanha_id': 41, 'percentual_desconto': 10, 'mostrar_fim_cardapio': true, 'dthrfim': '2026-12-25T18:00:00', 'consumo_inicio': '17:00', 'consumo_fim': '20:00', 'consumo_dias': [4]},
          {'produto_id': 10, 'tipo': 'PACOTE', 'nome': 'Pacote', 'campanha_id': 42, 'qtitenspacote': 3, 'vrpacote': 7, 'mostrar_fim_cardapio': true, 'dthrfim': '2026-12-30T20:00:00'},
          {'produto_id': 10, 'tipo': 'ROLETA', 'nome': 'Roleta', 'campanha_id': 43, 'mostrar_fim_cardapio': true, 'dthrfim': '2026-12-31T17:41:00'},
          {'produto_id': 10, 'tipo': 'CORTESIA', 'nome': 'Cortesia especial', 'campanha_id': 44, 'disponivel_para_cliente': false, 'restantes': 5, 'mostrar_fim_cardapio': true, 'dthrfim': '2026-12-15T14:32:00'},
          {'produto_id': 10, 'tipo': 'COMPRE_GANHE', 'nome': 'Compre e ganhe especial', 'campanha_id': 45, 'produto_brinde_id': mesmoProduto ? '10' : 20, 'nmproduto_brinde': mesmoProduto ? 'Chá gelado' : 'Chaveiro'},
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
      for (final nome in ['Desconto', 'Pacote', 'Roleta', 'Cortesia especial', 'Compre e ganhe especial']) {
        expect(find.text(nome), findsOneWidget);
      }
      expect(find.text('Compre 1 e ganhe outro'), findsNothing);
      await tester.tap(find.text('Desconto'));
      await tester.pumpAndSettle();
      expect(find.text('Chá gelado'), findsOneWidget);
      final condicaoUso = find.text('Retirada apenas às quintas-feiras, das 17:00 às 20:00');
      expect(condicaoUso, findsOneWidget);
      expect(find.text('Promoção válida até 25/12/2026, 18:00'), findsOneWidget);
      expect(tester.getTopLeft(condicaoUso).dy, lessThan(tester.getTopLeft(find.text('Promoção válida até 25/12/2026, 18:00')).dy));
      expect(find.text('Comprar promoção'), findsOneWidget);
      await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Comprar promoção'));
      await tester.tap(find.widgetWithText(ElevatedButton, 'Comprar promoção'));
      await tester.pumpAndSettle();
      expect(envios.single['campanha_id'], 41);
      expect(envios.single['qt'], 1);
      await tester.ensureVisible(find.text('Promoções/Cortesias'));
      await tester.tap(find.text('Promoções/Cortesias'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Pacote'));
      await tester.tap(find.text('Pacote'));
      await tester.pumpAndSettle();
      expect(find.text('Promoção válida até 30/12/2026, 20:00'), findsOneWidget);
      final botaoPacote = find.widgetWithText(TextButton, 'Comprar promoção');
      await tester.ensureVisible(botaoPacote);
      await tester.tap(botaoPacote);
      await tester.pumpAndSettle();
      expect(envios.last['campanha_id'], 42);
      expect(envios.last['qt'], 1);
      ScaffoldMessenger.of(tester.element(botaoPacote)).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Promoções/Cortesias'));
      await tester.tap(find.text('Promoções/Cortesias'));
      await tester.pumpAndSettle();
      final compreGanhe = find.text('Compre e ganhe especial');
      await Scrollable.ensureVisible(tester.element(compreGanhe), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(compreGanhe);
      await tester.pumpAndSettle();
      final botaoCompreGanhe = find.widgetWithText(ElevatedButton, 'Comprar promoção');
      await tester.ensureVisible(botaoCompreGanhe);
      await tester.tap(botaoCompreGanhe);
      await tester.pumpAndSettle();
      expect(envios.last['campanha_id'], 45);
      expect(envios.last['qt'], 1);
      expect(find.text('Minha compra (3)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      MainNavigationController.limparTelasInternas();
    }, () => client);
  });
  }
}
