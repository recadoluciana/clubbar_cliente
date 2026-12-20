import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

class StripeApplePayEmbutido extends StatefulWidget {
  const StripeApplePayEmbutido({
    super.key,
    required this.preparar,
    required this.alternativo,
    required this.bloqueado,
    required this.aoProcessar,
  });

  final Future<Uri?> Function() preparar;
  final Widget alternativo;
  final bool bloqueado;
  final ValueChanged<bool> aoProcessar;

  @override
  State<StripeApplePayEmbutido> createState() => _StripeApplePayEmbutidoState();
}

class _StripeApplePayEmbutidoState extends State<StripeApplePayEmbutido> {
  Uri? _url;
  web.HTMLIFrameElement? _frame;
  late final StreamSubscription<web.MessageEvent> _mensagens;
  Timer? _prazoBotao;
  bool _indisponivel = false;
  bool _processando = false;
  double _altura = 56;

  @override
  void initState() {
    super.initState();
    _mensagens = web.window.onMessage.listen(_receberMensagem);
    unawaited(_carregar());
  }

  Future<void> _carregar() async {
    try {
      final url = await widget.preparar().timeout(const Duration(seconds: 25));
      if (!mounted) return;
      if (url == null ||
          url.scheme != 'https' ||
          url.queryParameters['embutido'] != 'true') {
        _mostrarAlternativo();
        return;
      }
      setState(() => _url = url);
    } catch (_) {
      if (mounted) _mostrarAlternativo();
    }
  }

  void _mostrarAlternativo() {
    if (_processando) return;
    _prazoBotao?.cancel();
    _frame = null;
    setState(() => _indisponivel = true);
  }

  void _receberMensagem(web.MessageEvent evento) {
    final frame = _frame;
    final mensagem = evento.data;
    if (frame == null ||
        evento.origin != _url?.origin ||
        evento.source != frame.contentWindow ||
        mensagem == null ||
        !mensagem.isA<JSString>()) {
      return;
    }
    final Object? dados;
    try {
      dados = jsonDecode((mensagem as JSString).toDart);
    } on FormatException {
      return;
    }
    if (dados is! Map || dados['tipo'] != 'clubbar-apple-pay') return;

    switch (dados['estado']) {
      case 'altura':
        final altura = dados['altura'];
        if (altura is num && altura.isFinite) {
          setState(() => _altura = altura.clamp(56, 180).toDouble());
        }
      case 'pronto':
        _prazoBotao?.cancel();
        _processando = false;
        widget.aoProcessar(false);
      case 'processando':
        _prazoBotao?.cancel();
        _processando = true;
        widget.aoProcessar(true);
      case 'cancelado':
        _prazoBotao?.cancel();
        _processando = false;
        widget.aoProcessar(false);
      case 'indisponivel':
        _mostrarAlternativo();
      case 'pago':
        final destino = Uri.tryParse('${dados['url'] ?? ''}');
        if (destino != null &&
            destino.scheme == 'https' &&
            destino.origin == web.window.location.origin &&
            destino.path == '/' &&
            destino.queryParameters['pagamento'] == 'stripe_apple_pay') {
          web.window.location.replace(destino.toString());
        }
    }
  }

  @override
  void didUpdateWidget(covariant StripeApplePayEmbutido oldWidget) {
    super.didUpdateWidget(oldWidget);
    final frame = _frame;
    if (frame != null) _atualizarInteracao(frame);
  }

  void _atualizarInteracao(web.HTMLIFrameElement frame) {
    frame.style.pointerEvents = widget.bloqueado ? 'none' : 'auto';
    if (widget.bloqueado) {
      frame.setAttribute('inert', '');
    } else {
      frame.removeAttribute('inert');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_indisponivel) return widget.alternativo;
    final url = _url;
    if (url == null) {
      return const SizedBox(
        height: 56,
        child: Center(child: Text('Preparando Apple Pay…')),
      );
    }
    return SizedBox(
      height: _altura,
      child: HtmlElementView.fromTagName(
        tagName: 'iframe',
        onElementCreated: (elemento) {
          final frame = elemento as web.HTMLIFrameElement;
          _frame = frame;
          frame
            ..title = 'Apple Pay'
            ..allow = 'payment'
            ..referrerPolicy = 'no-referrer'
            ..style.border = '0'
            ..style.width = '100%'
            ..style.height = '100%';
          _atualizarInteracao(frame);
          _prazoBotao = Timer(const Duration(seconds: 20), _mostrarAlternativo);
          frame.src = url.toString();
        },
      ),
    );
  }

  @override
  void dispose() {
    _prazoBotao?.cancel();
    unawaited(_mensagens.cancel());
    super.dispose();
  }
}
