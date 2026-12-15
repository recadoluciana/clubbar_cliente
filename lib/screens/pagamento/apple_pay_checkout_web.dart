// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

@JS('ApplePaySession.canMakePayments')
external JSBoolean _canMakePayments();

bool applePayDisponivelNoDispositivo() {
  try {
    return _canMakePayments().toDart;
  } catch (_) {
    return false;
  }
}

Future<bool> verificarApplePayDisponivelNoDispositivo() async =>
    applePayDisponivelNoDispositivo();

class ApplePayCheckoutScreen extends StatefulWidget {
  const ApplePayCheckoutScreen({
    super.key,
    required this.publicKey,
    required this.amount,
    required this.merchantId,
    required this.certificateId,
    required this.domainName,
    required this.onToken,
  });

  final String publicKey;
  final double amount;
  final String merchantId;

  /// Mercado Pago's public certificate hash.
  final String certificateId;
  final String domainName;

  /// Return true only when the backend has confirmed approval.
  final Future<bool> Function(String token, String paymentMethodId) onToken;

  @override
  State<ApplePayCheckoutScreen> createState() => _ApplePayCheckoutScreenState();
}

class _ApplePayCheckoutScreenState extends State<ApplePayCheckoutScreen> {
  late final html.IFrameElement _frame;
  late final String _nonce;
  late final String _viewId;
  StreamSubscription<html.MessageEvent>? _messages;
  bool _processing = false;
  bool _finished = false;
  bool _awaitingAck = false;
  Timer? _ackTimer;
  String _status = 'Carregando Apple Pay...';

  @override
  void initState() {
    super.initState();
    final bytes = Uint8List(32);
    html.window.crypto!.getRandomValues(bytes);
    _nonce = base64UrlEncode(bytes);
    _viewId = 'apple-pay-$_nonce';
    final cfg = jsonEncode({
      'key': widget.publicKey,
      'amount': widget.amount.isFinite ? widget.amount.toStringAsFixed(2) : '',
      'merchant': widget.merchantId,
      'certificate': widget.certificateId,
      'domain': widget.domainName,
      'nonce': _nonce,
    }).replaceAll('<', r'\u003c');
    _frame = html.IFrameElement()
      ..style.border = '0'
      ..style.width = '100%'
      ..style.height = '100%'
      ..setAttribute('allow', 'payment')
      ..srcdoc =
          '''<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><script src="https://sdk.mercadopago.com/js/v2"></script></head><body><div id="payment-container"></div><script>
const cfg = $cfg;
const parentLocation = parent.location;
const origin = parentLocation.origin;
function send(type, extra = {}) { parent.postMessage(JSON.stringify({type, nonce:cfg.nonce, ...extra}), origin); }
let pending = false;
window.addEventListener('message', event => {
  if (event.source !== parent || event.origin !== origin || typeof event.data !== 'string') return;
  let data; try { data = JSON.parse(event.data); } catch (_) { return; }
  if (data.nonce !== cfg.nonce || data.type !== 'result' || !pending) return;
  pending = false;
  if (window.resolvePayment) { window.resolvePayment(data.approved === true); window.resolvePayment = null; }
});
(async () => {
 try {
  if (!cfg.key || !cfg.merchant || !cfg.certificate || !cfg.domain || !Number.isFinite(Number(cfg.amount)) || Number(cfg.amount) <= 0 || parentLocation.protocol !== 'https:' || parentLocation.hostname !== cfg.domain) throw new Error();
  const builder = new MercadoPago(cfg.key, {locale:'pt-BR'}).quickCheckout();
  await builder.create('payment-container', {
   checkoutTypes:['applePay'],
   applePay:{
    paymentRequest:{countryCode:'BR', currencyCode:'BRL', merchantCapabilities:['supports3DS'], supportedNetworks:['visa','masterCard'], total:{label:'Clubbar', amount:cfg.amount}},
    sessionRequest:{id:cfg.certificate, merchantIdentifier:cfg.merchant, domainName:cfg.domain, displayName:'Clubbar', initiative:'web', initiativeContext:cfg.domain},
    customization:{locale:'pt-BR'},
    callbacks:{
     onReady: async () => send('ready'),
     onCancel: async () => send('cancel'),
     onError: async () => send('error'),
     onTokenGenerated: async (token, bin, paymentMethodId) => {
      if (pending || typeof token !== 'string' || !token || typeof paymentMethodId !== 'string' || !paymentMethodId) { send('error'); throw new Error('Tokenização indisponível'); }
      pending = true;
      const result = new Promise(resolve => { window.resolvePayment = resolve; });
      send('token', {token, paymentMethodId});
      const approved = await result;
      if (!approved) throw new Error('Pagamento não confirmado');
      send('result-delivered');
     }
    }
   }
  });
  send('loaded');
 } catch (_) { send('error'); }
})();
</script></body></html>''';
    ui_web.platformViewRegistry.registerViewFactory(
      _viewId,
      (int id) => _frame,
    );
    _messages = html.window.onMessage.listen(_onMessage);
  }

