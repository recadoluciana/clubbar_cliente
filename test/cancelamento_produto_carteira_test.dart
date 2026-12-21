import 'dart:convert';

import 'package:clubbar_cliente/screens/pedidos/card_historico_item.dart';
import 'package:clubbar_cliente/screens/pedidos/meus_pedidos_screen.dart';
import 'package:clubbar_cliente/services/api_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('preserva a mensagem de cashback mesmo quando o valor contém 500', () {
    const mensagem = 'Saldo de cashback insuficiente. Para cancelar este produto, é necessário ter R\$ 500,00 de cashback disponível.';
    expect(ApiService().mensagemErroAmigavel(Exception(mensagem)), mensagem);
  });
  testWidgets('cancela somente o produto selecionado mesmo com outro já utilizado', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'cliente_id': 3, 'nmcliente': 'Cliente'});
    FlutterSecureStorage.setMockInitialValues({'access_token': 'token'});
    final requests = <http.Request>[];
    var saldoInsuficiente = true;
    final compra = {
      'venda_id': 9, 'loja_id': 4, 'nmloja': 'Bar', 'urllogoloja': 'logo',
      'sitvenda': 'PAGA', 'provedor_pagamento': 'MERCADO_PAGO', 'dtcriacao': '30/11/2026',
      'itens': [
        {'itvenda_id': 1, 'idtipoproduto': 'P', 'nmproduto': 'Absinto', 'vrunititvenda': 3,
         'qtitvenda': 1, 'sititvenda': 'ATIVO', 'identregaitvenda': 'NAO'},
        {'itvenda_id': 2, 'idtipoproduto': 'P', 'nmproduto': 'Amstel', 'vrunititvenda': 7,
         'qtitvenda': 1, 'sititvenda': 'ATIVO', 'identregaitvenda': 'SIM'},
      ],
    };
    final client = MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      final Object body;
      if (path == '/clientes/me') {
        body = {'nmcliente': 'Cliente'};
      } else if (path == '/compras') {
        body = [compra];
      } else if (path.endsWith('/cancelamento-produto')) {
        if (saldoInsuficiente) {
          return http.Response(jsonEncode({'detail': 'Saldo de cashback insuficiente. Para cancelar este produto, é necessário ter R\$ 500,00 de cashback disponível.'}), 409,
              headers: {'content-type': 'application/json'});
        }
        body = {'valor_gateway': 2.4, 'valor_cashback_usado': .6, 'valor_cashback_gerado': .3};
      } else if (path.endsWith('/cancelar-produto')) {
        body = {'ok': true, 'cancelado': true, 'mensagem': 'Produto cancelado.'};
      } else {
        body = <String, dynamic>{};
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: PedidosPorTipoScreen(tipo: 'P', lojaChave: 'id:4', lojaNome: 'Bar')));
      await tester.pumpAndSettle();
      final cards = find.byType(CardHistoricoItem);
      expect(cards, findsNWidgets(2));
      final primeiroCard = cards.first;
      final foto = find.descendant(
        of: primeiroCard,
        matching: find.byIcon(Icons.shopping_bag_outlined),
      );
      expect(
        tester.getRect(foto).right,
        lessThan(tester.getRect(find.text('Absinto')).left),
      );
      expect(find.text('Compra #9 • 30/11/2026'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      expect(tester.widget<Text>(find.text('Não utilizado').first).style!.color, Colors.blue);
      final botoes = find.widgetWithText(TextButton, 'Cancelar produto');
      expect(botoes, findsNWidgets(2));
      expect(tester.widget<TextButton>(botoes.first).onPressed, isNotNull);
      expect(tester.widget<TextButton>(botoes.last).onPressed, isNull);
      await tester.tap(botoes.first);
      await tester.pumpAndSettle();
      expect(find.textContaining('R\$ 500,00 de cashback disponível'), findsOneWidget);
      expect(requests.where((r) => r.method == 'POST'), isEmpty);
      saldoInsuficiente = false;
      await tester.tap(botoes.first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Absinto'), findsWidgets);
      expect(find.textContaining('Devolução de cashback:'), findsOneWidget);
      await tester.tap(find.text('Confirmar cancelamento'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor, Colors.green.shade700);
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.method == 'POST' && r.url.path == '/entregas/itvenda/1/cancelar-produto'), hasLength(1));
      expect(requests.where((r) => r.method == 'POST' && r.url.path == '/entregas/itvenda/2/cancelar-produto'), isEmpty);
    }, () => client);
  });
}
