import 'dart:convert';

import 'package:clubbar_cliente/config/app_config.dart';
import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/endereco_apple_pay.dart';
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
    'cidadecliente': 'Cidade',
    'ufcliente': 'SP',
  };

  test('exige os seis campos em formatos válidos e aceita S/N', () {
    expect(enderecoApplePayCompleto(enderecoCompleto), isTrue);
    expect(
      enderecoApplePayCompleto({...enderecoCompleto, 'nrendcliente': 'S/N'}),
      isTrue,
    );
    for (final campo in enderecoCompleto.keys.where(
      (c) => c != 'complcliente',
    )) {
      expect(
        enderecoApplePayCompleto({...enderecoCompleto, campo: '  '}),
        isFalse,
      );
    }
    for (final invalido in {
      'cepcliente': 'A12345678',
      'nrendcliente': '42B',
      'endcliente': '12345',
      'ufcliente': 'ZZ',
    }.entries) {
      expect(
        enderecoApplePayCompleto({
          ...enderecoCompleto,
          invalido.key: invalido.value,
        }),
        isFalse,
      );
    }
  });

  for (final pendente in ['bairrocliente', 'cepcliente', null]) {
    testWidgets(
      'Apple Pay usa o endereço salvo antes de autorizar: pendente=$pendente',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(500, 1100);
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
          'nrcpfcliente': '52998224725',
          'nrtelcliente': '11999990000',
          if (pendente != null) pendente: '',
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

        final httpMock = MockClient((request) async {
          final caminho = request.url.path;
          if (request.url.host == 'viacep.com.br') {
            if (caminho == '/ws/99999999/json/') {
              return http.Response('{"erro":true}', 200);
            }
            expect(caminho, '/ws/12345678/json/');
            return http.Response('{"localidade":"Cidade","uf":"SP"}', 200);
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
          await tester.ensureVisible(apple);
          await tester.tap(apple);
          await tester.pumpAndSettle();

          if (pendente != null) {
            expect(find.text('Endereço para Apple Pay'), findsOneWidget);
            expect(find.byType(TextFormField), findsOneWidget);
            expect(find.text('Pagar com Apple Pay'), findsNothing);
            await tester.tap(find.text('Salvar endereço'));
            await tester.pumpAndSettle();
            final campo = find.widgetWithText(
              TextFormField,
              pendente == 'cepcliente' ? 'CEP' : 'Bairro',
            );
            expect(
              find.text(
                pendente == 'cepcliente'
                    ? 'Informe um CEP válido'
                    : 'Informe um valor válido',
              ),
              findsOneWidget,
            );
            expect(salvamentos, 0);
            expect(autorizacoes, 0);
            expect(tentativas, 0);
            if (pendente == 'cepcliente') {
              await tester.enterText(campo, '99999999');
              await tester.tap(find.text('Salvar endereço'));
              await tester.pumpAndSettle();
              expect(find.textContaining('CEP não encontrado'), findsOneWidget);
              expect(salvamentos, 0);
              expect(autorizacoes, 0);
            }
            await tester.enterText(campo, enderecoCompleto[pendente] as String);
            await tester.tap(find.text('Salvar endereço'));
            await tester.pumpAndSettle();
            expect(find.text('Endereço para Apple Pay'), findsNothing);
            expect(salvamentos, 1);
            expect(autorizacoes, 0);
            expect(tentativas, 0);
            expect(find.text('Pagar com Apple Pay'), findsNothing);
            await tester.tap(apple);
            await tester.pumpAndSettle();
          }
          expect(find.text('Endereço para Apple Pay'), findsNothing);
          await tester.tap(find.text('Pagar com Apple Pay'));
          await tester.pumpAndSettle();
          expect(tentativas, 1);
          expect(perfil['bairrocliente'], 'Centro');
          expect(perfil['nrtelcliente'], '11999990000');
          expect(perfil['nrcpfcliente'], '52998224725');
          expect(salvamentos, pendente == null ? 0 : 1);
          await tester.pumpWidget(const SizedBox.shrink());
        }, () => httpMock);
      },
      skip: !AppConfig.isDev,
    );
  }
}
