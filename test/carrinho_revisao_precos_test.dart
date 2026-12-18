import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/carrinho/carrinho_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/escolha_pagamento_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('verifica alteração ocorrida enquanto o carrinho estava aberto', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 4});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    var consultas = 0;
    final client = MockClient((request) async {
      Object body = <String, dynamic>{};
      if (request.url.path.endsWith('/carrinho/itens')) {
        consultas++;
        body = {'carrinho_id': 5, 'itens': [
          {'itcarrinho_id': 7, 'produto_id': 3, 'nmproduto': 'Pastel',
            'qt': 1, 'vrprecoprod': consultas == 1 ? 33 : 34,
            'vrprecofinal': consultas == 1 ? 33 : 34},
        ], 'precos_atualizados': [
          if (consultas > 1) {'itcarrinho_id': 7, 'produto_id': 3,
            'nmproduto': 'Pastel', 'preco_anterior': 33, 'preco_atual': 34},
        ]};
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: CarrinhoScreen(
        loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste'}),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Escolher forma de pagamento'));
      await tester.pumpAndSettle();
      expect(consultas, 2);
      expect(find.text('Preços atualizados'), findsOneWidget);
      expect(find.byType(EscolhaPagamentoScreen), findsNothing);
      expect(tester.widget<ElevatedButton>(find.widgetWithText(
        ElevatedButton, 'Escolher forma de pagamento')).onPressed, isNull);
    }, () => client);
  });

  testWidgets('exige revisão de preço persistente antes do pagamento', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 4});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    var pendente = true;
    Map<String, dynamic>? enviado;
    final client = MockClient((request) async {
      Object body = <String, dynamic>{};
      if (request.url.path.endsWith('/carrinho/itens')) {
        body = {'carrinho_id': 5, 'itens': [
          {'itcarrinho_id': 7, 'produto_id': 3, 'nmproduto': 'Pastel',
            'qt': 1, 'vrprecoprod': 34, 'vrprecofinal': 34},
        ], 'precos_atualizados': [
          if (pendente) {'itcarrinho_id': 7, 'produto_id': 3,
            'nmproduto': 'Pastel', 'preco_anterior': 33, 'preco_atual': 34},
        ]};
      } else if (request.url.path.endsWith('/carrinho/5/revisar-precos')) {
        enviado = Map<String, dynamic>.from(jsonDecode(request.body));
        pendente = false;
        body = {'revisado': true};
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: CarrinhoScreen(
        loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste'}),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Preços atualizados'), findsOneWidget);
      expect(find.textContaining('Pastel:'), findsOneWidget);
      final pagar = find.widgetWithText(ElevatedButton, 'Escolher forma de pagamento');
      expect(tester.widget<ElevatedButton>(pagar).onPressed, isNull);
      await tester.tap(find.text('Revisei os novos valores'));
      await tester.pumpAndSettle();
      expect(enviado!['cliente_id'], 4);
      expect(enviado!['itens'], [{'itcarrinho_id': 7, 'preco_atual': 34}]);
      expect(find.text('Preços atualizados'), findsNothing);
      expect(tester.widget<ElevatedButton>(pagar).onPressed, isNotNull);
    }, () => client);
  });
}
