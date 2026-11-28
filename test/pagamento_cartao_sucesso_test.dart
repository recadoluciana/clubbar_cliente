import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/escolha_pagamento_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/mercado_pago_card_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/pagamento_sucesso_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final aprovado in [true, false]) {
    testWidgets('cartão ${aprovado ? 'confirmado mostra sucesso' : 'recusado não mostra sucesso'}', (tester) async {
      tester.view.physicalSize = const Size(500, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'cliente_id': 2});
      const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
      var consultas = 0;
      final client = MockClient((request) async {
        final path = request.url.path;
        Object resposta = <String, dynamic>{};
        if (path.endsWith('/provedor')) {
          resposta = {'provedor_pagamento': 'MERCADO_PAGO', 'mercado_pago_public_key': 'TEST-tokenization12345'};
        } else if (path.endsWith('/cashback/disponivel')) {
          resposta = {'ativo': false, 'saldo_disponivel': 0, 'valor_utilizavel': 0};
        } else if (path.endsWith('/clientes/me')) {
          resposta = {'emailcliente': 'teste@example.com', 'nrcpfcliente': '12345678909'};
        } else if (path.endsWith('/pagar-mercado-pago')) {
          resposta = {'pagamento_id': '123', 'status': aprovado ? 'APPROVED' : 'REJECTED'};
        } else if (path.endsWith('/mercado-pago/status/123')) {
          consultas++;
          resposta = {'status': 'PAGO', 'cashback_gerado': 0.24};
        } else if (path.contains('quantidade')) {
          resposta = {'quantidade': 0};
        }
        return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(home: EscolhaPagamentoScreen(
          loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Copo a Copo'}),
          totalProdutos: 10,
        )));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pagamento com cartão de crédito'));
        await tester.pumpAndSettle();
        expect(find.byType(MercadoPagoCardScreen), findsOneWidget);
        Navigator.of(tester.element(find.byType(MercadoPagoCardScreen))).pop(const MercadoPagoCardData(
          token: 'token', paymentMethodId: 'visa', installments: 1, payerDocument: '12345678909',
        ));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        if (aprovado) {
          expect(consultas, 1);
          expect(find.byType(PagamentoSucessoScreen), findsOneWidget);
          expect(find.text('Pagamento realizado com sucesso'), findsOneWidget);
          expect(tester.widget<PagamentoSucessoScreen>(find.byType(PagamentoSucessoScreen)).cashbackGerado, 0.24);
        } else {
          expect(consultas, 0);
          expect(find.byType(PagamentoSucessoScreen), findsNothing);
        }
      }, () => client);
    });
  }
}
