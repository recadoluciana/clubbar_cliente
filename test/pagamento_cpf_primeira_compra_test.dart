import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/escolha_pagamento_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final provedor in ['MERCADO_PAGO', 'ASAAS']) {
    for (final pix in [true, false]) {
      testWidgets('CPF ausente: $provedor, ${pix ? 'Pix' : 'cartão'}', (tester) async {
        tester.view.physicalSize = const Size(500, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({'cliente_id': 2});
        const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, (_) async => 'token');
        addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, null));
        var iniciouPagamento = false;
        final cliente = MockClient((request) async {
          final path = request.url.path;
          Object resposta = <String, dynamic>{};
          if (path.endsWith('/provedor')) {
            resposta = {'provedor_pagamento': provedor, 'mercado_pago_public_key': 'TEST-chave'};
          } else if (path.endsWith('/clientes/me')) {
            resposta = {'emailcliente': 'teste@example.com', 'nrcpfcliente': ''};
          } else if (path.endsWith('/cashback/disponivel')) {
            resposta = {'ativo': false, 'saldo_disponivel': 0, 'valor_utilizavel': 0};
          } else if (path.contains('pagar-mercado-pago') || path.contains('checkout') || path.contains('criar-pix')) {
            iniciouPagamento = true;
          }
          return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
        });
        await http.runWithClient(() async {
          await tester.pumpWidget(MaterialApp(home: EscolhaPagamentoScreen(
            loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Loja teste'}),
            totalProdutos: 10,
          )));
          await tester.pumpAndSettle();
          await tester.tap(find.text(pix ? 'Pix' : 'Cartão de crédito'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.textContaining(pix ? 'Para prosseguir com Pix, informe um CPF válido' : 'Para prosseguir com cartão, informe um CPF válido'), findsOneWidget);
          expect(iniciouPagamento, isFalse);
          await tester.pumpWidget(const SizedBox.shrink());
        }, () => cliente);
      });
    }
  }
}
