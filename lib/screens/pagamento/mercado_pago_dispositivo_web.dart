import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

String? _idValido(Object? valor) {
  if (valor is! String) return null;
  final id = valor.trim();
  // O identificador do SDK segue em um cabeçalho HTTP.
  if (id.isEmpty ||
      id == 'undefined' ||
      id == 'null' ||
      RegExp(r'[^!-~]').hasMatch(id)) {
    return null;
  }
  return id;
}

String? _lerId(JSObject? janela) {
  try {
    final id = janela?.getProperty<JSAny?>('MP_DEVICE_SESSION_ID'.toJS);
    if (id == null || !id.isA<JSString>()) return null;
    return _idValido((id as JSString).toDart);
  } catch (_) {
    // O navegador pode restringir a leitura do identificador.
    return null;
  }
}

Future<String?> obterDispositivoMercadoPago(
  web.HTMLIFrameElement formulario, {
  required bool cartaoSalvo,
  Object? idDoSdk,
}) async {
  // O identificador pode ficar pronto depois da tokenização do CVV.
  // Só repetimos a leitura local, nunca a tokenização ou a cobrança.
  for (var tentativa = 0; ; tentativa++) {
    // O SDK roda dentro do formulário, que pode ter sua própria sessão.
    final id =
        _lerId(formulario.contentWindow) ??
        _idValido(idDoSdk) ??
        _lerId(web.window);
    if (id != null || !cartaoSalvo || tentativa >= 8) return id;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}