  Future<void> _onMessage(html.MessageEvent event) async {
    if (event.origin != html.window.location.origin ||
        event.source != _frame.contentWindow ||
        event.data is! String)
      return;
    dynamic data;
    try {
      data = jsonDecode(event.data as String);
    } catch (_) {
      return;
    }
    if (data is! Map ||
        data['nonce'] != _nonce ||
        data['type'] is! String ||
        !mounted ||
        _finished)
      return;
    switch (data['type']) {
      case 'loaded':
      case 'ready':
        if (!_processing) setState(() => _status = 'Pague com Apple Pay.');
        break;
      case 'cancel':
        if (!_processing) setState(() => _status = 'Pagamento cancelado.');
        break;
      case 'error':
        if (!_processing)
          setState(
            () => _status = 'Apple Pay indisponível ou não foi possível iniciar o pagamento.',
          );
        break;
      case 'result-delivered':
        if (!_awaitingAck) return;
        _ackTimer?.cancel();
        _awaitingAck = false;
        _finished = true;
        setState(() {
          _processing = false;
          _status = 'Pagamento confirmado.';
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).pop(true);
        });
        break;
      case 'token':
        final token = data['token'];
        final method = data['paymentMethodId'];
        if (_processing ||
            token is! String ||
            token.isEmpty ||
            method is! String ||
            method.isEmpty)
          return;
        _processing = true;
        setState(() => _status = 'Confirmando pagamento...');
        var approved = false;
        try {
          approved = await widget.onToken(token, method);
        } catch (_) {
          approved = false;
        }
        if (!mounted) return;
        _awaitingAck = approved;
        _frame.contentWindow?.postMessage(
          jsonEncode({'type': 'result', 'nonce': _nonce, 'approved': approved}),
          html.window.location.origin,
        );
        if (approved) {
          _ackTimer = Timer(const Duration(seconds: 10), () {
            if (!mounted || !_awaitingAck) return;
            _awaitingAck = false;
            _finished = true;
            setState(() {
              _processing = false;
              _status = 'Pagamento aprovado, mas não foi possível concluir a comunicação. Verifique o resultado antes de tentar novamente.';
            });
          });
        } else {
          _finished = true;
          setState(() {
            _processing = false;
            _status = 'Pagamento não confirmado. Verifique o resultado antes de tentar novamente.';
          });
        }
        break;
    }
  }

  @override
  void dispose() {
    _ackTimer?.cancel();
    _messages?.cancel();
    _frame.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_processing,
    child: Scaffold(
      appBar: AppBar(title: const Text('Apple Pay')),
      body: Column(
        children: [
          Padding(padding: const EdgeInsets.all(16), child: Text(_status)),
          IgnorePointer(
            ignoring: _processing || _finished,
            child: Opacity(
              opacity: _finished ? 0 : 1,
              child: SizedBox(
                height: 120,
                child: HtmlElementView(viewType: _viewId),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
