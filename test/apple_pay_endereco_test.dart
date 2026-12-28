import 'dart:async';
import 'dart:convert';

import 'package:clubbar_cliente/config/app_config.dart';
import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/dados_pagamento.dart';
import 'package:clubbar_cliente/screens/pagamento/escolha_pagamento_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const enderecoCompleto = <String, dynamic>{
    'endcliente': 'Rua Teste',
    'nrendcliente': '42',
    'complcliente': 'Apto 1',
    'bairrocliente': 'Centro',
    'cepcliente': '12345678',
    'cidadecliente': 'Três Pontas',
    'ufcliente': 'SP',
  };

  test('exige os seis campos em formatos válidos e aceita S/N', () {
    bool completo(Map<String, dynamic> endereco) => dadosPagamentoCompletos({
      ...endereco,
      'nrcpfcliente': '52998224725',
      'nrtelcliente': '11999990000',
    }, DadosParaPagamento.applePay);
    expect(completo(enderecoCompleto), isTrue);
    expect(completo({...enderecoCompleto, 'nrendcliente': 'S/N'}), isTrue);
    for (final campo in enderecoCompleto.keys.where(
      (c) => c != 'complcliente',
    )) {
      expect(completo({...enderecoCompleto, campo: '  '}), isFalse);
    }
    for (final invalido in {
      'cepcliente': 'A12345678',
      'nrendcliente': '42B',
      'endcliente': '12345',
      'ufcliente': 'ZZ',
    }.entries) {
      expect(
        completo({...enderecoCompleto, invalido.key: invalido.value}),
        isFalse,
      );
    }
  });

  for (final pendente in ['bairrocliente', 'cepcliente', 'todos', null]) {
    testWidgets(
      'Apple Pay usa o endereço salvo antes de autorizar: pendente=$pendente',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = pendente == 'todos'
            ? const Size(390, 664)
            : const Size(500, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({'cliente_id': 2});
        final canais = tester.binding.defaultBinaryMessenger;
        const storage = MethodChannel(
          'plugins.it_nomads.com/flutter_secure_storage',
        );
        const applePay = MethodChannel('clubbar/apple_pay');
        canais.setMockMethodCallHandler(storage, (_) async => 'sessao-teste');

        var perfil = <String, dynamic>{
          ...enderecoCompleto,
          'nmcliente': 'Compradora',
          'emailcliente': 'teste@example.com',
          'nrcpfcliente': pendente == 'todos' ? '' : '52998224725',
          'nrtelcliente': pendente == 'todos' ? '' : '11999990000',
          'idcidadeibge': 3156908,
          if (pendente == 'todos')
            for (final campo in enderecoCompleto.keys)
              if (campo != 'complcliente') campo: '',
          if (pendente != null && pendente != 'todos') pendente: '',
        };
        var salvamentos = 0;
        var autorizacoes = 0;
        var tentativas = 0;
        canais.setMockMethodCallHandler(applePay, (chamada) async {
          switch (chamada.method) {
            case 'isAvailable':
              return true;
            case 'start':
              expect(perfil['bairrocliente'], 'Centro');
              expect(perfil['nrcpfcliente'], '52998224725');
              expect(perfil['nrtelcliente'], '11999990000');
              expect(salvamentos, pendente == null ? 0 : 1);
              autorizacoes++;
              return {
                'sessionId': 'sessao-apple-teste',
                'token': 'token-apple-teste',
                'paymentMethodId': 'visa',
              };
            case 'complete':
              expect(chamada.arguments['success'], isFalse);
              return null;
          }
        });
        addTearDown(() {
          canais.setMockMethodCallHandler(storage, null);
          canais.setMockMethodCallHandler(applePay, null);
        });

        var consultasCep = 0;
        final consultaAtrasada = Completer<http.Response>();
        final httpMock = MockClient((request) async {
          final caminho = request.url.path;
          if (request.url.host == 'viacep.com.br') {
            consultasCep++;
            if (caminho == '/ws/99999999/json/') {
              return http.Response('{"erro":true}', 200);
            }
            if (caminho == '/ws/87654321/json/') {
              return consultaAtrasada.future;
            }
            expectSync(caminho, '/ws/12345678/json/');
            return http.Response(
              jsonEncode({
                'logradouro': pendente == 'todos' ? 'Rua Teste' : 'Outra Rua',
                'bairro': pendente == 'todos' ? 'Centro' : 'Outro Bairro',
                'localidade': 'Três Pontas',
                'uf': 'SP',
              }),
              200,
            );
          }
          if (caminho.endsWith('/clientes/me/endereco-cobranca')) {
            expect(request.method, 'PUT');
            expect(autorizacoes, 0);
            final endereco = jsonDecode(request.body) as Map<String, dynamic>;
            expect(endereco, enderecoCompleto);
            perfil = {...perfil, ...endereco};
            salvamentos++;
            return http.Response('{}', 200);
          }
          if (caminho == '/clientes/me' && request.method == 'PUT') {
            expect(pendente, 'todos');
            expect(autorizacoes, 0);
            final dados = jsonDecode(request.body) as Map<String, dynamic>;
            expect(dados, containsPair('nrcpfcliente', '52998224725'));
            expect(dados, containsPair('nrtelcliente', '11999990000'));
            expect(dados, containsPair('idcidadeibge', 3156908));
            expect(dados, containsPair('complcliente', 'Apto 1'));
            perfil = {...perfil, ...dados};
            salvamentos++;
            return http.Response('{}', 200);
          }
          if (caminho.endsWith('/pagamentos/pagar-mercado-pago')) {
            expect(autorizacoes, 1);
            tentativas++;
            return http.Response('{"status":"REJECTED"}', 200);
          }
          final resposta = switch (caminho) {
            '/clientes/me' => perfil,
            final path when path.endsWith('/provedor') => {
              'provedor_pagamento': 'MERCADO_PAGO',
              'mercado_pago_public_key': 'chave-de-teste',
              'apple_pay_produtos': true,
            },
            _ => <String, dynamic>{},
          };
          return http.Response(jsonEncode(resposta), 200);
        });

        await http.runWithClient(() async {
          await tester.pumpWidget(
            MaterialApp(
              builder: (_, child) =>
                  MaterialUiCompatibilityBridge(child: child!),
              home: EscolhaPagamentoScreen(
                loja: Loja.fromJson({
                  'loja_id': 8,
                  'organizacao_id': 6,
                  'nmloja': 'Copo a Copo',
                }),
                totalProdutos: 6,
              ),
            ),
          );
          await tester.pumpAndSettle();
          final apple = find.widgetWithText(ElevatedButton, 'Apple Pay');
          expect(find.widgetWithText(TextFormField, 'CPF'), findsNothing);
          await tester.ensureVisible(apple);
          await tester.tap(apple);
          await tester.pumpAndSettle();

          if (pendente != null) {
            final salvar = find.text('Salvar e continuar');
            expect(find.text('Dados para Apple Pay'), findsOneWidget);
            expect(
              find.byType(TextFormField),
              findsNWidgets(pendente == 'todos' ? 8 : 1),
            );
            expect(find.text('Pagar com Apple Pay'), findsNothing);
            await tester.ensureVisible(salvar);
            await tester.tap(salvar);
            await tester.pumpAndSettle();
            final precisaCep = pendente != 'bairrocliente';
            Finder campo(String rotulo) =>
                find.widgetWithText(TextFormField, rotulo);
            expect(
              find.text(
                precisaCep
                    ? 'Informe um CEP válido'
                    : 'Informe um valor válido',
              ),
              findsAtLeastNWidgets(1),
            );
            expect(salvamentos, 0);
            expect(autorizacoes, 0);
            expect(tentativas, 0);
            if (pendente == 'cepcliente') {
              await tester.enterText(campo('CEP'), '99999999');
              await tester.pumpAndSettle();
              expect(find.textContaining('CEP não encontrado'), findsOneWidget);
              expect(salvamentos, 0);
              expect(autorizacoes, 0);
            }
            if (pendente == 'todos') {
              expect(find.text('Informe um CPF válido'), findsOneWidget);
              expect(
                find.text('Informe um telefone válido com DDD'),
                findsOneWidget,
              );
              await tester.enterText(campo('CPF'), '52998224725');
              await tester.enterText(
                campo('Telefone com DDD'),
                '+55 (11) 99999-0000',
              );
              await tester.enterText(campo('CEP'), '87654321');
              await tester.pump();
            }
            await tester.enterText(
              campo(precisaCep ? 'CEP' : 'Bairro'),
              precisaCep ? '12345678' : 'Centro',
            );
            await tester.pumpAndSettle();
            if (pendente == 'todos') {
              expect(
                tester.widget<TextFormField>(campo('CEP')).controller!.text,
                '12345678',
              );
              expect(consultasCep, 2);
              consultaAtrasada.complete(
                http.Response(
                  '{"logradouro":"Rua Antiga","bairro":"Bairro Antigo","localidade":"Cidade Antiga","uf":"MG"}',
                  200,
                ),
              );
              await tester.pumpAndSettle();
              for (final info in {
                'Rua': 'Rua Teste',
                'Bairro': 'Centro',
                'Cidade': 'Três Pontas',
                'UF': 'SP',
                'Número': '',
              }.entries) {
                expect(
                  tester
                      .widget<TextFormField>(campo(info.key))
                      .controller!
                      .text,
                  info.value,
                );
              }
              await tester.ensureVisible(salvar);
              await tester.tap(salvar);
              await tester.pumpAndSettle();
              expect(find.text('Informe um número ou S/N'), findsOneWidget);
              expect(salvamentos, 0);
              expect(autorizacoes, 0);
              await tester.enterText(campo('Número'), '42');
            }
            await tester.ensureVisible(salvar);
            await tester.tap(salvar);
            await tester.pumpAndSettle();
            expect(find.text('Dados para Apple Pay'), findsNothing);
            expect(salvamentos, 1);
            expect(autorizacoes, 0);
            expect(tentativas, 0);
            expect(find.text('Pagar com Apple Pay'), findsNothing);
            await tester.ensureVisible(apple);
            await tester.tap(apple);
            await tester.pumpAndSettle();
          }
          expect(find.text('Dados para Apple Pay'), findsNothing);
          await tester.tap(find.text('Pagar com Apple Pay'));
          await tester.pumpAndSettle();
          expect(tentativas, 1);
          expect(perfil['bairrocliente'], 'Centro');
          expect(perfil['nrtelcliente'], '11999990000');
          expect(perfil['nrcpfcliente'], '52998224725');
          expect(salvamentos, pendente == null ? 0 : 1);
          expect(
            consultasCep,
            ['todos', 'cepcliente'].contains(pendente) ? 2 : 0,
          );
          await tester.pumpWidget(const SizedBox.shrink());
        }, () => httpMock);
      },
      skip: !AppConfig.isDev,
    );
  }
}
