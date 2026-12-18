import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

String? _idValido(Object? valor) {
  if (valor is! String) return null;
  final id = valor.trim();
  // O identificador do SDK segue em um cabeçalho HTTP.
  if (id.isEmpty ||
      id.toLowerCase() == 'undefined' ||
      id.toLowerCase() == 'null' ||
      id.length > 512 ||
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

String? lerDispositivoMercadoPago() => _lerId(web.window);

Future<String?> obterDispositivoMercadoPago({
  web.HTMLIFrameElement? formulario,
  Object? idDoSdk,
  bool aguardar = true,
}) async {
  final recebido = _idValido(idDoSdk);
  if (recebido != null) return recebido;
  // O SDK pode concluir a coleta depois de tokenizar o pagamento.
  // Só repetimos a leitura local, nunca a tokenização ou a cobrança.
  for (var tentativa = 0; ; tentativa++) {
    // O SDK roda dentro do formulário, que pode ter sua própria sessão.
    final id = _lerId(formulario?.contentWindow) ?? lerDispositivoMercadoPago();
    if (id != null || !aguardar || tentativa >= 8) return id;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}
