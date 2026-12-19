@TestOn('browser')
library;

// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:js' as js;

import 'package:clubbar_cliente/screens/pagamento/apple_pay_checkout_web.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final cpfSalvo in [true, false]) {
    testWidgets('carteira abre no toque e aguarda o CPF: $cpfSalvo', (
      tester,
    ) async {
      js.context['MP_DEVICE_SESSION_ID'] = 'dispositivo-teste';
      js.context['MercadoPago'] = js.context.callMethod('eval', [
        r'''
        (function () {
          return class MercadoPagoTeste {
            quickCheckout() {
              return {
                create(id, options) {
                  const botao = document.createElement('button');
                  document.getElementById(id).appendChild(botao);
                  const callbacks = options.applePay.callbacks;
                  const controle = {
                    cliques: 0,
                    resultado: 0,
                    tocar: () => botao.click(),
                    autorizar: () => callbacks.onTokenGenerated(
                      'token-teste', '', 'visa'
                    ).then(() => controle.resultado = 1, () => controle.resultado = -1)
                  };
                  botao.addEventListener('click', () => controle.cliques++);
                  window.applePayControleTeste = controle;
                  callbacks.onReady();
                  return Promise.resolve({unmount: () => botao.remove()});
                }
              };
            }
          };
        })()
        ''',
      ]);
      addTearDown(() {
        js.context.deleteProperty('MercadoPago');
        js.context.deleteProperty('applePayControleTeste');
        js.context.deleteProperty('MP_DEVICE_SESSION_ID');
      });

      final salvamento = Completer<bool>();
      final salvando = ValueNotifier(false);
      addTearDown(salvando.dispose);
      var preparacoes = 0;
      var confirmacoes = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: salvando,
              builder: (_, emAndamento, _) => ApplePayCheckoutScreen(
                publicKey: 'chave-teste',
                amount: 10,
                merchantId: 'merchant.teste',
                certificateId: 'certificado-teste',
                domainName: Uri.base.host,
                desabilitado: emAndamento,
                prepararPagamento: () {
                  preparacoes++;
                  salvando.value = true;
                  return salvamento.future.whenComplete(
                    () => salvando.value = false,
                  );
                },
                aoReiniciar: (_) {},
                onToken: (token, metodo, _) async {
                  expect(token, 'token-teste');
                  expect(metodo, 'visa');
                  confirmacoes++;
                  return true;
                },
              ),
            ),
          ),
        ),
      );
      for (
        var tentativa = 0;
        js.context['applePayControleTeste'] == null && tentativa < 20;
        tentativa++
      ) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      final controle = js.context['applePayControleTeste'] as js.JsObject;
      controle.callMethod('tocar');
      expect(controle['cliques'], 1);
      expect(preparacoes, 1);
      expect(salvamento.isCompleted, isFalse);

      await tester.pump();
      controle.callMethod('autorizar');
      await tester.pump();
      expect(controle['resultado'], 0);
      expect(confirmacoes, 0);

      salvamento.complete(cpfSalvo);
      await tester.pumpAndSettle();
      expect(preparacoes, 1);
      expect(confirmacoes, cpfSalvo ? 1 : 0);
      expect(controle['resultado'], cpfSalvo ? 1 : -1);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
