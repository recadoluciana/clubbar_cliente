import 'dart:convert';

import 'package:clubbar_cliente/models/evento.dart';
import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/cortesias/cortesias_disponiveis_screen.dart';
import 'package:clubbar_cliente/screens/home/home_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('identifica cortesias de ingresso e produto', (tester) async {
    await initializeDateFormatting('pt_BR');
    final evento = Evento(id: 1, titulo: 'Evento', data: '2026-12-13T13:00:00', local: '', bannerUrl: '', lojaId: 1, organizacaoId: 1, nomeLoja: 'Produtora');
    final loja = Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Copo a Copo'});
    await tester.pumpWidget(MaterialApp(home: CortesiasDisponiveisScreen(eventos: [evento], lojas: [loja])));
    expect(find.text('Cortesias'), findsNWidgets(2));
    expect(find.text('Cortesias disponíveis'), findsNothing);
    expect(find.byIcon(Icons.shopping_bag_outlined), findsOneWidget);
    expect(find.text('Ingresso cortesia disponível'), findsOneWidget);
    expect(find.text('Produto cortesia disponível'), findsOneWidget);
    expect(find.text('Escolha seu convite gratuito'), findsNothing);
    expect(find.text('Copo a Copo'), findsOneWidget);
  });

  testWidgets('exclui cardápios despublicados também ao abrir Cortesias', (
    tester,
  ) async {
    await initializeDateFormatting('pt_BR');
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    MainNavigationController.irParaHome();
    addTearDown(MainNavigationController.irParaHome);

    var cardapioPublicado = true;
    final menusConsultados = <String>[];
    final cliente = MockClient((request) async {
      final caminho = request.url.path;
      Object resposta = [];
      if (caminho == '/lojas/listar_todas_ativas') {
        resposta = [
          {'loja_id': 3, 'nmloja': 'Produtora Binatto', 'atendimentofisico': 'N'},
          {'loja_id': 4, 'nmloja': 'Bar que despublicou'},
          {'loja_id': 5, 'nmloja': 'Bar com cardápio'},
          {'loja_id': 6, 'nmloja': 'Bar sem oferta'},
          {'loja_id': 7, 'nmloja': 'Bar com vendas pausadas'},
        ];
      } else if (caminho == '/campanhas-doacao/participantes') {
        resposta = {'participantes': []};
      } else if (caminho == '/eventos/cortesias-disponiveis') {
        resposta = [
          {
            'evento_id': 1,
            'loja_id': 3,
            'nmtituloevento': 'Evento com cortesia',
            'nmloja': 'Casa do evento',
            'dtinicioevento': '2099-12-31T20:00:00',
          },
        ];
      } else if (caminho.startsWith('/beneficios-produtos/') &&
          !caminho.endsWith('/6/ofertas')) {
        resposta = [
          {'tipo': 'CORTESIA', 'disponivel_para_cliente': true},
        ];
      } else if (caminho.endsWith('/cardapio-publicado')) {
        final loja = request.url.pathSegments[1];
        if (request.url.queryParameters['somente_disponibilidade'] == 'true') {
          menusConsultados.add(loja);
        }
        if (loja == '3' || (loja == '4' && !cardapioPublicado)) {
          return http.Response(
            '{"detail":"Nenhum cardápio publicado."}',
            404,
          );
        }
        resposta = {'disponivel': true, 'vendas_habilitadas': loja != '7'};
      }
      return http.Response(
        jsonEncode(resposta),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        home: ValueListenableBuilder<Widget?>(
          valueListenable: MainNavigationController.telaInterna,
          builder: (_, tela, _) => tela ?? const HomeScreen(),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(menusConsultados, unorderedEquals(['3', '4', '5', '7']));

      cardapioPublicado = false;
      menusConsultados.clear();
      await tester.tap(find.text('Cortesias'));
      await tester.pumpAndSettle();

      expect(menusConsultados, unorderedEquals(['4', '5']));
      expect(find.byType(CortesiasDisponiveisScreen), findsOneWidget);
      expect(find.text('Produtora Binatto'), findsNothing);
      expect(find.text('Bar que despublicou'), findsNothing);
      expect(find.text('Bar com vendas pausadas'), findsNothing);
      expect(find.text('Evento com cortesia'), findsOneWidget);
      expect(find.text('Bar com cardápio'), findsOneWidget);
      expect(find.text('Produto cortesia disponível'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => cliente);
  });
}
