import 'dart:async';
import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/escolha_pagamento_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/mercado_pago_primeiro_cartao_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/pagamento_sucesso_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final (statusInicial, salvarComFalha) in [
    ('APPROVED', false),
    ('APPROVED', true),
    ('REJECTED', false),
    ('PENDING', false),
    ('TIMEOUT', false),
  ]) {
    testWidgets(
      'Primeira compra com cartão • $statusInicial • falha ao salvar $salvarComFalha',
      (tester) async {
        tester.view.physicalSize = const Size(500, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({'cliente_id': 2});
        const canal = MethodChannel(
          'plugins.it_nomads.com/flutter_secure_storage',
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          canal,
          (_) async => 'token',
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            canal,
            null,
          ),
        );
        var consultas = 0;
        final cobrancas = <Map<String, dynamic>>[];
        final cartoesSalvos = <Map<String, dynamic>>[];
        final client = MockClient((request) async {
          final path = request.url.path;
          Object resposta = <String, dynamic>{};
          if (path.endsWith('/provedor')) {
            resposta = {
              'provedor_pagamento': 'MERCADO_PAGO',
              'mercado_pago_public_key': 'TEST-tokenization12345',
            };
          } else if (path.contains('/cartoes-globais/')) {
            if (request.method == 'POST') {
              cartoesSalvos.add(
                jsonDecode(request.body) as Map<String, dynamic>,
              );
              if (salvarComFalha) return http.Response('{}', 503);
            }
            resposta = {'public_key': 'TEST-tokenization12345', 'cards': []};
          } else if (path.endsWith('/cashback/disponivel')) {
            resposta = {
              'ativo': false,
              'saldo_disponivel': 0,
              'valor_utilizavel': 0,
            };
          } else if (path.endsWith('/clientes/me')) {
            resposta = {
              'emailcliente': 'teste@example.com',
              'nrcpfcliente': '12345678909',
            };
          } else if (path.endsWith('/pagar-mercado-pago')) {
            cobrancas.add(jsonDecode(request.body) as Map<String, dynamic>);
            if (statusInicial == 'TIMEOUT') {
              return Completer<http.Response>().future;
            }
            resposta = {'pagamento_id': '123', 'status': statusInicial};
          } else if (path.endsWith('/mercado-pago/status/123')) {
            consultas++;
            resposta = {'status': 'PAGO', 'cashback_gerado': 0.24};
          } else if (path.contains('quantidade')) {
            resposta = {'quantidade': 0};
          }
          return http.Response(
            jsonEncode(resposta),
            200,
            headers: {'content-type': 'application/json'},
          );
        });
        await http.runWithClient(() async {
          await tester.pumpWidget(
            MaterialApp(
              home: EscolhaPagamentoScreen(
                loja: Loja.fromJson({
                  'loja_id': 8,
                  'organizacao_id': 6,
                  'nmloja': 'Copo a Copo',
                }),
                totalProdutos: 10,
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Cartão de crédito'));
          await tester.pumpAndSettle();
          final formulario = find.byType(MercadoPagoPrimeiroCartaoScreen);
          expect(formulario, findsOneWidget);
          final tela = tester.widget<MercadoPagoPrimeiroCartaoScreen>(
            formulario,
          );
          final confirmacao = tela.confirmarPrimeiroPagamento({
            'token': 'token-cobranca',
            'payment_method_id': 'visa',
            'issuer_id': '12',
            'payer': {
              'email': 'teste@example.com',
              'identification': {'number': '12345678909'},
            },
          });
          if (statusInicial == 'TIMEOUT') {
            await tester.pump();
            await tester.pump(const Duration(seconds: 45));
          }
          final aprovado = await confirmacao;
          expect(aprovado, statusInicial == 'APPROVED');
          expect(cobrancas, hasLength(1));
          expect(cartoesSalvos, isEmpty);
          expect(
            await tela.confirmarPrimeiroPagamento({'token': 'outro-token'}),
            isFalse,
          );
          Navigator.of(tester.element(formulario))
              .pop({'token_para_salvar': aprovado ? 'token-salvar' : null});
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(cobrancas, hasLength(1));
          expect(cobrancas.single['card_token'], 'token-cobranca');
          expect(cobrancas.single['issuer_id'], '12');
          if (aprovado) {
            expect(cartoesSalvos.single['token'], 'token-salvar');
          } else {
            expect(cartoesSalvos, isEmpty);
          }
          if (statusInicial == 'APPROVED' || statusInicial == 'PENDING') {
            expect(consultas, 1);
            expect(find.byType(PagamentoSucessoScreen), findsOneWidget);
            expect(
              find.text('Ver item comprado na sua carteira'),
              findsOneWidget,
            );
            expect(
              tester
                  .widget<PagamentoSucessoScreen>(
                    find.byType(PagamentoSucessoScreen),
                  )
                  .cashbackGerado,
              0.24,
            );
          } else {
            expect(consultas, 0);
            expect(find.byType(PagamentoSucessoScreen), findsNothing);
          }
          if (statusInicial == 'TIMEOUT') {
            expect(
              find.textContaining('confira se a compra apareceu na carteira'),
              findsOneWidget,
            );
          }
        }, () => client);
      },
    );
  }
}
