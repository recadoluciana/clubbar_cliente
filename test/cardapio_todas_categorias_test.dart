import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/widgets/clubbar_app_bar.dart';
import 'package:clubbar_cliente/widgets/clubbar_navigation_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final (largura, dentroDaNavegacao) in [(320.0, false), (390.0, true)]) {
    testWidgets('navega pelas categorias em tela de $largura pixels', (tester) async {
      tester.view.physicalSize = Size(largura, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final logado = !dentroDaNavegacao;
      SharedPreferences.setMockInitialValues({
        if (logado) 'cliente_id': 2,
        if (logado) 'nmcliente': 'Mariana Compradora',
      });
      MainNavigationController.irParaHome();
      addTearDown(MainNavigationController.irParaHome);
      const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        canal,
        (_) async => logado ? 'token' : null,
      );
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
        final cardapio = ProdutosLojaScreen(
          loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Copo a Copo'}),
        );
        if (dentroDaNavegacao) {
          MainNavigationController.abrirTela(cardapio);
        }
        await tester.pumpWidget(MaterialApp(
          home: dentroDaNavegacao ? const MainNavigationScreen() : cardapio,
        ));
        await tester.pumpAndSettle();

        final topo = find.byType(ClubbarAppBar);
        final loja = find.descendant(of: topo, matching: find.text('Copo a Copo'));
        final idioma = find.widgetWithText(TextButton, 'English');
        final sessao = find.descendant(
          of: topo,
          matching: find.text(logado ? 'Mariana' : 'Login'),
        );
        final perfil = find.descendant(
          of: topo,
          matching: find.byIcon(Icons.person_rounded),
        );
        expect(tester.getTopLeft(loja).dx, lessThan(60));
        expect(tester.getTopRight(loja).dx, lessThanOrEqualTo(tester.getTopLeft(idioma).dx));
        expect(tester.getCenter(idioma).dx, closeTo(largura / 2, 1));
        expect(tester.getTopLeft(sessao).dx, greaterThan(tester.getTopRight(idioma).dx));
        expect(tester.widget<Icon>(perfil).color, Colors.amber);

        final barra = find.byType(ClubbarNavigationBar);
        expect(barra, findsOneWidget);
        expect(tester.getTopLeft(barra).dy, greaterThan(tester.getBottomLeft(find.text('Minha compra')).dy));
        expect(find.text('Produto 1'), findsOneWidget);
        await tester.tap(find.text('English'));
        await tester.pumpAndSettle();
        expect(find.text('Product 1'), findsOneWidget);
        expect(tester.getCenter(find.widgetWithText(TextButton, 'Português')).dx, closeTo(largura / 2, 1));
        await tester.tap(find.text('Português'));
        await tester.pumpAndSettle();
        expect(find.text('Produto 1'), findsOneWidget);
        final botaoCategorias = find.byTooltip('Ver todas as categorias');
        final busca = find.byType(TextField);
        expect(find.text('Categorias'), findsNothing);
        expect(tester.getCenter(botaoCategorias).dy, closeTo(tester.getCenter(busca).dy, 1));
        expect(tester.getTopLeft(botaoCategorias).dx, greaterThan(tester.getTopRight(busca).dx));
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
        await tester.tap(idioma);
        await tester.pumpAndSettle();
        expect(find.text('Product 15'), findsOneWidget);
        expect(find.text('Description 15'), findsOneWidget);
        await tester.tap(find.text('Português'));
        await tester.pumpAndSettle();
        await tester.tap(botaoCategorias);
        await tester.pumpAndSettle();
        await tester.tap(find.descendant(of: find.byType(BottomSheet),
            matching: find.text('Promoções/Cortesias')));
        await tester.pumpAndSettle();
        expect(find.text('Produto 1'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'Produto 1');
        await tester.pumpAndSettle();
        expect(find.text('Promoções/Cortesias'), findsNothing);
        expect(find.descendant(of: find.byType(RefreshIndicator),
            matching: find.text('Categoria 1')), findsWidgets);
        expect(find.descendant(of: find.byType(RefreshIndicator),
            matching: find.text('Produto 1')), findsNWidgets(2));
        expect(find.text('Produto 10'), findsOneWidget);
        for (final termo in [
          'descricao 1',
          'DESCRIÇÃO 1',
          'DESCRIC\u0327A\u0303O 1',
        ]) {
          await tester.enterText(busca, termo);
          await tester.pumpAndSettle();
          final resultados = find.descendant(
            of: find.byType(RefreshIndicator),
            matching: find.text('Produto 1'),
          );
          expect(resultados, findsNWidgets(2));
          expect(find.text('Produto 10'), findsOneWidget);
          expect(find.text('Produto 2'), findsNothing);
        }
        await tester.tap(find.byTooltip('Limpar pesquisa'));
        await tester.pumpAndSettle();
        expect(find.text('Promoções/Cortesias'), findsOneWidget);
        expect(find.text('Produto 1'), findsOneWidget);
        expect(find.text('Produto 10'), findsNothing);
        if (dentroDaNavegacao) {
          await tester.tap(find.descendant(of: barra, matching: find.text('Home')));
          await tester.pump();
          expect(find.byType(ProdutosLojaScreen), findsNothing);
          expect(MainNavigationController.telaInterna.value, isNull);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }
}
