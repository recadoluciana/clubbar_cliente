import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/cartao_salvo_dialog.dart';
import 'package:clubbar_cliente/screens/pagamento/escolha_pagamento_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/mercado_pago_cartao_salvo_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/mercado_pago_primeiro_cartao_screen.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mercadopago_sdk_flutter/mercadopago_sdk_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final (opcao, id) in [
    ('VISA •••• 1234', 'visa-1'),
    ('MASTER •••• 9876', 'master-2'),
    ('Usar outro cartão', null),
    ('Fechar', null),
  ]) {
    testWidgets('seleciona $opcao em tela pequena', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      EscolhaCartaoSalvo? resposta;
      var dialogoFechado = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  resposta = await showDialog<EscolhaCartaoSalvo>(
                    context: context,
                    builder: (_) => const CartaoSalvoDialog(
                      cartoes: [
                        {'id': 'visa-1', 'bandeira': 'visa', 'final': '1234'},
                        {
                          'id': 'master-2',
                          'bandeira': 'master',
                          'final': '9876',
                        },
                      ],
                    ),
                  );
                  dialogoFechado = true;
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('VISA •••• 1234'), findsOneWidget);
      expect(find.text('MASTER •••• 9876'), findsOneWidget);
      expect(find.text('Selecione o cartão desejado.'), findsOneWidget);
      expect(find.text('Usar cartão salvo'), findsNothing);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNWidgets(2));
      final outroCartao = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Usar outro cartão'),
      );
      expect(
        outroCartao.style?.backgroundColor?.resolve({}),
        Colors.green.shade800,
      );
      await tester.tap(
        opcao == 'Fechar' ? find.byTooltip('Fechar') : find.text(opcao),
      );
      await tester.pumpAndSettle();
      expect(dialogoFechado, isTrue);
      expect(resposta, opcao == 'Fechar' ? isNull : isNotNull);
      expect(resposta?.cartao?['id'], id);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('checkout usa o cartão tocado e permite desistir da seleção', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 2});
    FlutterSecureStorage.setMockInitialValues({'access_token': 'token-teste'});
    addTearDown(MercadoPagoSDK.shared.dispose);
    final cliente = MockClient((request) async {
      expect(request.method, 'GET');
      final dados = switch (request.url.path) {
        '/pagamentos/lojas/8/provedor' => {
          'provedor_pagamento': 'MERCADO_PAGO',
          'mercado_pago_public_key': 'TEST-chave',
        },
        '/clientes/me' => {
          'emailcliente': 'cliente@example.com',
          'nrcpfcliente': '52998224725',
          'nrtelcliente': '11999990000',
          'cepcliente': '12345678',
          'endcliente': 'Rua Teste',
          'nrendcliente': '42',
          'bairrocliente': 'Centro',
          'cidadecliente': 'São Paulo',
          'ufcliente': 'SP',
        },
        '/pagamentos/mercado-pago/cartoes-globais/lojas/8' => {
          'customer_id': 'cliente-teste',
          'public_key': 'TEST-chave-central',
          'cards': [
            {'id': 'visa-1', 'bandeira': 'visa', 'final': '1234'},
            {
              'id': 'master-2',
              'bandeira': 'master',
              'final': '9876',
              'issuer_id': 42,
            },
          ],
        },
        _ => <String, dynamic>{},
      };
      return http.Response(jsonEncode(dados), 200);
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: EscolhaPagamentoScreen(
            loja: Loja.fromJson({
              'loja_id': 8,
              'organizacao_id': 6,
              'nmloja': 'Loja Teste',
            }),
            totalProdutos: 10,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final botaoCartao = find.text('Cartão de crédito');
      Future<void> aguardarTransicao() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await tester.tap(botaoCartao);
      await aguardarTransicao();
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();
      expect(botaoCartao, findsOneWidget);
      expect(find.byType(MercadoPagoPrimeiroCartaoScreen), findsNothing);

      await tester.tap(botaoCartao);
      await aguardarTransicao();
      await tester.tap(find.text('MASTER •••• 9876'));
      await aguardarTransicao();
      final telaCartaoSalvo = find.byType(MercadoPagoCartaoSalvoScreen);
      expect(
        tester.widget<MercadoPagoCartaoSalvoScreen>(telaCartaoSalvo).cards,
        [
          {
            'id': 'master-2',
            'bandeira': 'master',
            'final': '9876',
            'issuer_id': '42',
          },
        ],
      );
      Navigator.of(tester.element(telaCartaoSalvo)).pop();
      await tester.pumpAndSettle();

      await tester.tap(botaoCartao);
      await aguardarTransicao();
      await tester.tap(find.text('Usar outro cartão'));
      await aguardarTransicao();
      expect(find.byType(MercadoPagoPrimeiroCartaoScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => cliente);
  });
}
