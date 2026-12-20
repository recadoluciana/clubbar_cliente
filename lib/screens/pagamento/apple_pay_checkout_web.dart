// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:html' as html;
import 'dart:js' as js;

import 'package:flutter/material.dart';

import 'apple_pay_orders.dart';
import 'mercado_pago_dispositivo_web.dart';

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
    this.aoReiniciar,
    this.prepararPagamento,
    this.desabilitado = false,
  });

  final String publicKey;
  final double amount;
  final String merchantId;
  final String certificateId;
  final String domainName;
  final ValueChanged<String>? aoReiniciar;
  final Future<bool>? Function()? prepararPagamento;
  final bool desabilitado;
  final Future<bool> Function(
    String token,
    String paymentMethodId,
    String? deviceId,
  )
  onToken;

  @override
  State<ApplePayCheckoutScreen> createState() => _ApplePayCheckoutScreenState();
}

class _ApplePayCheckoutScreenState extends State<ApplePayCheckoutScreen> {
  static const _alturaBotao = 56.0;
  static const _raioBotao = 14.0;
  static int _proximoId = 0;
  static Future<void>? _carregamentoSdk;
  final String _viewId = 'apple-pay-${_proximoId++}';
  html.DivElement? _container;
  html.ResizeObserver? _observador;
  js.JsObject? _controller;
  Timer? _loadTimeout;
  Timer? _diagnosticoDispositivoTimer;
  late final html.EventListener _cliqueApplePay = _aoClicarNoApplePay;
  Future<bool>? _preparacaoPagamento;
  StreamSubscription<html.Event>? _diagnosticoEventos;
  String? _diagnostico;
  String? _diagnosticoSdk;
  String? _diagnosticoDispositivo;
  bool _loading = true;
  bool _processing = false;
  bool _finished = false;
  bool _started = false;
  bool _podeRecarregar = false;
  String _status = 'Carregando Apple Pay...';

  bool get _embutido => widget.aoReiniciar != null;

  void _liberarController(js.JsObject? controller) {
    if (controller == null || !controller.hasProperty('unmount')) return;
    try {
      controller.callMethod('unmount');
    } catch (_) {
      // Algumas versões do SDK podem não fornecer um controlador desmontável.
    }
  }

  Future<void> _carregarSdk() async {
    if (js.context['MercadoPago'] != null) return;
    final carregamento = _carregamentoSdk ??= _inserirScriptSdk();
    try {
      await carregamento;
    } finally {
      if (identical(_carregamentoSdk, carregamento)) _carregamentoSdk = null;
    }
  }

  static Future<void> _inserirScriptSdk() async {
    final script = html.ScriptElement()
      ..src = 'https://sdk.mercadopago.com/js/v2'
      ..async = true;
    final carregado = Completer<void>();
    final load = script.onLoad.listen((_) => carregado.complete());
    final error = script.onError.listen(
      (_) => carregado.completeError(StateError('SDK indisponível')),
    );
    try {
      html.document.head!.append(script);
      await carregado.future.timeout(const Duration(seconds: 20));
    } finally {
      await load.cancel();
      await error.cancel();
      script.remove();
    }
  }

