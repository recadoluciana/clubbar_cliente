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
  testWidgets('giro no carrinho envia a campanha e atualiza o preço', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 4});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final enviados = <Map<String, dynamic>>[];
    var girou = false;
    final cliente = MockClient((request) async {
      final path = request.url.path;
      Object resposta = <String, dynamic>{};
      if (path.endsWith('/carrinho/itens')) {
        resposta = {'carrinho_id': 5, 'itens': [
          {'itcarrinho_id': 7, 'produto_id': 3, 'nmproduto': 'Produto teste',
            'qt': 1, 'vrprecoprod': 10, 'vrprecofinal': girou ? 8 : 10},
        ]};
      } else if (path.endsWith('/carrinhos/5/roletas')) {
        resposta = [{'campanha_id': 9, 'nome_produto': 'Produto teste'}];
      } else if (path.endsWith('/9/girar')) {
        enviados.add(Map<String, dynamic>.from(jsonDecode(request.body)));
        girou = true;
        resposta = {'percentual_desconto': 20};
      }
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: CarrinhoScreen(
        loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste'}),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Produto teste'), findsOneWidget);
      await tester.tap(find.text('Girar roleta'));
      await tester.pumpAndSettle();
      expect(enviados, [{'cliente_id': 4, 'carrinho_id': 5}]);
      expect(find.textContaining('8,00'), findsWidgets);
      expect(tester.takeException(), isNull);
    }, () => cliente);
  });
}
