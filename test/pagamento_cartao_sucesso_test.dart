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
  const dadosTitular = {'email': 'titular@example.com', 'cpf': '98765432100'};
  for (final (statusInicial, erroAoSalvar, cpfCadastrado) in [
    ('APPROVED', 0, true),
    ('APPROVED', 0, false),
    ('APPROVED', 503, true),
    ('APPROVED', 409, true),
    ('REJECTED', 0, true),
    ('PENDING', 0, true),
    ('TIMEOUT', 0, true),
    ('SEM_COBRANCA', 0, true),
    ('SEM_COBRANCA', 0, false),
    ('CPF_NO_CHECKOUT', 0, false),
  ]) {
    testWidgets(
      'Fluxo com cartão • $statusInicial • erro ao salvar $erroAoSalvar • CPF cadastrado $cpfCadastrado',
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
        var emailConfirmado = false;
        final pedidosDeConfirmacao = <String>[];
        final cobrancas = <Map<String, dynamic>>[];
        final cartoesSalvos = <Map<String, dynamic>>[];
        final cpfsCadastrados = <String>[];
        var tentativasCpf = 0;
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
              if (erroAoSalvar == 503) return http.Response('{}', 503);
              if (erroAoSalvar == 409 && !emailConfirmado) {
                return http.Response(
                  jsonEncode({
                    'detail': 'Confirme seu e-mail antes de salvar um cartão.',
                  }),
                  409,
                );
              }
            }
            resposta = {'public_key': 'TEST-tokenization12345', 'cards': []};
          } else if (path.endsWith('/cashback/disponivel')) {
            resposta = {
              'ativo': false,
              'saldo_disponivel': 0,
              'valor_utilizavel': 0,
            };
          } else if (path.endsWith('/clientes/me/cpf')) {
            expect(request.method, 'PUT');
            final dados = jsonDecode(request.body) as Map<String, dynamic>;
            expect(dados, {'nrcpfcliente': '52998224725'});
            tentativasCpf++;
            if (statusInicial == 'CPF_NO_CHECKOUT' && tentativasCpf == 1) {
              return http.Response(
                jsonEncode({'detail': 'Não foi possível salvar o CPF. Tente novamente.'}),
                503,
              );
            }
            cpfsCadastrados.add(dados['nrcpfcliente'] as String);
            resposta = dados;
          } else if (path.endsWith('/clientes/me')) {
            expect(request.method, 'GET');
            resposta = {
              'emailcliente': 'teste@example.com',
              'email_confirmado': emailConfirmado,
              'nrcpfcliente': cpfCadastrado
                  ? '12345678909'
                  : cpfsCadastrados.firstOrNull,
            };
          } else if (path.endsWith('/me/confirmacao-email')) {
            pedidosDeConfirmacao.add(request.body);
            resposta = {'confirmado': false};
          } else if (path.endsWith('/me/confirmacao-email/verificar')) {
            expect(jsonDecode(request.body), {'codigo': '12345678'});
            emailConfirmado = true;
            resposta = {'confirmado': true};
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
          final campoCpf = find.widgetWithText(TextFormField, 'Seu CPF');
          final salvarCpf = find.text('Salvar CPF');
          expect(campoCpf, cpfCadastrado ? findsNothing : findsOneWidget);
          final cpfCliente = cpfCadastrado ? '12345678909' : '52998224725';

          Future<void> confirmarEmail() async {
            await tester.tap(find.text('Enviar código'));
            await tester.pumpAndSettle();
            await tester.enterText(find.byType(TextField), '12345678');
            await tester.pump();
            await tester.tap(find.text('Confirmar código'));
            await tester.pump();
            await tester.pump(const Duration(seconds: 1));
            expect(emailConfirmado, isTrue);
            expect(pedidosDeConfirmacao, ['']);
          }

          if (statusInicial == 'CPF_NO_CHECKOUT') {
            final cadastrar = find.text('Cadastrar método de pagamento');
            expect(
              tester.getTopLeft(campoCpf).dy,
              greaterThan(tester.getBottomLeft(cadastrar).dy),
            );
            await tester.enterText(campoCpf, '529.982.247-25');
            await tester.tap(salvarCpf);
            await tester.pumpAndSettle();
            expect(campoCpf, findsOneWidget);
            expect(cpfsCadastrados, isEmpty);
            expect(
              find.text('Não foi possível salvar o CPF. Tente novamente.'),
              findsOneWidget,
            );
            await tester.tap(salvarCpf);
            await tester.pumpAndSettle();
            expect(campoCpf, findsNothing);
            expect(cpfsCadastrados, [cpfCliente]);
            expect(find.text('Cartão de crédito'), findsOneWidget);
            expect(find.text('CPF salvo no cadastro.'), findsOneWidget);
            expect(cobrancas, isEmpty);
            expect(cartoesSalvos, isEmpty);
            return;
          }

          if (!cpfCadastrado) {
            await tester.enterText(campoCpf, cpfCliente);
            await tester.tap(salvarCpf);
            await tester.pumpAndSettle();
            expect(campoCpf, findsNothing);
            expect(cpfsCadastrados, [cpfCliente]);
            expect(cobrancas, isEmpty);
          }

          if (statusInicial == 'SEM_COBRANCA') {
            await tester.tap(find.text('Cadastrar método de pagamento'));
            await tester.pumpAndSettle();
            await confirmarEmail();
            final formulario = find.byType(MercadoPagoPrimeiroCartaoScreen);
            final tela = tester.widget<MercadoPagoPrimeiroCartaoScreen>(
              formulario,
            );
            expect(tela.somenteSalvar, isTrue);
            expect(tela.documento, cpfCliente);
            expect(tela.confirmarPrimeiroPagamento, isNull);
            Navigator.of(tester.element(formulario)).pop({
              'token_para_salvar': 'token-avulso',
              'dados_cartao': dadosTitular,
            });
            await tester.pumpAndSettle();
            expect(cartoesSalvos, [
              {'token': 'token-avulso', 'dados_cartao': dadosTitular},
            ]);
            expect(cpfsCadastrados, cpfCadastrado ? [] : [cpfCliente]);
            expect(cobrancas, isEmpty);
            expect(consultas, 0);
            expect(
              find.text('Cartão salvo para próximas compras.'),
              findsOneWidget,
            );
            return;
          }

          await tester.tap(find.text('Cartão de crédito'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          final formulario = find.byType(MercadoPagoPrimeiroCartaoScreen);
          expect(formulario, findsOneWidget);
          final tela = tester.widget<MercadoPagoPrimeiroCartaoScreen>(
            formulario,
          );
          expect(tela.documento, cpfCliente);
          final confirmacao = tela.confirmarPrimeiroPagamento!({
            'token': 'token-cobranca',
            'payment_method_id': 'visa',
            'issuer_id': '12',
            'payer': {
              'email': dadosTitular['email'],
              'identification': {'number': dadosTitular['cpf']},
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
            await tela.confirmarPrimeiroPagamento!({'token': 'outro-token'}),
            isFalse,
          );
          Navigator.of(tester.element(formulario)).pop({
            'token_para_salvar': aprovado ? 'token-salvar' : null,
            'dados_cartao': dadosTitular,
          });
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(cobrancas, hasLength(1));
          expect(cobrancas.single['card_token'], 'token-cobranca');
          expect(cobrancas.single['issuer_id'], '12');
          expect(cobrancas.single['payer_email'], dadosTitular['email']);
          expect(cobrancas.single['payer_document'], dadosTitular['cpf']);
          expect(cpfsCadastrados, cpfCadastrado ? [] : [cpfCliente]);
          if (aprovado) {
            expect(cartoesSalvos.single, {
              'token': 'token-salvar',
              'dados_cartao': dadosTitular,
            });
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
          if (erroAoSalvar == 409) {
            expect(
              find.text('Confirme seu e-mail antes de salvar um cartão.'),
              findsOneWidget,
            );
            await tester.tap(find.text('Confirmar e-mail'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            await confirmarEmail();
            expect(cartoesSalvos, [
              {'token': 'token-salvar', 'dados_cartao': dadosTitular},
              {'token': 'token-salvar', 'dados_cartao': dadosTitular},
            ]);
            expect(cobrancas, hasLength(1));
            expect(
              find.text('Cartão salvo para próximas compras.'),
              findsOneWidget,
            );
          }
        }, () => client);
      },
    );
  }
}
