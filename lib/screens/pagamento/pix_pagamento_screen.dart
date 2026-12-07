import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../models/loja.dart';
import '../../services/api_service.dart';
import '../../services/cart_badge_notifier.dart';
import '../../services/carteira_badge_notifier.dart';
import '../../services/main_navigation_controller.dart';
import '../../utils/app_snackbar.dart';
import '../../utils/pix_expiration.dart';
import '../../utils/horario_brasil.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../widgets/clubbar_page_header.dart';
import '../../widgets/prazo_expirado_dialog.dart';
import 'pagamento_sucesso_screen.dart';
import '../detalhe_loja/detalhe_loja_screen.dart';
import '../main/main_navigation_screen.dart';
import '../produtos_loja/produtos_loja_screen.dart';

Color corPrazoPix(Duration restante, Duration validade) {
  if (restante <= const Duration(minutes: 1)) return Colors.red;
  if (restante <= const Duration(minutes: 5) &&
      restante.inMilliseconds <= validade.inMilliseconds / 2) {
    return Colors.amber;
  }
  return Colors.green;
}

class PixPagamentoScreen extends StatefulWidget {
  final Loja loja;
  final Map<String, dynamic> pagamento;
  final int? reservaIngressoId;
  final int? clienteId;

  /// Quando verdadeiro, o QR Code foi criado diretamente pela API do Mercado
  /// Pago. A confirmação continua sendo feita pelo Clubbar, nunca pelo app.
  final bool mercadoPago;
  final ApiService? apiService;

  const PixPagamentoScreen({
    super.key,
    required this.loja,
    required this.pagamento,
    this.reservaIngressoId,
    this.clienteId,
    this.mercadoPago = false,
    this.apiService,
  });

  @override
  State<PixPagamentoScreen> createState() => _PixPagamentoScreenState();
}

class _PixPagamentoScreenState extends State<PixPagamentoScreen> {
  late final ApiService apiService = widget.apiService ?? ApiService();
  Timer? _timerStatus;
  Timer? _timerExpiracao;
  bool _consultando = false;
  bool _cancelandoPix = false;
  bool _confirmacaoProcessada = false;
  bool _expiracaoPendente = false;
  bool _verificandoAposExpiracao = false;
  late final DateTime _expiraEm;
  late final Duration _duracaoValidade;
  Duration _tempoRestante = Duration.zero;

  bool get _compraDeIngresso => widget.reservaIngressoId != null;
  bool get _podeAdicionarItens => widget.mercadoPago && !_compraDeIngresso;

  bool get _pixDeTeste =>
      widget.mercadoPago && widget.pagamento['ambiente_teste'] == true;

  String get _mensagemPagamentoNaoConcluido => _compraDeIngresso
      ? 'Pagamento do ingresso não concluído.'
      : 'Pagamento não concluído. Os produtos selecionados foram mantidos.';

