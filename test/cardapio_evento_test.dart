import 'dart:convert';

import 'package:clubbar_cliente/services/api_service.dart';
import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('consulta o cardápio específico sem alterar a consulta da loja', () async {
    final requests = <Uri>[];
    final client = MockClient((request) async {
      requests.add(request.url);
      return http.Response(jsonEncode({'cardapio_id': 1}), 200,
          headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      final api = ApiService();
      await api.buscarCardapioPublicado(8, eventoId: 9);
      await api.buscarCardapioPublicado(8);
      expect(requests[0].queryParameters['evento_id'], '9');
      expect(requests[1].queryParameters.containsKey('evento_id'), isFalse);
    }, () => client);
  });

  testWidgets('oculta o cardápio aberto quando o evento termina', (tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'cliente_id': 2});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final client = MockClient((request) async {
      Object resposta = <String, dynamic>{};
      if (request.url.path.endsWith('/cardapio-publicado')) {
        expect(request.url.queryParameters['evento_id'], '9');
        resposta = {'cardapio_id': 10, 'vendas_habilitadas': true, 'evento_fim': '2026-12-13T23:00:00', 'evento_segundos_restantes': 5, 'categorias': [
          {'categoria_id': 1, 'nmcategoria': 'Bebidas', 'itens': [
            {'produto_id': 3, 'cardapioitem_id': 4, 'categoria_id': 1, 'loja_id': 8,
             'organizacao_id': 6, 'nmproduto': 'Suco do evento', 'sitproduto': 'ATIVO', 'vrprecoprod': 10}
          ]}
        ]};
      } else if (request.url.path.endsWith('/ofertas') || request.url.path == '/entregas/pendentes') {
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
        loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Loja'}), eventoId: 9)));
      await tester.pumpAndSettle();
      expect(find.text('Suco do evento'), findsOneWidget);
      expect(find.text('Fichas não utilizadas expiram ao término do evento, em 13/12/2026 às 23:00. As demais condições da oferta também se aplicam.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.text('Suco do evento'), findsNothing);
      expect(find.text('O cardápio deste evento não está mais disponível.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