  void _recriarAoEncerrar(String mensagem) {
    final recriar = widget.aoReiniciar;
    if (recriar == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) recriar(mensagem);
    });
  }

  void _falhaDoSdk(String mensagem) {
    if (!mounted || _finished || _processing) return;
    _loadTimeout?.cancel();
    setState(() {
      _loading = false;
      _finished = true;
      _podeRecarregar = true;
      _status = mensagem;
    });
    _atualizarInteracao();
  }

  bool get _mostrarDiagnosticoDispositivo =>
      html.window.location.hostname == 'dev-app.clubbar.com.br';

  void _atualizarDiagnosticoDispositivo() {
    if (!mounted || !_mostrarDiagnosticoDispositivo) return;
    final texto = lerDispositivoMercadoPago() == null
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
      _diagnosticoEventos = html.window.on['clubbar-apple-pay-diagnostico']
          .listen((event) {
            if (!mounted || event is! html.CustomEvent) return;
            final detail = event.detail;
            if (detail is! String) return;
            final match = RegExp(r'^(sessao|tokenizacao):(\d{1,3})$')
                .firstMatch(detail);
            if (match == null) return;
            final fase = match.group(1);
            final status = int.parse(match.group(2)!);
            if (status > 599) return;
            setState(() {
              _diagnostico =
                  '${fase == 'sessao' ? 'Sessão' : 'Tokenização'}: '
                  '${status == 0 ? 'sem resposta' : 'HTTP ${status.toInt()}'}';
            });
          });
      try {
        js.context.callMethod('clubbarApplePayIniciarDiagnostico');
      } catch (_) {}
    }
  }

  void _criarContainer(Object elemento) {
    final container = elemento as html.DivElement
      ..id = _viewId
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.display = 'flex'
      ..style.alignItems = 'center'
      ..style.justifyContent = 'center';
    container.style
      ..setProperty('--apple-pay-button-width', '100%')
      ..setProperty('--apple-pay-button-height', '${_alturaBotao}px')
      ..setProperty('--apple-pay-button-border-radius', '${_raioBotao}px');
    _container = container;
    _atualizarInteracao();
    container.addEventListener('click', _cliqueApplePay, true);
    // O SDK resolve o contêiner pelo ID. Aguarde o Flutter anexá-lo à página.
    _observador = html.ResizeObserver((_, _) {
      if (!mounted || _finished || container.isConnected != true) return;
      _observador?.disconnect();
      _iniciar();
    })..observe(container);
    _loadTimeout = Timer(const Duration(seconds: 25), () {
      if (mounted && _loading) {
        // O SDK pode renderizar o botão antes de resolver a inicialização.
        // Não encerre a tentativa enquanto o botão já está disponível.
        if (container.querySelector('button, apple-pay-button, iframe') !=
            null) {
          setState(() {
            _loading = false;
            _status = 'Pague com Apple Pay.';
          });
          return;
        }
        _falhaDoSdk('Não foi possível carregar o Apple Pay.');
      }
    });
  }

  void _aoClicarNoApplePay(html.Event evento) {
    if (!mounted || _finished || _processing || widget.desabilitado) return;
    final preparar = widget.prepararPagamento;
    if (preparar != null) {
      final preparacao = preparar();
      if (preparacao == null) {
        evento.preventDefault();
        evento.stopImmediatePropagation();
        return;
      }
      // A sessão do SDK ainda começa no toque. A cobrança aguarda a preparação.
      _preparacaoPagamento = preparacao;
    }
    _loadTimeout?.cancel();
    setState(() {
      _started = true;
      _loading = false;
      _status = 'Continue no Apple Pay.';
    });
  }

  void _atualizarInteracao() {
    _container?.style.pointerEvents =
        widget.desabilitado || _processing || _finished ? 'none' : 'auto';
    _container?.style.visibility = _finished ? 'hidden' : 'visible';
  }

  @override
  void didUpdateWidget(covariant ApplePayCheckoutScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _atualizarInteracao();
  }

  Future<void> _iniciar() async {
    try {
      if (widget.publicKey.isEmpty ||
          widget.merchantId.isEmpty ||
          widget.certificateId.isEmpty ||
          !widget.amount.isFinite ||
          widget.amount <= 0 ||
          html.window.isSecureContext != true ||
          html.window.location.hostname != widget.domainName) {
        throw StateError('Configuração indisponível');
      }
      await _carregarSdk();
      if (!mounted || _finished) return;
      final constructor = js.context['MercadoPago'];
      if (constructor == null) throw StateError('SDK indisponível');
      final mp = js.JsObject(constructor, [widget.publicKey]);
      if (_mostrarDiagnosticoDispositivo) {
        _atualizarDiagnosticoDispositivo();
        _diagnosticoDispositivoTimer = Timer.periodic(
          const Duration(seconds: 1),
          (_) => _atualizarDiagnosticoDispositivo(),
        );
      }
      final builder = mp.callMethod('quickCheckout');
      final settings = js.JsObject.jsify({
        'checkoutTypes': ['applePay'],
        'applePay': {
          'paymentRequest': {
            'countryCode': 'BR',
            'currencyCode': 'BRL',
            'merchantCapabilities': ['supports3DS'],
            'supportedNetworks': ['visa', 'masterCard'],
            'total': {
              'label': 'Clubbar',
              'amount': widget.amount.toStringAsFixed(2),
            },
          },
          'sessionRequest': {
            'id': widget.certificateId,
            'merchantIdentifier': widget.merchantId,
            'domainName': widget.domainName,
            'displayName': 'Clubbar',
            'initiative': 'web',
            'initiativeContext': widget.domainName,
          },
          'customization': {'buttonType': 'plain', 'locale': 'pt-BR'},
          'callbacks': {
            'onReady': js.JsFunction.withThis((dynamic _) {
              if (mounted && !_finished) {
                _loadTimeout?.cancel();
                setState(() {
                  _loading = false;
                  _status = 'Pague com Apple Pay.';
                });
              }
            }),
            'onCancel': js.JsFunction.withThis((dynamic _) {
              if (!mounted || _processing || _finished) return;
              setState(() {
                _status = 'Pagamento cancelado.';
                _diagnosticoSdk = 'SDK: sessão encerrada';
                _finished = _embutido;
              });
              _atualizarInteracao();
              _recriarAoEncerrar(_status);
            }),
            'onError': js.JsFunction.withThis((dynamic _, dynamic error) {
              _falhaDoSdk('Não foi possível iniciar o Apple Pay.');
            }),
            'onTokenGenerated': js.JsFunction.withThis(
              (dynamic _, dynamic token, dynamic bin, dynamic method) =>
                  _confirmarParaSdk(token, method),
            ),
          },
        },
      });
      final promise = builder.callMethod('create', [_viewId, settings]);
      promise.callMethod('then', [
        js.JsFunction.withThis((dynamic _, dynamic controller) {
          final controle = controller is js.JsObject ? controller : null;
          if (!mounted || _finished) {
            _liberarController(controle);
            return;
          }
          _controller = controle;
          _loadTimeout?.cancel();
          if (!_started && !_processing) {
            setState(() {
              _loading = false;
              _status = 'Pague com Apple Pay.';
            });
          }
        }),
        js.JsFunction.withThis((dynamic _, dynamic error) {
          _falhaDoSdk('Não foi possível carregar o Apple Pay.');
        }),
      ]);
    } catch (_) {
      _falhaDoSdk('Não foi possível carregar o Apple Pay.');
    }
  }

  js.JsObject _confirmarParaSdk(dynamic token, dynamic metodo) {
    // O SDK aguarda uma Promise do JavaScript antes de encerrar a carteira.
    return js.JsObject(js.context['Promise'], [
      js.JsFunction.withThis((_, js.JsFunction resolver, js.JsFunction rejeitar) {
        unawaited(
          _confirmar(token, metodo).then<void>(
            (_) {
              resolver.apply([]);
            },
            onError: (Object erro, StackTrace pilha) {
              rejeitar.apply([
                js.JsObject(js.context['Error'], ['Pagamento não confirmado']),
              ]);
            },
          ),
        );
      }),
    ]);
  }

  Future<void> _confirmar(dynamic token, dynamic method) async {
    if (_processing ||
        _finished ||
        !mounted ||
        (widget.desabilitado && _preparacaoPagamento == null)) {
      throw StateError('Pagamento indisponível');
    }
    if (token is! String ||
        token.isEmpty ||
        method is! String ||
        method.isEmpty) {
      _falhaDoSdk('Não foi possível identificar o pagamento.');
      throw StateError('Token inválido');
    }
    _loadTimeout?.cancel();
    setState(() {
      _processing = true;
      _status = 'Confirmando pagamento...';
    });
    _atualizarInteracao();
    var approved = false;
    final deviceId = await obterDispositivoMercadoPago();
    if (!mounted) throw StateError('Pagamento indisponível');
    _atualizarDiagnosticoDispositivo();
    var recusado = false;
    String? falhaPreparacao;
    try {
      final preparar = widget.prepararPagamento;
      if (_preparacaoPagamento != null || preparar != null) {
        final preparacao = _preparacaoPagamento ?? preparar?.call();
        if (preparacao == null || !await preparacao) {
          throw const ApplePayNaoEnviado(
            'Não foi possível salvar o CPF. Confira os dados e tente novamente.',
          );
        }
      }
      if (!mounted) throw StateError('Pagamento indisponível');
      approved = await widget.onToken(token, method, deviceId);
    } on ApplePayRecusado {
      recusado = true;
    } on ApplePayNaoEnviado catch (erro) {
      falhaPreparacao = erro.mensagem;
    } catch (_) {
      /* Resultado precisa ser conferido. */
    }
    if (!mounted) return;
    setState(() {
      _processing = false;
      _finished = true;
      _status = approved
          ? 'Pagamento confirmado.'
          : recusado
          ? 'O Mercado Pago recusou o pagamento.'
          : falhaPreparacao ??
                'Pagamento não confirmado. Confira o resultado na carteira.';
    });
    _atualizarInteracao();
    if (approved) {
      if (!_embutido) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).pop(true);
        });
      }
    } else {
      if (recusado || falhaPreparacao != null) _recriarAoEncerrar(_status);
      throw StateError('Pagamento não confirmado');
    }
  }

  @override
  void dispose() {
    _loadTimeout?.cancel();
    _diagnosticoDispositivoTimer?.cancel();
    _container?.removeEventListener('click', _cliqueApplePay, true);
    _diagnosticoEventos?.cancel();
    _observador?.disconnect();
    _liberarController(_controller);
    _controller = null;
    if (html.window.location.hostname == 'dev-app.clubbar.com.br') {
      try {
        js.context.callMethod('clubbarApplePayEncerrarDiagnostico');
      } catch (_) {}
    }
    _container?.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final conteudo = Column(
      children: [
        if (!_embutido || _processing || _finished)
          Padding(padding: const EdgeInsets.all(8), child: Text(_status)),
        if (_mostrarDiagnosticoDispositivo)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              _diagnostico == null &&
                      _diagnosticoSdk == null &&
                      _diagnosticoDispositivo == null
                  ? ''
                  : 'Diagnóstico: ${[_diagnostico, _diagnosticoSdk, _diagnosticoDispositivo].whereType<String>().join(' · ')}',
            ),
          ),
        SizedBox(
          height: _finished ? 1 : _alturaBotao,
          width: double.infinity,
          child: HtmlElementView.fromTagName(
            tagName: 'div',
            onElementCreated: _criarContainer,
          ),
        ),
        if (_embutido && _podeRecarregar)
          TextButton(
            onPressed: widget.desabilitado
                ? null
                : () => widget.aoReiniciar!(''),
            child: const Text('Carregar Apple Pay novamente'),
          ),
      ],
    );
    if (_embutido) return conteudo;
    return PopScope(
      canPop: !_processing,
      child: Scaffold(
        appBar: AppBar(title: const Text('Apple Pay')),
        body: conteudo,
      ),
    );
  }
}
