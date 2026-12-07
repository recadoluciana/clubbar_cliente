import 'dart:convert';
import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/carrinho/carrinho_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('produto e brinde aparecem e são removidos como um conjunto', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 4});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    var presente = true;
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      Object body = <String, dynamic>{};
      if (request.method == 'DELETE') presente = false;
      if (request.url.path.endsWith('/carrinho/itens')) {
        body = {'carrinho_id': 5, 'itens': [
          if (presente) {'itcarrinho_id': 7, 'produto_id': 3, 'cardapioitem_id': 10,
            'campanha_id': 4, 'tipo_campanha': 'COMPRE_GANHE',
            'produto_brinde_id': 8, 'nmproduto_brinde': 'Chaveiro',
            'nmproduto': 'Cerveja', 'qt': 1, 'vrprecoprod': 10, 'vrprecofinal': 10},
          {'itcarrinho_id': 8, 'produto_id': 9, 'nmproduto': 'Água',
            'qt': 1, 'vrprecoprod': 5, 'vrprecofinal': 5},
        ]};
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: CarrinhoScreen(
        loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste'}),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Cerveja'), findsOneWidget);
      expect(find.text('Água'), findsOneWidget);
      expect(find.text('Minha compra - Teste'), findsOneWidget);
      expect(find.text('Continuar escolhendo produtos'), findsOneWidget);
      expect(find.text('Escolher forma de pagamento'), findsOneWidget);
      expect(find.text('+ Chaveiro de brinde'), findsOneWidget);
      await tester.tap(find.byTooltip('Remover item').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remover').last);
      await tester.pumpAndSettle();
      final removido = requests.singleWhere((r) => r.method == 'DELETE');
      expect(removido.url.queryParameters['campanha_id'], '4');
      expect(removido.url.queryParameters['produto_brinde_id'], '8');
      expect(find.text('+ Chaveiro de brinde'), findsNothing);
      expect(find.text('Água'), findsOneWidget);
    }, () => client);
  });
}
