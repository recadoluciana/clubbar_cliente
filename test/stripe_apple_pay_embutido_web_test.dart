@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:clubbar_cliente/screens/pagamento/stripe_apple_pay_embutido_web.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

class _RegistroDoElemento extends ui_web.PlatformViewRegistry {
  _RegistroDoElemento(this.elemento);

  final web.HTMLElement elemento;

  @override
  Object getViewById(int viewId) => elemento;
}

void main() {
  testWidgets(
    'mostra o botão embutido apenas quando a Stripe sinaliza prontidão',
    (tester) async {
      final preparacao = Completer<({Uri url, String? referencia})?>();
      final url = Uri.parse('https://127.0.0.1:1/apple-pay?embutido=true');
      final preparando = find.text('Preparando');
      final alternativo = find.text('Abrir Apple Pay');
      var aberturaAlternativa = 0;
      final frame = web.HTMLIFrameElement();
      ui_web.debugOverridePlatformViewRegistry(_RegistroDoElemento(frame));
      final mensageiro = tester.binding.defaultBinaryMessenger;
      mensageiro.setMockMethodCallHandler(
        SystemChannels.platform_views,
        (_) async => null,
      );
      addTearDown(() {
        ui_web.debugOverridePlatformViewRegistry(null);
        mensageiro.setMockMethodCallHandler(
          SystemChannels.platform_views,
          null,
        );
        frame.remove();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StripeApplePayEmbutido(
              preparar: () => preparacao.future,
              preparando: const SizedBox(height: 56, child: Text('Preparando')),
              alternativo: TextButton(
                onPressed: () => aberturaAlternativa++,
                child: const Text('Abrir Apple Pay'),
              ),
              bloqueado: false,
              aoProcessar: (_) {},
            ),
          ),
        ),
      );
      expect(preparando, findsOneWidget);
      expect(alternativo, findsNothing);

      preparacao.complete((url: url, referencia: null));
      await tester.pumpAndSettle();
      expect(find.byType(HtmlElementView), findsOneWidget);
      frame.src = 'about:blank';
      web.document.body!.append(frame);
      final origem = frame.contentWindow!;
      expect(frame.style.opacity, '0');
      expect(frame.style.pointerEvents, 'none');
      expect(preparando, findsOneWidget);

      void informarEstado(String estado) {
        web.window.dispatchEvent(
          web.MessageEvent(
            'message',
            web.MessageEventInit(
              origin: url.origin,
              source: origem,
              data: jsonEncode({'tipo': 'clubbar-apple-pay', 'estado': estado})
                  .toJS,
            ),
          ),
        );
      }

      informarEstado('pronto');
      await tester.pump();
      expect(frame.style.opacity, '1');
      expect(frame.style.pointerEvents, 'auto');
      expect(preparando, findsNothing);
      expect(alternativo, findsNothing);

      informarEstado('indisponivel');
      await tester.pump();
      expect(alternativo, findsOneWidget);
      await tester.tap(alternativo);
      expect(aberturaAlternativa, 1);
    },
  );

  testWidgets(
    'Apple Pay direto monta a Stripe no elemento do próprio checkout',
    (tester) async {
      final caixa = web.HTMLDivElement();
      final montagem = Completer<void>();
      final url = Uri.parse(
        'https://api.clubbar.com.br/pagamentos/apple-pay/stripe/checkout?embutido=true#teste-local',
      );
      const nomeFuncao = 'clubbarMontarApplePayStripe';
      ui_web.debugOverridePlatformViewRegistry(_RegistroDoElemento(caixa));
      final mensageiro = tester.binding.defaultBinaryMessenger;
      mensageiro.setMockMethodCallHandler(
        SystemChannels.platform_views,
        (_) async => null,
      );
      final montar =
          ((JSObject elemento, JSString endereco, JSFunction avisar) {
            expect(elemento, caixa);
            expect(endereco.toDart, url.toString());
            avisar.callAsFunction(null, 'pronto'.toJS, ''.toJS);
            montagem.complete();
            return (() {}).toJS;
          }).toJS;
      web.window.setProperty(nomeFuncao.toJS, montar);
      addTearDown(() {
        web.window.delete(nomeFuncao.toJS);
        ui_web.debugOverridePlatformViewRegistry(null);
        mensageiro.setMockMethodCallHandler(
          SystemChannels.platform_views,
          null,
        );
        caixa.remove();
      });
      web.document.body!.append(caixa);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StripeApplePayEmbutido(
              direto: true,
              preparar: () async => (url: url, referencia: null),
              preparando: const Text('Preparando'),
              alternativo: const Text('Tentar novamente'),
              bloqueado: false,
              aoProcessar: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final vista = tester.widget<HtmlElementView>(
        find.byType(HtmlElementView),
      );
      expect(vista.creationParams, {'tagName': 'div'});
      await tester.runAsync(
        () => montagem.future.timeout(const Duration(seconds: 2)),
      );
      await tester.pump();
      expect(caixa.style.pointerEvents, 'auto');
      expect(find.text('Preparando'), findsNothing);
      expect(find.text('Tentar novamente'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
