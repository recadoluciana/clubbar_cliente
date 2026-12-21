import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../../services/api_service.dart';

void retomarApplePayStripe() => _RetornoApplePay.retomar();

Widget botaoApplePayStripe({
  required Widget alternativo,
  VoidCallback? onPressed,
  String rotulo = 'Apple Pay',
}) {
  if (!web.CSS.supports('-webkit-appearance', '-apple-pay-button')) {
    return alternativo;
  }
  return SizedBox(
    height: 56,
    child: HtmlElementView.fromTagName(
      key: ValueKey((rotulo, onPressed)),
      tagName: 'button',
      onElementCreated: (elemento) {
        final botao = elemento as web.HTMLButtonElement
          ..type = 'button'
          ..disabled = onPressed == null
          ..setAttribute('aria-label', rotulo);
        botao.style
          ..setProperty('-webkit-appearance', '-apple-pay-button')
          ..setProperty('-apple-pay-button-style', 'black')
          ..width = '100%'
          ..height = '52px'
          ..border = '0'
          ..borderRadius = '4px'
          ..cursor = onPressed == null ? 'default' : 'pointer';
        if (onPressed != null) botao.onClick.listen((_) => onPressed());
      },
    ),
  );
}

class _RetornoApplePay {
  static const _chave = 'clubbar-apple-pay-stripe-pendente';
  static final _api = ApiService();
  static final _formatoReferencia = RegExp(r'^[a-f0-9]{32}$');
  static Timer? _timer;
  static String? _referencia;
  static String? _consultando;

  static void registrar(String? referencia) {
    if (referencia == null || !_formatoReferencia.hasMatch(referencia)) return;
    final limite = DateTime.now().add(const Duration(minutes: 25));
    try {
      web.window.sessionStorage.setItem(
        _chave,
        '$referencia:${limite.millisecondsSinceEpoch}',
      );
    } catch (_) {
      // A consulta continua nesta página se o Safari restringir o armazenamento.
    }
    _acompanhar(referencia, limite);
  }

  static void retomar() {
    if (Uri.base.queryParameters['pagamento'] == 'stripe_apple_pay') {
      _limpar();
      return;
    }
    try {
      final partes = web.window.sessionStorage.getItem(_chave)?.split(':');
      if (partes == null || partes.length != 2) return;
      final limite = int.tryParse(partes.last);
      final referencia = partes.first;
      if (limite != null && _formatoReferencia.hasMatch(referencia)) {
        _acompanhar(referencia, DateTime.fromMillisecondsSinceEpoch(limite));
      }
    } catch (_) {
      // O retorno iniciado pelo checkout também funciona sem sessionStorage.
    }
  }

  static void _acompanhar(String referencia, DateTime limite) {
    if (_referencia == referencia) return;
    _timer?.cancel();
    _referencia = referencia;
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      unawaited(_consultar(referencia, limite));
    });
    unawaited(_consultar(referencia, limite));
  }

  static Future<void> _consultar(String referencia, DateTime limite) async {
    if (_referencia != referencia || _consultando == referencia) return;
    if (!DateTime.now().isBefore(limite)) {
      _limpar();
      return;
    }
    _consultando = referencia;
    try {
      final dados = await _api
          .consultarSituacaoApplePayStripe(referencia: referencia)
          .timeout(const Duration(seconds: 6));
      if (_referencia != referencia) return;
      if (dados['status'] == 'PAGO') {
        abrir('${dados['url_sucesso'] ?? ''}', referencia: referencia);
      } else if (dados['status'] == 'CANCELADO') {
        _limpar();
      }
    } catch (_) {
      // A consulta é somente leitura e pode ser repetida após uma falha de rede.
    } finally {
      if (_consultando == referencia) _consultando = null;
    }
  }

  static void abrir(String url, {required String? referencia}) {
    final destino = Uri.tryParse(url);
    if (destino == null ||
        destino.scheme != 'https' ||
        destino.origin != web.window.location.origin ||
        destino.path != '/' ||
        destino.queryParameters['pagamento'] != 'stripe_apple_pay' ||
        (referencia != null &&
            destino.queryParameters['referencia'] != referencia)) {
      return;
    }
    web.window.location.replace(destino.toString());
    _limpar();
  }

  static void _limpar() {
    _timer?.cancel();
    _timer = null;
    _referencia = null;
    try {
      web.window.sessionStorage.removeItem(_chave);
    } catch (_) {
      // A limpeza em memória já encerrou as consultas.
    }
  }
}

class StripeApplePayEmbutido extends StatefulWidget {
  const StripeApplePayEmbutido({
    super.key,
    required this.preparar,
    required this.preparando,
    required this.alternativo,
    required this.bloqueado,
    required this.aoProcessar,
  });

  final Future<({Uri url, String? referencia})?> Function() preparar;
  final Widget preparando;
  final Widget alternativo;
  final bool bloqueado;
  final ValueChanged<bool> aoProcessar;

  @override
  State<StripeApplePayEmbutido> createState() => _StripeApplePayEmbutidoState();
}

class _StripeApplePayEmbutidoState extends State<StripeApplePayEmbutido> {
  Uri? _url;
  String? _referencia;
  web.HTMLIFrameElement? _frame;
  late final StreamSubscription<web.MessageEvent> _mensagens;
  Timer? _prazoBotao;
  bool _indisponivel = false;
  bool _processando = false;
  bool _framePronto = false;
  double _altura = 56;

  @override
  void initState() {
    super.initState();
    _mensagens = web.window.onMessage.listen(_receberMensagem);
    unawaited(_carregar());
  }

  Future<void> _carregar() async {
    try {
      final checkout = await widget.preparar().timeout(
        const Duration(seconds: 25),
      );
      if (!mounted) return;
      final url = checkout?.url;
      if (url == null ||
          url.scheme != 'https' ||
          url.queryParameters['embutido'] != 'true') {
        _mostrarAlternativo();
        return;
      }
      _referencia = checkout?.referencia;
      _RetornoApplePay.registrar(_referencia);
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
      case 'processando':
      case 'cancelado':
        _prazoBotao?.cancel();
        _processando = dados['estado'] == 'processando';
        if (!_framePronto) {
          setState(() => _framePronto = true);
          _atualizarInteracao(frame);
        }
        widget.aoProcessar(_processando);
      case 'indisponivel':
        _mostrarAlternativo();
      case 'pago':
        _RetornoApplePay.abrir(
          '${dados['url'] ?? ''}',
          referencia: _referencia,
        );
    }
  }

  @override
  void didUpdateWidget(covariant StripeApplePayEmbutido oldWidget) {
    super.didUpdateWidget(oldWidget);
    final frame = _frame;
    if (frame != null) _atualizarInteracao(frame);
  }

  void _atualizarInteracao(web.HTMLIFrameElement frame) {
    final bloqueado = !_framePronto || widget.bloqueado;
    frame.style
      ..opacity = _framePronto ? '1' : '0'
      ..pointerEvents = bloqueado ? 'none' : 'auto';
    if (bloqueado) {
      frame.setAttribute('inert', '');
    } else {
      frame.removeAttribute('inert');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_indisponivel) return widget.alternativo;
    final url = _url;
    if (url == null) return widget.preparando;
    return SizedBox(
      height: _framePronto ? _altura : 56,
      child: Stack(
        fit: StackFit.expand,
        children: [
          HtmlElementView.fromTagName(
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
              _prazoBotao = Timer(
                const Duration(seconds: 20),
                _mostrarAlternativo,
              );
              frame.src = url.toString();
            },
          ),
          if (!_framePronto) widget.preparando,
        ],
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
