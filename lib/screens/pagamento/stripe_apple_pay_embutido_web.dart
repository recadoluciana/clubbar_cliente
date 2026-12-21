import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../../services/api_service.dart';

@JS('clubbarMontarApplePayStripe')
external JSFunction _montarApplePayStripe(
  web.HTMLElement elemento,
  JSString url,
  JSFunction aoAlterar,
);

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
    this.direto = false,
  });

  final Future<({Uri url, String? referencia})?> Function() preparar;
  final Widget preparando;
  final Widget alternativo;
  final bool bloqueado;
  final bool direto;
  final ValueChanged<bool> aoProcessar;

  @override
  State<StripeApplePayEmbutido> createState() => _StripeApplePayEmbutidoState();
}

class _StripeApplePayEmbutidoState extends State<StripeApplePayEmbutido> {
  Uri? _url;
  String? _referencia;
  web.HTMLElement? _elemento;
  StreamSubscription<web.MessageEvent>? _mensagens;
  web.ResizeObserver? _observador;
  JSFunction? _desmontarDireto;
  String? _avisoDireto;
  Timer? _prazoBotao;
  bool _indisponivel = false;
  bool _processando = false;
  bool _framePronto = false;
  double _altura = 56;

  @override
  void initState() {
    super.initState();
    if (!widget.direto) {
      _mensagens = web.window.onMessage.listen(_receberMensagem);
    }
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
          (widget.direto && !_urlDiretaValida(url)) ||
          url.queryParameters['embutido'] != 'true') {
        _mostrarAlternativo();
        return;
      }
      _referencia = checkout?.referencia;
      if (!widget.direto) _RetornoApplePay.registrar(_referencia);
      setState(() => _url = url);
    } catch (_) {
      if (mounted) _mostrarAlternativo();
    }
  }

  bool _urlDiretaValida(Uri url) {
    final origem = Uri.parse(ApiService.baseUrl).origin;
    return (url.origin == origem ||
            url.origin == 'https://api.clubbar.com.br') &&
        url.path == '/pagamentos/apple-pay/stripe/checkout' &&
        url.fragment.isNotEmpty;
  }

  void _mostrarAlternativo() {
    if (_processando) return;
    _prazoBotao?.cancel();
    _desmontar();
    setState(() => _indisponivel = true);
  }

  void _desmontar() {
    _observador?.disconnect();
    _desmontarDireto?.callAsFunction();
    _desmontarDireto = null;
    _elemento = null;
  }

  void _receberMensagem(web.MessageEvent evento) {
    final frame = _elemento as web.HTMLIFrameElement?;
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
        _atualizarEstado(dados['estado'] == 'processando');
      case 'indisponivel':
        _mostrarAlternativo();
      case 'pago':
        _RetornoApplePay.abrir(
          '${dados['url'] ?? ''}',
          referencia: _referencia,
        );
    }
  }

  void _receberEstadoDireto(JSString estado, JSString url) {
    if (!mounted || _indisponivel) return;
    switch (estado.toDart) {
      case 'pronto':
        _atualizarEstado(false);
      case 'processando':
        _RetornoApplePay.registrar(_referencia);
        _atualizarEstado(true, aviso: 'Confirmando pagamento…');
      case 'aguardando':
        _atualizarEstado(
          true,
          aviso: 'Aguardando confirmação. Confira a Carteira.',
        );
      case 'erro':
        _atualizarEstado(
          false,
          aviso: 'O Apple Pay não confirmou o pagamento. Confira a Carteira antes de tentar novamente.',
        );
      case 'cancelado':
        _atualizarEstado(false);
        _mostrarAlternativo();
      case 'indisponivel':
        _mostrarAlternativo();
      case 'pago':
        _RetornoApplePay.abrir(url.toDart, referencia: _referencia);
    }
  }

  void _atualizarEstado(bool processando, {String? aviso}) {
    _prazoBotao?.cancel();
    setState(() {
      _framePronto = true;
      _processando = processando;
      _avisoDireto = aviso;
    });
    final elemento = _elemento;
    if (elemento != null) _atualizarInteracao(elemento);
    widget.aoProcessar(processando);
  }

  @override
  void didUpdateWidget(covariant StripeApplePayEmbutido oldWidget) {
    super.didUpdateWidget(oldWidget);
    final elemento = _elemento;
    if (elemento != null) _atualizarInteracao(elemento);
  }

  void _atualizarInteracao(web.HTMLElement elemento) {
    final bloqueado =
        !_framePronto || widget.bloqueado || (widget.direto && _processando);
    elemento.style
      ..opacity = _framePronto ? '1' : '0'
      ..pointerEvents = bloqueado ? 'none' : 'auto';
    if (bloqueado) {
      elemento.setAttribute('inert', '');
    } else {
      elemento.removeAttribute('inert');
    }
  }

  void _criarElemento(Object objeto, Uri url) {
    final elemento = objeto as web.HTMLElement;
    _elemento = elemento;
    elemento.style
      ..border = '0'
      ..width = '100%'
      ..height = '100%';
    _atualizarInteracao(elemento);
    _prazoBotao = Timer(const Duration(seconds: 20), _mostrarAlternativo);
    if (!widget.direto) {
      final frame = elemento as web.HTMLIFrameElement;
      frame
        ..title = 'Apple Pay'
        ..allow = 'payment'
        ..referrerPolicy = 'no-referrer'
        ..src = url.toString();
      return;
    }
    void montarDireto() {
      if (!mounted || _indisponivel || !elemento.isConnected) return;
      _observador?.disconnect();
      try {
        _desmontarDireto = _montarApplePayStripe(
          elemento,
          url.toString().toJS,
          _receberEstadoDireto.toJS,
        );
      } catch (_) {
        _mostrarAlternativo();
      }
    }

    if (elemento.isConnected) {
      montarDireto();
    } else {
      _observador = web.ResizeObserver(
        ((JSArray<web.ResizeObserverEntry> _, web.ResizeObserver _) {
          montarDireto();
        }).toJS,
      )..observe(elemento);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_indisponivel) return widget.alternativo;
    final url = _url;
    if (url == null) return widget.preparando;
    final botao = SizedBox(
      height: _framePronto ? _altura : 56,
      child: Stack(
        fit: StackFit.expand,
        children: [
          HtmlElementView.fromTagName(
            tagName: widget.direto ? 'div' : 'iframe',
            onElementCreated: (elemento) => _criarElemento(elemento, url),
          ),
          if (!_framePronto) widget.preparando,
        ],
      ),
    );
    if (!widget.direto) return botao;
    final aviso = _avisoDireto;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        botao,
        if (aviso != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(aviso, textAlign: TextAlign.center),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _prazoBotao?.cancel();
    _desmontar();
    unawaited(_mensagens?.cancel());
    super.dispose();
  }
}
