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
  testWidgets('carrinho não oferece roleta e mantém o preço do produto', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 4});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final caminhos = <String>[];
    final cliente = MockClient((request) async {
      final path = request.url.path;
      caminhos.add(path);
      Object resposta = <String, dynamic>{};
      if (path.endsWith('/carrinho/itens')) {
        resposta = {'carrinho_id': 5, 'itens': [
          {'itcarrinho_id': 7, 'produto_id': 3, 'nmproduto': 'Produto teste',
            'qt': 1, 'vrprecoprod': 10, 'vrprecofinal': 8},
        ]};
      }
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: CarrinhoScreen(
        loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste'}),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Produto teste'), findsOneWidget);
      expect(find.text('Girar roleta'), findsNothing);
      expect(find.text('Escolher forma de pagamento'), findsOneWidget);
      expect(caminhos.where((path) => path.contains('/roletas') || path.endsWith('/girar')), isEmpty);
      expect(find.textContaining('8,00'), findsWidgets);
      expect(tester.takeException(), isNull);
    }, () => cliente);
  });
}
