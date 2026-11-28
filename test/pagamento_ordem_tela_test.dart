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
  testWidgets('oculta cashback quando a loja não utiliza o benefício', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 1});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final cliente = MockClient((request) async {
      final resposta = request.url.path.endsWith('/provedor')
          ? {'provedor_pagamento': 'MERCADO_PAGO'}
          : request.url.path.endsWith('/cashback/disponivel')
          ? {'ativo': false, 'saldo_disponivel': 5, 'valor_utilizavel': 0}
          : <String, dynamic>{};
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: EscolhaPagamentoScreen(
        loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste'}),
        totalProdutos: 8.70,
      )));
      await tester.pumpAndSettle();
      expect(find.text('Usar saldo cashback'), findsNothing);
      expect(find.text('Cashback'), findsNothing);
      expect(find.text('Total a pagar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => cliente);
  });
  for (final provedor in ['MERCADO_PAGO', 'ASAAS']) {
    testWidgets('ordem e provedor corretos para $provedor', (tester) async {
      tester.view.physicalSize = const Size(500, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'cliente_id': 1});
      const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
      final cliente = MockClient((request) async {
        final resposta = request.url.path.endsWith('/provedor')
            ? {'provedor_pagamento': provedor}
            : request.url.path.endsWith('/cashback/disponivel')
            ? {'ativo': true, 'saldo_disponivel': 5, 'valor_utilizavel': 3}
            : <String, dynamic>{};
        return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          home: EscolhaPagamentoScreen(
            loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste', 'emailcontato': 'teste@example.com', 'whatsapp': '11999999999'}),
            totalProdutos: 8.70,
          ),
        ));
        await tester.pumpAndSettle();
        final frase = provedor == 'MERCADO_PAGO'
            ? 'Os pagamentos são processados com segurança pelo Mercado Pago.'
            : 'Os pagamentos são processados com segurança pelo Asaas.';
        final textos = ['Resumo da compra', 'Pagamento PIX', 'Pagamento com cartão de crédito', frase, 'Política de compra de produto', 'Precisa de ajuda com seu pedido? Fale com o estabelecimento.'];
        for (final texto in textos) {
          expect(find.text(texto), findsOneWidget);
        }
        for (var i = 0; i < textos.length - 1; i++) {
          expect(tester.getTopLeft(find.text(textos[i])).dy, lessThan(tester.getTopLeft(find.text(textos[i + 1])).dy));
        }
        expect(find.text('E-mail'), findsOneWidget);
        expect(find.text('WhatsApp'), findsOneWidget);
        final cashback = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
        expect(find.text('Usar saldo cashback'), findsOneWidget);
        expect(cashback.value, isFalse);
        expect(cashback.onChanged, isNotNull);
        expect(find.textContaining('Uso nesta compra: R\$ 3,00'), findsOneWidget);
        await tester.tap(find.byType(SwitchListTile));
        await tester.pumpAndSettle();
        expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
        expect(find.text('- R\$ 3,00'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, () => cliente);
    });
  }
}