  @override
  void initState() {
    super.initState();
    _expiraEm = obterExpiracaoPix(
      widget.pagamento,
      respeitarPrazoInformado: widget.mercadoPago && widget.reservaIngressoId != null,
      duracaoMaxima: widget.mercadoPago
          ? const Duration(minutes: 30)
          : _compraDeIngresso
          ? const Duration(minutes: 15)
          : const Duration(minutes: 5),
    );
    final duracaoInicial = _expiraEm.difference(HorarioBrasil.agora());
    _duracaoValidade = duracaoInicial.isNegative
        ? Duration.zero
        : duracaoInicial;
    _atualizarTempoRestante();

    _timerStatus = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _consultarPagamento(),
    );
    _timerExpiracao = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _atualizarTempoRestante(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _consultarPagamento());
  }

  @override
  void dispose() {
    _timerStatus?.cancel();
    _timerExpiracao?.cancel();
    super.dispose();
  }

  void _atualizarTempoRestante() {
    if (_confirmacaoProcessada) return;
    final restante = _expiraEm.difference(HorarioBrasil.agora());
    final atualizado = restante.isNegative ? Duration.zero : restante;
    if (mounted) setState(() => _tempoRestante = atualizado);
    if (atualizado > Duration.zero) return;

    _timerExpiracao?.cancel();
    _timerStatus?.cancel();
    _validarAntesDeExpirar();
  }

  Future<void> _validarAntesDeExpirar() async {
    if (_confirmacaoProcessada) return;
    if (_consultando) {
      _expiracaoPendente = true;
      return;
    }
    await _consultarPagamento(validacaoFinal: true);
  }

  String get status {
    return (widget.pagamento['status'] ?? 'PENDENTE').toString();
  }

  String get vendaId {
    return (widget.pagamento['venda_id'] ?? '').toString();
  }

  String get pagamentoId {
    return (widget.pagamento['pagamento_id'] ?? '').toString();
  }

  String get codigoPix {
    return (widget.pagamento['pix_copia_cola'] ??
            widget.pagamento['qr_code_text'] ??
            widget.pagamento['copia_cola'] ??
            '')
        .toString();
  }

  double get valorTotal {
    final valor = widget.pagamento['valor_total'] ?? widget.pagamento['valor'];
    if (valor is num) return valor.toDouble();
    return double.tryParse(valor?.toString() ?? '') ?? 0;
  }

  String get valorTotalFormatado =>
      'R\$ ${valorTotal.toStringAsFixed(2).replaceAll('.', ',')}';

  Future<void> _consultarPagamento({
    bool validacaoFinal = false,
    bool manual = false,
  }) async {
    if (!mounted || _cancelandoPix) return;
    if (pagamentoId.isEmpty || _confirmacaoProcessada) {
      if (validacaoFinal && !_confirmacaoProcessada) {
        _iniciarVerificacaoPendente();
      }
      return;
    }
    if (_consultando) {
      if (validacaoFinal) _expiracaoPendente = true;
      return;
    }
    setState(() => _consultando = true);

    try {
      final response =
          widget.reservaIngressoId != null && widget.clienteId != null
          ? await apiService.consultarReserva(
              reservaId: widget.reservaIngressoId!,
              clienteId: widget.clienteId!,
            )
          : widget.mercadoPago
          ? await apiService.consultarCheckoutMercadoPago(
              preferenceId: pagamentoId,
            )
          : await apiService.consultarPixPorPagamentoId(
              pagamentoId: pagamentoId,
            );

      if (!mounted || _cancelandoPix) return;
      final statusAtual =
          (response['status_pagamento'] ?? response['status'] ?? '')
              .toString()
              .toUpperCase();

      if (statusAtual == 'PAGO') {
        _confirmacaoProcessada = true;
        _timerStatus?.cancel();
        _timerExpiracao?.cancel();
        if (!mounted) return;
        CartBadgeNotifier.limpar();
        CarteiraBadgeNotifier.atualizar();
        final navigator = Navigator.of(context);
        final navigatorPrincipal = Navigator.of(context, rootNavigator: true);
        final rotaPix = ModalRoute.of(context);
        final rotaSucesso = MaterialPageRoute<void>(
          builder: (_) => PagamentoSucessoScreen(
            sucesso: true,
            cashbackGerado:
                double.tryParse('${response['cashback_gerado'] ?? 0}') ?? 0,
            lojaDestino: widget.loja,
            oferecerCardapio: _compraDeIngresso,
          ),
        );
        if (identical(navigator, navigatorPrincipal)) {
          navigator.pushReplacement(rotaSucesso);
        } else {
          // A confirmação permanece em tela cheia, fora do fluxo do evento.
          navigatorPrincipal.push(rotaSucesso);
          if (rotaPix != null) navigator.removeRoute(rotaPix);
        }
      } else if ({'EXPIRED', 'EXPIRADO', 'EXPIRADA'}.contains(statusAtual)) {
        await _encerrarComoExpirado();
      } else if (_compraDeIngresso &&
          (response['status'] ?? '').toString().toUpperCase() == 'EXPIRADA' &&
          statusAtual != 'ESTORNADO' &&
          statusAtual != 'REFUNDED') {
        await _encerrarComoExpirado(tipo: PrazoExpiradoTipo.reserva);
      } else if (statusAtual == 'ESTORNADO' || statusAtual == 'REFUNDED') {
        await _encerrarComoExpirado(tipo: PrazoExpiradoTipo.estorno);
      } else if ({
        'SUBSTITUIDO',
        'CANCELADO',
        'CANCELLED',
        'CANCELED',
      }.contains(statusAtual)) {
        _confirmacaoProcessada = true;
        _timerStatus?.cancel();
        _timerExpiracao?.cancel();
        if (!mounted) return;
        AppSnackBar.erro(context, _mensagemPagamentoNaoConcluido);
        Navigator.pop(context, false);
      } else {
        if (validacaoFinal) _iniciarVerificacaoPendente();
        if (manual) {
          AppSnackBar.aviso(
            context,
            _pixDeTeste
                ? 'O Pix continua pendente. Este QR Code de teste não permite concluir o pagamento.'
                : 'O pagamento ainda não foi confirmado. Se você já pagou, aguarde a confirmação sem pagar novamente.',
          );
        }
      }
    } catch (_) {
      if (validacaoFinal) _iniciarVerificacaoPendente();
      if (manual && mounted) {
        AppSnackBar.erro(
          context,
          'Não foi possível consultar o pagamento agora. Tente verificar novamente.',
        );
      }
      // Enquanto houver tempo, a proxima consulta tenta novamente.
    } finally {
      if (mounted) setState(() => _consultando = false);
      if (mounted && _expiracaoPendente && !_confirmacaoProcessada) {
        _expiracaoPendente = false;
        unawaited(_consultarPagamento(validacaoFinal: true));
      }
    }
  }

  Future<void> _adicionarItens() async {
    if (_cancelandoPix || _confirmacaoProcessada) return;
    setState(() => _cancelandoPix = true);
    try {
      await apiService.cancelarPixMercadoPago(pagamentoId: pagamentoId);
      if (!mounted) return;
      _confirmacaoProcessada = true;
      _timerStatus?.cancel();
      _timerExpiracao?.cancel();
      MainNavigationController.irParaHome();
      MainNavigationController.abrirTela(DetalheLojaScreen(loja: widget.loja));
      MainNavigationController.abrirTela(ProdutosLojaScreen(loja: widget.loja));
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
        (_) => false,
      );
    } catch (erro) {
      if (!mounted) return;
      AppSnackBar.erro(context, erro.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _cancelandoPix = false);
    }
  }

  void _iniciarVerificacaoPendente() {
    if (_confirmacaoProcessada || !mounted) return;
    setState(() => _verificandoAposExpiracao = true);
    _timerStatus?.cancel();
    if (pagamentoId.isNotEmpty) {
      _timerStatus = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _consultarPagamento(validacaoFinal: true),
      );
    }
  }

  Future<void> _encerrarComoExpirado({
    PrazoExpiradoTipo tipo = PrazoExpiradoTipo.pix,
  }) async {
    if (_confirmacaoProcessada || !mounted) return;
    _confirmacaoProcessada = true;
    _timerStatus?.cancel();
    _timerExpiracao?.cancel();
    await mostrarPrazoExpirado(context, tipo: tipo);
    if (mounted) {
      Navigator.pop(context, tipo != PrazoExpiradoTipo.pix);
    }
  }

  double get _progressoExpiracao {
    final total = _duracaoValidade.inMilliseconds;
    if (total <= 0) return 0;
    return (_tempoRestante.inMilliseconds / total).clamp(0.0, 1.0);
  }

  String get _tempoRestanteFormatado {
    final minutos = _tempoRestante.inMinutes;
    final segundos = _tempoRestante.inSeconds.remainder(60);
    return '${minutos.toString().padLeft(2, '0')}:'
        '${segundos.toString().padLeft(2, '0')}';
  }

  Widget _barraExpiracao() {
    final urgente = _tempoRestante <= const Duration(minutes: 1);
    final cor = corPrazoPix(_tempoRestante, _duracaoValidade);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cor.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.timer_outlined, size: 20, color: cor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'QR Code Pix expira em $_tempoRestanteFormatado',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: urgente ? Colors.red.shade700 : Colors.black87,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _progressoExpiracao,
              minHeight: 8,
              backgroundColor: Colors.grey.shade200,
              valueColor: AlwaysStoppedAnimation<Color>(cor),
            ),
          ),
        ],
      ),
    );
  }

  void copiarCodigoPix(BuildContext context) {
    if (codigoPix.trim().isEmpty) {
      AppSnackBar.aviso(context, 'Código PIX não disponível');
      return;
    }

    Clipboard.setData(ClipboardData(text: codigoPix));

    AppSnackBar.sucesso(context, 'Código PIX copiado com sucesso');
  }

  Widget _qrCodeWidget({required double tamanho}) {
    if (codigoPix.trim().isEmpty) {
      return Container(
        width: tamanho,
        height: tamanho,
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(20),
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.qr_code_2_rounded,
          size: 72,
          color: Colors.black54,
        ),
      );
    }

    return Container(
      width: tamanho,
      height: tamanho,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: QrImageView(
        data: codigoPix,
        version: QrVersions.auto,
        size: tamanho - 20,
        backgroundColor: Colors.white,
        errorCorrectionLevel: QrErrorCorrectLevel.M,
      ),
    );
  }

  Widget _informacoesPagamento() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text(
          'Pagamento iniciado',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const Text('Aguardando pagamento'),
        const SizedBox(height: 12),

        if (_pixDeTeste) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.amber.shade300),
            ),
            child: const Text(
              'Ambiente de teste do Mercado Pago. Este QR Code valida a criação do Pix, mas não permite concluir ou aprovar o pagamento. Não use seu banco para pagá-lo. A compra só será liberada após uma confirmação válida do Mercado Pago.',
            ),
          ),
          const SizedBox(height: 12),
        ],

        _barraExpiracao(),
        const SizedBox(height: 8),
        Text(
          _compraDeIngresso
              ? 'Os ingressos serão confirmados após a aprovação do pagamento.'
              : 'A compra será confirmada após a aprovação do pagamento.',
        ),
        if (_podeAdicionarItens) ...[
          const SizedBox(height: 8),
          const Text('Para adicionar itens, o Pix atual será cancelado e você poderá gerar outro com o novo valor.'),
        ],

        if (_verificandoAposExpiracao) ...[
          const SizedBox(height: 12),
          const Text(
            'O tempo do QR Code terminou, mas a confirmação do pagamento ainda não foi verificada. Não pague novamente até conferir a compra na carteira.',
            style: TextStyle(color: Colors.deepOrange),
          ),
        ],

        if (widget.mercadoPago || _verificandoAposExpiracao)
          TextButton.icon(
            onPressed: _consultando
                ? null
                : () => _consultarPagamento(
                    validacaoFinal: _verificandoAposExpiracao,
                    manual: true,
                  ),
            icon: const Icon(Icons.refresh),
            label: const Text('Verificar pagamento agora'),
          ),

        const SizedBox(height: 12),
        const Text(
          'Ou copie o código PIX',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
        ),

        const SizedBox(height: 10),

        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          child: SelectableText(
            codigoPix.trim().isEmpty ? 'Código PIX não disponível' : codigoPix,
            style: TextStyle(
              color: Colors.grey.shade800,
              height: 1.3,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }

  Widget _areaQrCode(double tamanho, {required bool mostrarTitulo}) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: mostrarTitulo ? 12 : 8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mostrarTitulo) ...[
            const Text(
              'Escaneie o QR Code',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
          ],
          Center(child: _qrCodeWidget(tamanho: tamanho)),
          const SizedBox(height: 12),
          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              onPressed: () => copiarCodigoPix(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              icon: const Icon(Icons.copy_all_rounded, size: 20),
              label: const Text(
                'Copiar código PIX',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_podeAdicionarItens,
      child: Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      appBar: ClubbarAppBar(
        titulo: widget.loja.nome,
        mostrarVoltar: !_podeAdicionarItens,
        mostrarSessao: false,
        onVoltar: () {
          Navigator.pop(context);
        },
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClubbarPageHeader(
            titulo: 'Pagamento via Pix',
            subtitulo: _pixDeTeste
                ? 'Pix de teste: QR Code gerado para validar a integração'
                : 'Use o QR Code para concluir sua compra',
            icone: Icons.pix,
            corIcone: Colors.green,
            corTitulo: Colors.blue,
            conteudoInferior: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: [
                  const Icon(Icons.payments_outlined, color: Colors.green),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Valor total',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    valorTotalFormatado,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: Colors.green,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_podeAdicionarItens)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: OutlinedButton.icon(
                onPressed: _cancelandoPix ? null : _adicionarItens,
                icon: const Icon(Icons.add_shopping_cart),
                label: Text(_cancelandoPix ? 'Cancelando Pix...' : 'Adicionar + itens'),
              ),
            ),
          Expanded(
            child: SafeArea(
              top: false,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final ladoALado = constraints.maxWidth >= 600;
                  final mostrarTitulo = constraints.maxHeight >= 300;
                  final tamanhoQr =
                      (ladoALado
                              ? constraints.maxHeight -
                                    (mostrarTitulo ? 116 : 74)
                              : constraints.maxHeight * .4)
                          .clamp(ladoALado ? 48.0 : 96.0, 200.0);
                  final qrCode = _areaQrCode(
                    tamanhoQr,
                    mostrarTitulo: mostrarTitulo,
                  );
                  if (ladoALado) {
                    return Row(
                      children: [
                        Expanded(child: _informacoesPagamento()),
                        SizedBox(width: 300, child: Center(child: qrCode)),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _informacoesPagamento()),
                      qrCode,
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
