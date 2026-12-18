@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:clubbar_cliente/screens/pagamento/mercado_pago_dispositivo_web.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

void main() {
  final chave = 'MP_DEVICE_SESSION_ID'.toJS;
  late web.HTMLIFrameElement formulario;
  late JSObject janela;
  late JSAny? anterior;

  setUp(() async {
    anterior = web.window.getProperty<JSAny?>(chave);
    web.window.setProperty(chave, null);
    formulario = web.HTMLIFrameElement()
      ..srcdoc = '<!doctype html><body></body>'.toJS;
    final carregado = formulario.onLoad.first;
    web.document.body!.appendChild(formulario);
    await carregado;
    janela = formulario.contentWindow!;
  });

  tearDown(() {
    formulario.remove();
    web.window.setProperty(chave, anterior);
  });

  test(
    'prioriza a sessão atual do formulário e não reutiliza a anterior',
    () async {
      web.window.setProperty(chave, 'sessao-pagina'.toJS);
      janela.setProperty(chave, ' sessao-formulario '.toJS);
      expect(
        await obterDispositivoMercadoPago(formulario, cartaoSalvo: true),
        'sessao-formulario',
      );
      janela.setProperty(chave, ' '.toJS);
      expect(
        await obterDispositivoMercadoPago(formulario, cartaoSalvo: true),
        'sessao-pagina',
      );
    },
  );

  test('aguarda o identificador do cartão salvo se o SDK demorar', () async {
    final id = obterDispositivoMercadoPago(formulario, cartaoSalvo: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    janela.setProperty(chave, 'sessao-atrasada'.toJS);
    expect(await id, 'sessao-atrasada');
  });

  test('sem identificação o cliente continua sem fabricar um código', () async {
    janela.setProperty(chave, 'sessao\r\ninvalida'.toJS);
    web.window.setProperty(chave, 'undefined'.toJS);
    expect(
      await obterDispositivoMercadoPago(formulario, cartaoSalvo: true),
      isNull,
    );
  });

  test('preserva o identificador fornecido pelo SDK', () async {
    expect(
      await obterDispositivoMercadoPago(
        formulario,
        cartaoSalvo: false,
        idDoSdk: 'sessao-sdk',
      ),
      'sessao-sdk',
    );
    expect(
      await obterDispositivoMercadoPago(
        formulario,
        cartaoSalvo: false,
        idDoSdk: 123,
      ),
      isNull,
    );
  });
}
