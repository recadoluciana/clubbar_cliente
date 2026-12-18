// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:html' as html;
import 'dart:js' as js;
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

import 'apple_pay_orders.dart';

bool applePayDisponivelNoDispositivo() {
  try {
    final session = js.context['ApplePaySession'];
    return session != null && session.callMethod('canMakePayments') == true;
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
  final String certificateId;
  final String domainName;
  final Future<bool> Function(String token, String paymentMethodId, String? deviceId) onToken;

  @override
  State<ApplePayCheckoutScreen> createState() => _ApplePayCheckoutScreenState();
}

class _ApplePayCheckoutScreenState extends State<ApplePayCheckoutScreen> {
  late final html.DivElement _container;
  late final String _viewId;
  dynamic _controller;
  Timer? _loadTimeout;
  Timer? _diagnosticoDispositivoTimer;
  StreamSubscription<html.MouseEvent>? _buttonClicks;
  StreamSubscription<html.Event>? _diagnosticoEventos;
  String? _diagnostico;
  String? _diagnosticoSdk;
  String? _diagnosticoDispositivo;
  bool _loading = true;
  bool _processing = false;
  bool _finished = false;
  bool _started = false;
  String _status = 'Carregando Apple Pay...';

  void _liberarController(dynamic controller) {
    if (controller == null) return;
    try {
      controller.callMethod('unmount');
    } catch (_) {
      // Algumas versões do SDK podem não fornecer um controlador desmontável.
    }
  }

  bool get _mostrarDiagnosticoDispositivo =>
      html.window.location.hostname == 'dev-app.clubbar.com.br';

  String? _obterDeviceId() {
    try {
      final value = js.context['MP_DEVICE_SESSION_ID'];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    } catch (_) {
      // O SDK pode não disponibilizar o identificador.
    }
    return null;
  }

  void _atualizarDiagnosticoDispositivo() {
    if (!mounted || !_mostrarDiagnosticoDispositivo) return;
    final texto = _obterDeviceId() == null
        ? 'Dispositivo: indisponível'
        : 'Dispositivo: disponível';
    if (_diagnosticoDispositivo != texto) {
      setState(() => _diagnosticoDispositivo = texto);
    }
  }

  @override
  void initState() {
    super.initState();
    if (html.window.location.hostname == 'dev-app.clubbar.com.br') {
      _diagnosticoEventos = html.window.on['clubbar-apple-pay-diagnostico'].listen((event) {
        if (!mounted || event is! html.CustomEvent) return;
        final detail = event.detail;
        if (detail is! String) return;
        final match = RegExp(r'^(sessao|tokenizacao):(\d{1,3})$').firstMatch(detail);
        if (match == null) return;
        final fase = match.group(1);
        final status = int.parse(match.group(2)!);
        if (status > 599) return;
        setState(() {
          _diagnostico = '${fase == 'sessao' ? 'Sessão' : 'Tokenização'}: '
              '${status == 0 ? 'sem resposta' : 'HTTP ${status.toInt()}'}';
        });
      });
      try { js.context.callMethod('clubbarApplePayIniciarDiagnostico'); } catch (_) {}
    }
    _viewId = 'apple-pay-${DateTime.now().microsecondsSinceEpoch}';
    _container = html.DivElement()
      ..id = _viewId
      ..style.width = '100%';
    _buttonClicks = _container.onClick.listen((_) {
      if (!mounted || _finished || _processing) return;
      _loadTimeout?.cancel();
      setState(() {
        _started = true;
        _loading = false;
        _status = 'Continue no Apple Pay.';
      });
    });
    ui_web.platformViewRegistry.registerViewFactory(_viewId, (_) => _container);
    _loadTimeout = Timer(const Duration(seconds: 25), () {
      if (mounted && _loading) {
        // O SDK pode renderizar o botão antes de resolver a inicialização.
        // Não encerre a tentativa enquanto o botão já está disponível.
        if (_container.querySelector('button, apple-pay-button, iframe') != null) {
          setState(() {
            _loading = false;
            _status = 'Pague com Apple Pay.';
          });
          return;
        }
        setState(() {
          _loading = false;
          _finished = true;
          _status = 'Não foi possível carregar o Apple Pay. Volte e escolha outra forma de pagamento.';
        });
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _iniciar());
  }

  Future<void> _iniciar() async {
    try {
      if (widget.publicKey.isEmpty || widget.merchantId.isEmpty ||
          widget.certificateId.isEmpty || !widget.amount.isFinite ||
          widget.amount <= 0 || html.window.location.protocol != 'https:' ||
          html.window.location.hostname != widget.domainName) {
        throw StateError('Configuração indisponível');
      }
      if (js.context['MercadoPago'] == null) {
        final script = html.ScriptElement()
          ..src = 'https://sdk.mercadopago.com/js/v2'
          ..async = true;
        final loaded = Completer<void>();
        script.onLoad.first.then((_) { if (!loaded.isCompleted) loaded.complete(); });
        script.onError.first.then((_) { if (!loaded.isCompleted) loaded.completeError(StateError('SDK indisponível')); });
        html.document.head!.append(script);
        await loaded.future.timeout(const Duration(seconds: 20));
      }
      if (!mounted || _finished) return;
      final constructor = js.context['MercadoPago'];
      if (constructor == null) throw StateError('SDK indisponível');
      final mp = js.JsObject(constructor, [widget.publicKey]);
      if (_mostrarDiagnosticoDispositivo) {
        _atualizarDiagnosticoDispositivo();
        _diagnosticoDispositivoTimer = Timer.periodic(
          const Duration(seconds: 1), (_) => _atualizarDiagnosticoDispositivo());
      }
      final builder = mp.callMethod('quickCheckout');
      final settings = js.JsObject.jsify({
        'checkoutTypes': ['applePay'],
        'applePay': {
          'paymentRequest': {
            'countryCode': 'BR', 'currencyCode': 'BRL',
            'merchantCapabilities': ['supports3DS'],
            'supportedNetworks': ['visa', 'masterCard'],
            'total': {'label': 'Clubbar', 'amount': widget.amount.toStringAsFixed(2)},
          },
          'sessionRequest': {
            'id': widget.certificateId, 'merchantIdentifier': widget.merchantId,
            'domainName': widget.domainName, 'displayName': 'Clubbar',
            'initiative': 'web', 'initiativeContext': widget.domainName,
          },
          'customization': {'locale': 'pt-BR'},
          'callbacks': {
            'onReady': js.JsFunction.withThis((dynamic _) { if (mounted && !_finished) { _loadTimeout?.cancel(); setState(() { _loading = false; _status = 'Pague com Apple Pay.'; }); } }),
            'onCancel': js.JsFunction.withThis((dynamic _) { if (mounted && !_processing && !_finished) setState(() { _status = 'Pagamento cancelado.'; _diagnosticoSdk = 'SDK: sessão encerrada'; }); }),
            'onError': js.JsFunction.withThis((dynamic _, dynamic error) { if (mounted && !_processing && !_finished) setState(() { _loading = false; _finished = true; _diagnosticoSdk = 'SDK: erro'; _status = 'Não foi possível iniciar o Apple Pay. Volte e escolha outra forma de pagamento.'; }); }),
            'onTokenGenerated': js.JsFunction.withThis((dynamic _, dynamic token, dynamic bin, dynamic method) =>
              _confirmar(token, method).then<JSAny?>((_) => null).toJS),
          },
        },
      });
      final promise = builder.callMethod('create', [_viewId, settings]);
      promise.callMethod('then', [js.JsFunction.withThis((dynamic _, dynamic controller) {
        if (!mounted || _finished) {
          _liberarController(controller);
          return;
        }
        _controller = controller;
        _loadTimeout?.cancel();
        setState(() { _loading = false; _status = 'Pague com Apple Pay.'; });
      }), js.JsFunction.withThis((dynamic _, dynamic error) {
        if (!mounted || _finished) return;
        _loadTimeout?.cancel();
        setState(() { _loading = false; _finished = true; _diagnosticoSdk = 'SDK: inicialização recusada'; _status = _started ? 'Não foi possível iniciar a autorização no Apple Pay. Confira o pagamento antes de tentar novamente.' : 'Não foi possível carregar o Apple Pay. Volte e escolha outra forma de pagamento.'; });
      })]);
    } catch (_) {
      if (!mounted || _finished) return;
      _loadTimeout?.cancel();
      setState(() {
        _loading = false;
        _finished = true;
        _status = 'Não foi possível carregar o Apple Pay. Volte e escolha outra forma de pagamento.';
      });
    }
  }

  Future<void> _confirmar(dynamic token, dynamic method) async {
    if (_processing || _finished || !mounted) throw StateError('Pagamento indisponível');
    if (token is! String || token.isEmpty || method is! String || method.isEmpty) {
      setState(() { _finished = true; _status = 'Não foi possível identificar o pagamento.'; });
      throw StateError('Token inválido');
    }
    _loadTimeout?.cancel();
    setState(() { _processing = true; _status = 'Confirmando pagamento...'; });
    var approved = false;
    final deviceId = _obterDeviceId();
    _atualizarDiagnosticoDispositivo();
    var recusado = false;
    try {
      approved = await widget.onToken(token, method, deviceId);
    } on ApplePayRecusado {
      recusado = true;
    } catch (_) { /* Resultado precisa ser conferido. */ }
    if (!mounted) return;
    setState(() {
      _processing = false;
      _finished = true;
      _status = approved
          ? 'Pagamento confirmado.'
          : recusado
              ? 'O Mercado Pago recusou o pagamento. Escolha outra forma de pagamento.'
              : 'Pagamento não confirmado. Confira o resultado antes de tentar novamente.';
    });
    if (approved) {
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) Navigator.of(context).pop(true); });
    } else {
      throw StateError('Pagamento não confirmado');
    }
  }

  @override
  void dispose() {
    _loadTimeout?.cancel();
    _diagnosticoDispositivoTimer?.cancel();
    _buttonClicks?.cancel();
    _diagnosticoEventos?.cancel();
    _liberarController(_controller);
    _controller = null;
    if (html.window.location.hostname == 'dev-app.clubbar.com.br') {
      try { js.context.callMethod('clubbarApplePayEncerrarDiagnostico'); } catch (_) {}
    }
    _container.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_processing,
    child: Scaffold(
      appBar: AppBar(title: const Text('Apple Pay')),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(16), child: Text(_status)),
        if (_mostrarDiagnosticoDispositivo)
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              _diagnostico == null && _diagnosticoSdk == null && _diagnosticoDispositivo == null
                  ? ''
                  : 'Diagnóstico: ${[_diagnostico, _diagnosticoSdk, _diagnosticoDispositivo].whereType<String>().join(' · ')}',
            )),
        IgnorePointer(
          ignoring: _processing || _finished,
          child: Opacity(opacity: _finished ? 0 : 1,
            child: SizedBox(height: 120, child: HtmlElementView(viewType: _viewId))),
        ),
      ]),
    ),
  );
}
