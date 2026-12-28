import 'dart:convert';

import 'package:clubbar_cliente/screens/cortesias/cortesias_disponiveis_screen.dart';
import 'package:clubbar_cliente/screens/home/home_screen.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Home mostra ofertas vigentes e abre a campanha no cardápio', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(canal, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(canal, null));
    addTearDown(MainNavigationController.irParaHome);

    Map<String, dynamic> produto(int id, String nome, {bool ativo = true}) => {
      'produto_id': id,
      'nmproduto': nome,
      'vrprecoprod': 20,
      'sitproduto': ativo ? 'ATIVO' : 'INATIVO',
    };

    final caminhos = <String>[];
    final api = MockClient((request) async {
      final caminho = request.url.path;
      caminhos.add(caminho);
      final Object resposta = switch (caminho) {
        '/lojas/listar_todas_ativas' => [
          {'loja_id': 3, 'nmloja': 'Bar promocional'},
          {'loja_id': 4, 'nmloja': 'Bar com vendas pausadas'},
        ],
        '/lojas/3/cardapio-publicado' => {
          'cardapio_id': 30,
          'vendas_habilitadas': true,
          'categorias': [
            {
              'itens': [
                produto(1, 'Caipirinha promocional'),
                produto(2, 'Cerveja sem desconto'),
                produto(3, 'Porção esgotada'),
                produto(4, 'Produto inativo', ativo: false),
                {...produto(5, 'Cortesia da casa'), 'vrprecoprod': 0},
                produto(8, 'Cortesia já resgatada'),
                produto(9, 'Cortesia esgotada'),
                {
                  ...produto(6, 'Água em promoção'),
                  'descontoativo': true,
                  'vrprecofinal': 10,
                },
              ],
            },
          ],
        },
        '/beneficios-produtos/home' => {
          'ofertas': [
            {
              'loja_id': 3,
              'produto': {
                ...produto(1, 'Caipirinha promocional'),
                'urlfotoproduto': 'https://example.invalid/promocao.jpg',
              },
              'tipo': 'PERCENTUAL',
              'percentual_desconto': 15,
              'selecao': {'tipo': 'campanha', 'id': 101},
            },
            {
              'loja_id': 3,
              'produto': {
                ...produto(5, 'Cortesia da casa'),
                'urlfotoproduto': 'https://example.invalid/cortesia.jpg',
              },
              'tipo': 'CORTESIA',
              'selecao': {'tipo': 'campanha', 'id': 105},
            },
            {
              'loja_id': 3,
              'produto': produto(6, 'Água em promoção'),
              'tipo': 'PRECO',
              'preco': 10,
              'selecao': {'tipo': 'produto', 'id': 6},
            },
          ],
          'lojas_com_cortesias': [3],
        },
        '/beneficios-produtos/lojas/3/ofertas'
            when request.url.queryParameters['cardapio_id'] == '30' =>
          [
            {
              'campanha_id': 101,
              'nmcampanha': 'Caipirinha com desconto',
              'produto_id': 1,
              'tipo': 'PERCENTUAL',
              'percentual_desconto': 15,
              'restantes': 2,
            },
            {
              'campanha_id': 103,
              'produto_id': 3,
              'tipo': 'PACOTE',
              'qtitenspacote': 2,
              'vrpacote': 30,
              'restantes': 0,
            },
            {'campanha_id': 104, 'produto_id': 4, 'tipo': 'COMPRE_GANHE'},
            {
              'campanha_id': 105,
              'nmcampanha': 'Brinde da casa',
              'produto_id': 5,
              'tipo': 'CORTESIA',
              'disponivel_para_cliente': true,
            },
            {
              'campanha_id': 108,
              'produto_id': 8,
              'tipo': 'CORTESIA',
              'disponivel_para_cliente': false,
            },
            {
              'campanha_id': 109,
              'produto_id': 9,
              'tipo': 'CORTESIA',
              'restantes': 0,
            },
          ],
        '/campanhas-doacao/participantes' => {'participantes': []},
        _ => [],
      };
      return http.Response(
        jsonEncode(resposta),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final titulo = find.text('Promoções e cortesias');
      final botao = find.text('Cortesias');
      final bares = find.text('Bares e Casas Noturnas');
      expect(titulo, findsOneWidget);
      expect(botao, findsOneWidget);
      expect(find.text('Cortesias disponíveis'), findsNothing);
      expect(
        tester.getTopLeft(botao).dy,
        greaterThan(tester.getTopLeft(titulo).dy),
      );
      expect(
        tester.getTopLeft(bares).dy,
        greaterThan(tester.getTopLeft(botao).dy),
      );
      expect(find.text('15% de desconto'), findsOneWidget);
      expect(find.text('Água em promoção'), findsOneWidget);
      expect(find.text('Cerveja sem desconto'), findsNothing);
      expect(find.text('Porção esgotada'), findsNothing);
      expect(find.text('Produto inativo'), findsNothing);
      expect(find.text('Cortesia da casa'), findsOneWidget);
      expect(find.text('Cortesia'), findsOneWidget);
      expect(find.text('Cortesia já resgatada'), findsNothing);
      expect(find.text('Cortesia esgotada'), findsNothing);
      expect(find.text('Produto com venda pausada'), findsNothing);
      Finder foto(String arquivo) => find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is NetworkImage &&
            (widget.image as NetworkImage).url.endsWith(arquivo),
      );
      final fotoPromocao = foto('/promocao.jpg');
      final fotoCortesia = foto('/cortesia.jpg');
      expect(tester.getSize(fotoPromocao), const Size(116, 92));
      expect(tester.getSize(fotoCortesia), tester.getSize(fotoPromocao));
      expect(tester.widget<Image>(fotoPromocao).fit, BoxFit.contain);
      expect(tester.widget<Image>(fotoCortesia).fit, BoxFit.contain);
      expect(
        tester.getTopLeft(find.text('15% de desconto')).dy,
        closeTo(tester.getTopLeft(find.text('Cortesia')).dy, 0.1),
      );
      expect(tester.takeException(), isNull);
      final consultasVitrine = caminhos.where(
        (caminho) =>
            caminho.startsWith('/beneficios-produtos/') ||
            caminho.endsWith('/cardapio-publicado') ||
            caminho.startsWith('/produtos/'),
      );
      expect(consultasVitrine, ['/beneficios-produtos/home']);

      await tester.tap(find.text('Cortesia da casa'));
      final cortesia =
          MainNavigationController.telaInterna.value as ProdutosLojaScreen;
      expect(cortesia.promocaoInicial, (tipo: 'campanha', id: 105));
      MainNavigationController.irParaHome();
      await tester.pump();

      await tester.tap(botao);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final lista =
          MainNavigationController.telaInterna.value
              as CortesiasDisponiveisScreen;
      expect(lista.lojas.map((loja) => loja.id), [3]);
      MainNavigationController.irParaHome();
      await tester.pump();

      await tester.tap(find.text('Caipirinha promocional'));
      final tela =
          MainNavigationController.telaInterna.value as ProdutosLojaScreen;
      expect(tela.loja.id, 3);
      expect(tela.promocaoInicial, (tipo: 'campanha', id: 101));
      await tester.pumpWidget(MaterialApp(home: tela));
      await tester.pumpAndSettle();
      expect(find.text('Caipirinha com desconto'), findsOneWidget);
      expect(find.text('Cerveja sem desconto'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => api);
  });
}
