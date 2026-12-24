import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart';

import '../../models/loja.dart';
import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../widgets/clubbar_navigation_bar.dart';
import '../../widgets/explicacao_taxas_ingresso.dart';
import '../../widgets/prazo_expirado_dialog.dart';
import 'politica_compra_screen.dart';
import 'asaas_checkout_screen.dart';
import 'mercado_pago_card_screen.dart';
import 'mercado_pago_cartao_salvo_screen.dart';
import 'mercado_pago_primeiro_cartao_screen.dart';
import 'cartao_salvo_dialog.dart';
import 'mercado_pago_brick_stub.dart'
    if (dart.library.html) 'mercado_pago_brick_web.dart';
import 'apple_pay_orders.dart';
import 'google_pay_cielo_button.dart';
import 'apple_pay_checkout_stub.dart'
    if (dart.library.io) 'apple_pay_checkout_ios.dart'
    if (dart.library.html) 'apple_pay_checkout_web.dart';
import 'stripe_apple_pay_embutido_stub.dart'
    if (dart.library.js_interop) 'stripe_apple_pay_embutido_web.dart';
import '../../config/app_config.dart';
import '../../services/cart_badge_notifier.dart';
import '../../services/carteira_badge_notifier.dart';
import '../../services/cep_service.dart';
import 'pix_pagamento_screen.dart';
import 'pix_cpf_screen.dart';
import 'pagamento_sucesso_screen.dart';
import '../dados_pessoais/dados_pessoais_screen.dart';
import '../carteira/carteira_screen.dart';
import '../atendimento_cora/atendimento_cora_screen.dart';
import '../main/main_navigation_screen.dart';
import '../perfil/perfil_screen.dart';
import '../../services/main_navigation_controller.dart';
import '../../utils/app_snackbar.dart';
import '../../utils/cpf_utils.dart';
import '../../utils/horario_brasil.dart';
import '../../core/theme/app_colors.dart';

class EscolhaPagamentoScreen extends StatefulWidget {
  final Loja loja;

  final double totalProdutos;
  final double totalIngressos;

  final double? taxaConveniencia;
  final double? totalPagar;

  final VoidCallback? onVoltar;
  final int? reservaIngressoId;
  final DateTime? reservaExpiracao;
  final ValueChanged<DateTime>? onPrazoReservaAlterado;
  final ApiService? apiService;
  final AuthStorage? authStorage;

  const EscolhaPagamentoScreen({
    super.key,
    required this.loja,
    required this.totalProdutos,
    this.totalIngressos = 0,
    this.taxaConveniencia,
    this.totalPagar,
    this.onVoltar,
    this.reservaIngressoId,
    this.reservaExpiracao,
    this.onPrazoReservaAlterado,
    this.apiService,
    this.authStorage,
  });

  @override
  State<EscolhaPagamentoScreen> createState() => _EscolhaPagamentoScreenState();
}

class _EscolhaPagamentoScreenState extends State<EscolhaPagamentoScreen> {
  late final ApiService apiService = widget.apiService ?? ApiService();
  late final AuthStorage authStorage = widget.authStorage ?? AuthStorage();

  String? _metodoPagamentoProcessando;
  bool carregandoCashback = false;
  bool usarCashback = false;
  bool cashbackAtivo = false;
  double cashbackUtilizavel = 0;
  double saldoCashback = 0;
  bool falhaConsultaCashback = false;
  String _provedorPagamento = 'MERCADO_PAGO';
  bool _provedorConfirmado = false;
  bool _falhaProvedor = false;
  bool _applePayDisponivel = false;
  bool _applePayProdutos = false;
  String? _cieloSandboxMerchant;
  String? _cieloSandboxPedido;
  bool _stripeApplePayPiloto = false;
  bool _stripeApplePay = false;
  bool _stripeApplePayEmbutido = false;
  bool _stripePix = false;
  int _tentativaApplePayDireto = 0;
  late Future<Map<String, dynamic>> _perfilPagamento;
  final _campoCpfNoPagamento = GlobalKey<FormFieldState<String>>();
  final _cpfNoPagamentoCtrl = TextEditingController();
  bool _salvandoCpfNoPagamento = false;
  int _montagemApplePay = 0;
  bool _applePayEnviado = false;
  bool _conexaoMercadoPagoPendente = false;
  String? _mercadoPagoPublicKey;
  bool receberNoEndereco = true;
  Map<String, dynamic>? _perfilEntrega;
  bool _carregandoEndereco = false;
  bool _erroEndereco = false;
  Map<String, dynamic>? campanhaDoacao;
  Timer? _timerReserva;
  final ValueNotifier<Duration> _tempoReservaNotifier = ValueNotifier(
    Duration.zero,
  );
  DateTime? _reservaExpiracaoAtual;
  Duration _tempoReservaRestante = Duration.zero;
  bool _reservaExpirada = false;
  bool _verificandoReserva = false;
  bool _carregandoResumoIngresso = false;
  bool _erroResumoIngresso = false;
  String? _provedorResumoIngresso;
  Map<String, dynamic>? _cotacaoIngresso;

  bool get carregandoPagamento =>
      _metodoPagamentoProcessando != null ||
      _salvandoCpfNoPagamento ||
      _verificandoReserva ||
      _carregandoResumoIngresso ||
      _erroResumoIngresso ||
      !_provedorConfirmado ||
      (_reservaExpiracaoAtual != null &&
          _tempoReservaRestante <= Duration.zero);
  bool get _usaMercadoPago => _provedorPagamento == 'MERCADO_PAGO';
  bool get _usaStripe => _provedorPagamento == 'STRIPE';

  bool get _mostrarStripeApplePayPiloto =>
      kIsWeb &&
      compraDeProdutos &&
      _stripeApplePayPiloto &&
      (totalPagar * 100).round() == 1000 &&
      applePayDisponivelNoDispositivo();

  bool get _mostrarStripeApplePay =>
      compraDeProdutos &&
      _stripeApplePay &&
      totalPagar > 0 &&
      (kIsWeb
          ? applePayDisponivelNoDispositivo()
          : defaultTargetPlatform == TargetPlatform.iOS);

  bool _podeUsarApplePay(double valor) =>
      _applePayDisponivel &&
      _provedorConfirmado &&
      !_stripeApplePay &&
      _usaMercadoPago &&
      (_mercadoPagoPublicKey?.trim().isNotEmpty ?? false) &&
      (!kIsWeb ||
          (AppConfig.applePayWebDisponivel(Uri.base) &&
              AppConfig.applePayWebPermitido(
                valor: valor,
                ingresso: !compraDeProdutos,
                produtosHabilitados: _applePayProdutos,
              )));
  ValueListenable<Duration>? get _tempoReservaParaCheckout =>
      widget.reservaIngressoId != null && _reservaExpiracaoAtual != null
      ? _tempoReservaNotifier
      : null;

  String get _tempoReservaFormatado {
    final tempo = HorarioBrasil.segundosRestantes(_tempoReservaRestante);
    final minutos = tempo ~/ 60;
    final segundos = tempo % 60;
    return '${minutos.toString().padLeft(2, '0')}:'
        '${segundos.toString().padLeft(2, '0')}';
  }

  Widget _barraTempoReserva() {
    if (_reservaExpiracaoAtual == null) return const SizedBox.shrink();
    final urgente = _tempoReservaRestante <= const Duration(minutes: 2);
    final cor = urgente ? Colors.red : Colors.amber.shade800;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, color: cor),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tempo para concluir a compra: $_tempoReservaFormatado',
                  style: TextStyle(fontWeight: FontWeight.w800, color: cor),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Os ingressos ficam reservados durante este prazo. Ao gerar o Pix, o prazo para pagamento será mostrado na próxima tela.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _perfilPagamento = _consultarPerfilPagamento();
    if ((kIsWeb && AppConfig.applePayWebDisponivel(Uri.base)) ||
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS && AppConfig.isDev)) {
      verificarApplePayDisponivelNoDispositivo().then((disponivel) {
        if (!mounted) return;
        setState(() => _applePayDisponivel = disponivel);
      });
    }
    _reservaExpiracaoAtual = widget.reservaExpiracao;
    if (widget.reservaExpiracao != null) {
      _timerReserva = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _atualizarTempoReserva(),
      );
      _atualizarTempoReserva();
    }
    if (widget.reservaIngressoId == null && widget.totalProdutos > 0) {
      _carregarCashback();
    }
    _carregarCampanhaDoacao();
    if (entregaDisponivel) _carregarEnderecoEntrega();
    if (widget.reservaIngressoId != null) {
      _carregarResumoIngresso();
    } else {
      _carregarProvedorPagamento();
      _carregarGooglePayCielo();
    }
  }

  @override
  void dispose() {
    _timerReserva?.cancel();
    _cpfNoPagamentoCtrl.dispose();
    _tempoReservaNotifier.dispose();
    super.dispose();
  }

  void _atualizarTempoReserva() {
    final expiracao = _reservaExpiracaoAtual;
    if (expiracao == null || _reservaExpirada) return;

    final restante = expiracao.difference(HorarioBrasil.agora());
    final atualizado = restante.isNegative ? Duration.zero : restante;
    _tempoReservaNotifier.value = atualizado;
    if (mounted) setState(() => _tempoReservaRestante = atualizado);
    if (atualizado > Duration.zero) return;

    _timerReserva?.cancel();
    unawaited(_verificarExpiracaoDaReserva());
  }

  void _sincronizarPrazoReserva(Map<String, dynamic> resposta) {
    if (widget.reservaIngressoId == null || !mounted) return;
    final segundos = int.tryParse('${resposta['segundos_restantes']}');
    final novaExpiracao = segundos != null && segundos >= 0
        ? HorarioBrasil.agora().add(Duration(seconds: segundos))
        : HorarioBrasil.deTextoUtc(resposta['data_expiracao']);
    if (novaExpiracao != null) {
      setState(() => _reservaExpiracaoAtual = novaExpiracao);
      widget.onPrazoReservaAlterado?.call(novaExpiracao);
      _atualizarTempoReserva();
    }
  }

  Future<void> _verificarExpiracaoDaReserva() async {
    if (_verificandoReserva || widget.reservaIngressoId == null) return;
    if (mounted) setState(() => _verificandoReserva = true);
    try {
      final clienteId = await authStorage.obterClienteId();
      if (clienteId == null) throw Exception('Cliente não identificado.');
      final reserva = await apiService.consultarReserva(
        reservaId: widget.reservaIngressoId!,
        clienteId: clienteId,
      );
      if (!mounted) return;
      final statusPagamento = (reserva['status_pagamento'] ?? '')
          .toString()
          .toUpperCase();
      if (statusPagamento == 'PAGO') {
        _abrirTelaPagamentoSucesso(reserva);
        return;
      }
      if (statusPagamento == 'ESTORNADO') {
        await _encerrarReservaComAviso(PrazoExpiradoTipo.estorno);
        return;
      }
      final segundos = int.tryParse('${reserva['segundos_restantes']}');
      final situacao = (reserva['status'] ?? '').toString().toUpperCase();
      if (segundos != null &&
          segundos > 0 &&
          !{'EXPIRADA', 'CANCELADA'}.contains(situacao)) {
        setState(() {
          _reservaExpiracaoAtual = HorarioBrasil.agora().add(
            Duration(seconds: segundos),
          );
        });
        widget.onPrazoReservaAlterado?.call(_reservaExpiracaoAtual!);
        _atualizarTempoReserva();
        _timerReserva = Timer.periodic(
          const Duration(seconds: 1),
          (_) => _atualizarTempoReserva(),
        );
        return;
      }
      if (!{'EXPIRADA', 'CANCELADA'}.contains(situacao) && segundos == null) {
        throw Exception('Não foi possível confirmar a validade da reserva.');
      }
      await _encerrarReservaComAviso(PrazoExpiradoTipo.reserva);
    } catch (_) {
      if (mounted) {
        AppSnackBar.aviso(
          context,
          'Não foi possível verificar a reserva. Confira sua conexão e tente novamente.',
        );
        _timerReserva = Timer.periodic(
          const Duration(seconds: 10),
          (_) => _atualizarTempoReserva(),
        );
      }
    } finally {
      if (mounted) setState(() => _verificandoReserva = false);
    }
  }

  Future<void> _encerrarReservaComAviso(PrazoExpiradoTipo tipo) async {
    _reservaExpirada = true;
    final navigator = Navigator.of(context);
    final navigatorPrincipal = Navigator.of(context, rootNavigator: true);
    final rotaPrincipal = ModalRoute.of(navigator.context);
    final rotaAtual = ModalRoute.of(context);
    await mostrarPrazoExpirado(context, tipo: tipo);
    if (!mounted) return;
    if (!identical(navigator, navigatorPrincipal)) {
      // Fecha também um checkout aberto por cima do fluxo do evento.
      navigatorPrincipal.popUntil(
        (rota) => rota == rotaPrincipal || rota.isFirst,
      );
    }
    navigator.popUntil((rota) => rota == rotaAtual || rota.isFirst);
    if (mounted && rotaAtual?.isFirst != true) navigator.pop(false);
  }

  Future<void> _carregarCashback() async {
    setState(() => carregandoCashback = true);
    try {
      final clienteId = await authStorage.obterClienteId();
      if (clienteId == null) return;
      final dados = await apiService.cashbackDisponivel(
        clienteId: clienteId,
        lojaId: widget.loja.id,
        totalCompra: widget.totalProdutos,
      );
      if (mounted) {
        setState(() {
          falhaConsultaCashback = false;
          cashbackAtivo = dados['ativo'] == true;
          cashbackUtilizavel =
              double.tryParse('${dados['valor_utilizavel']}') ?? 0;
          saldoCashback = double.tryParse('${dados['saldo_disponivel']}') ?? 0;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          falhaConsultaCashback = true;
          usarCashback = false;
          cashbackUtilizavel = 0;
          saldoCashback = 0;
        });
      }
    } finally {
      if (mounted) setState(() => carregandoCashback = false);
    }
  }

  Future<void> _carregarCampanhaDoacao() async {
    try {
      final campanha = await apiService.campanhaDoacaoVigente(
        lojaId: widget.loja.id,
        reservaIngressoId: widget.reservaIngressoId,
      );
      if (mounted) setState(() => campanhaDoacao = campanha);
    } catch (_) {
      // A campanha é apenas informativa no checkout. Uma indisponibilidade
      // dela não pode impedir o cliente de concluir uma compra.
    }
  }

  Future<void> _carregarProvedorPagamento({bool obrigatorio = false}) async {
    try {
      final dados = await apiService.consultarProvedorPagamentoLoja(
        lojaId: widget.loja.id,
      );
      if (!mounted) return;
      setState(() {
        _provedorPagamento = (dados['provedor_pagamento'] ?? 'MERCADO_PAGO')
            .toString()
            .toUpperCase();
        _provedorConfirmado = true;
        _applePayProdutos = dados['apple_pay_produtos'] == true;
        _stripeApplePayPiloto = dados['stripe_apple_pay_piloto'] == true;
        _stripeApplePay = dados['stripe_apple_pay'] == true;
        _stripeApplePayEmbutido = dados['stripe_apple_pay_embutido'] == true;
        _stripePix = dados['stripe_pix'] == true;
        _falhaProvedor = false;
        _conexaoMercadoPagoPendente = false;
        _mercadoPagoPublicKey = _usaMercadoPago
            ? dados['mercado_pago_public_key']?.toString()
            : null;
      });
    } catch (erro) {
      if (mounted) {
        setState(() {
          _provedorConfirmado = false;
          _stripeApplePayPiloto = false;
          _stripeApplePay = false;
          _stripeApplePayEmbutido = false;
          _stripePix = false;
          _falhaProvedor = true;
          final mensagem = erro.toString().toLowerCase();
          _conexaoMercadoPagoPendente = mensagem.contains('mercado pago') &&
              mensagem.contains('conect');
          usarCashback = false;
        });
      }
      if (obrigatorio) rethrow;
      // Uma falha na consulta não confirma o provedor nem permite pagamento.
    }
  }

  Future<void> _carregarResumoIngresso() async {
    if (!mounted || widget.reservaIngressoId == null) return;
    setState(() {
      _carregandoResumoIngresso = true;
      _erroResumoIngresso = false;
      _cotacaoIngresso = null;
      _provedorResumoIngresso = null;
    });
    try {
      await _carregarProvedorPagamento(obrigatorio: true);
      if (!mounted) return;
      Map<String, dynamic>? cotacao;
      if (_usaMercadoPago) {
        final clienteId = await authStorage.obterClienteId();
        if (clienteId == null || clienteId <= 0) {
          throw Exception('Cliente não identificado');
        }
        cotacao = await apiService.cotarReservaMercadoPago(
          reservaId: widget.reservaIngressoId!,
          clienteId: clienteId,
          metodo: 'PIX',
        );
        for (final campo in ['ingressos', 'conveniencia', 'processamento', 'total', 'percentual_conveniencia']) {
          if (cotacao[campo] is! num) throw Exception('Cotação incompleta');
        }
      }
      if (!mounted) return;
      setState(() {
        _cotacaoIngresso = cotacao;
        _provedorResumoIngresso = _provedorPagamento;
      });
    } catch (_) {
      if (mounted) setState(() => _erroResumoIngresso = true);
    } finally {
      if (mounted) setState(() => _carregandoResumoIngresso = false);
    }
  }

  String get _tituloTaxaConveniencia {
    final cotacao = _cotacaoIngresso;
    if (cotacao == null) return 'Taxa de conveniência';
    if (cotacao['minimo_aplicado'] == true) {
      return 'Taxa de conveniência (mínimo aplicado)';
    }
    final percentual = (cotacao['percentual_conveniencia'] as num).toDouble();
    final texto = percentual.toStringAsFixed(percentual == percentual.truncateToDouble() ? 0 : 2).replaceAll('.', ',');
    return 'Taxa de conveniência ($texto%)';
  }

  Future<void> _validarProvedorDoResumo() async {
    if (widget.reservaIngressoId == null || _provedorResumoIngresso == _provedorPagamento) return;
    await _carregarResumoIngresso();
    throw Exception('O resumo da compra foi atualizado. Confira os valores antes de continuar.');
  }

  double get percentualTaxaProduto => widget.loja.vrtaxaprod;
  double get percentualTaxaIngresso => widget.loja.vrtaxaing;

  double get taxaProdutoSplit =>
      widget.totalProdutos * (percentualTaxaProduto / 100);

  double get taxaIngressoCliente =>
      widget.taxaConveniencia ??
      widget.totalIngressos * (percentualTaxaIngresso / 100);

  double get taxaClubbarTotal => taxaProdutoSplit + taxaIngressoCliente;

  bool get compraDeProdutos => widget.reservaIngressoId == null;
  bool get _pixIngressoIndisponivel => !compraDeProdutos && !_usaMercadoPago;

  bool get entregaDisponivel => compraDeProdutos && widget.loja.permiteEntrega;
  bool get entregaSelecionada => entregaDisponivel && receberNoEndereco;

  Future<void> _carregarEnderecoEntrega() async {
    if (mounted) setState(() { _carregandoEndereco = true; _erroEndereco = false; });
    try {
      final perfil = await apiService.buscarMeuPerfil();
      if (mounted) setState(() => _perfilEntrega = perfil);
    } catch (_) {
      if (mounted) setState(() { _perfilEntrega = null; _erroEndereco = true; });
    } finally {
      if (mounted) setState(() => _carregandoEndereco = false);
    }
  }

  Future<void> _editarEnderecoEntrega() async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => const DadosPessoaisScreen(
        abertaComoRota: true, mostrarEndereco: true,
      )),
    );
    _atualizarPerfilPagamento();
    if (mounted) await _carregarEnderecoEntrega();
  }

  Widget _enderecoEntrega() {
    final perfil = _perfilEntrega;
    String campo(String nome) => (perfil?[nome] ?? '').toString().trim();
    String exibir(String valor) => valor.isEmpty ? 'não informado' : valor;
    final complemento = campo('complcliente');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Endereço de entrega', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          if (_carregandoEndereco)
            const Text('Carregando endereço...')
          else if (_erroEndereco)
            const Text('Não foi possível carregar seu endereço.')
          else ...[
            Text('${exibir(campo('endcliente'))}, ${exibir(campo('nrendcliente'))}${complemento.isEmpty ? '' : ' • $complemento'}'),
            Text('Bairro: ${exibir(campo('bairrocliente'))}'),
            Text('${exibir(campo('cidadecliente'))} - ${exibir(campo('ufcliente'))}'),
            Text('CEP: ${exibir(campo('cepcliente'))}'),
            if (perfil == null || !_temEnderecoCobrancaCompleto(perfil))
              const Text('Complete o endereço para receber seu pedido.'),
          ],
          TextButton.icon(
            onPressed: carregandoPagamento || _carregandoEndereco ? null : _editarEnderecoEntrega,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Editar endereço cadastrado'),
          ),
          if (_erroEndereco)
            TextButton(onPressed: _carregarEnderecoEntrega, child: const Text('Tentar novamente')),
        ]),
      ),
    );
  }

  String get _mensagemPagamentoNaoConcluido => compraDeProdutos
      ? 'Pagamento não concluído. Os produtos selecionados foram mantidos.'
      : 'Pagamento do ingresso não concluído.';

  String get _mensagemPagamentoNaoConfirmado => compraDeProdutos
      ? 'Pagamento não confirmado. Os produtos selecionados foram mantidos.'
      : 'Pagamento do ingresso não confirmado.';

  double get cashbackAplicado =>
      compraDeProdutos && _provedorConfirmado && usarCashback
      ? cashbackUtilizavel
      : 0;

  double get totalPagar =>
      widget.totalProdutos +
      widget.totalIngressos +
      taxaIngressoCliente -
      cashbackAplicado;

  double get valorParceiro => totalPagar - taxaClubbarTotal;

  String _moeda(double valor) {
    return 'R\$ ${valor.toStringAsFixed(2).replaceAll('.', ',')}';
  }

  Future<void> _mostrarErroPix(Object erro) async {
    final mensagem = apiService.mensagemErroAmigavel(erro);
    final reservaExpirada =
        mensagem.toLowerCase().contains('reserva não está disponível') ||
        mensagem.toLowerCase().contains('reserva de ingressos expirou');
    if (reservaExpirada && widget.reservaIngressoId != null) {
      await _verificarExpiracaoDaReserva();
      return;
    }
    if (reservaExpirada) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sua reserva expirou. Inicie uma nova compra de ingresso.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (erro.toString().toLowerCase().contains('timeout')) {
      AppSnackBar.aviso(
        context,
        'A conexão demorou. Antes de gerar outro PIX, confira se a compra apareceu na carteira.',
      );
      return;
    }
    final exigeDocumento =
        mensagem.toLowerCase().contains('cpf') ||
        mensagem.toLowerCase().contains('cnpj');
    if (!exigeDocumento) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mensagem), backgroundColor: Colors.red),
      );
      return;
    }

    await _solicitarCpfParaPix();
  }

  Future<void> _solicitarCpfParaPix({bool mostrarEndereco = false}) async {
    await _solicitarCpfParaPagamento('Pix', mostrarEndereco: mostrarEndereco);
  }

  Future<void> _solicitarCpfParaPagamento(
    String metodo, {
    bool mostrarEndereco = false,
  }) async {
    final atualizar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Complete seus dados'),
        content: Text('Para prosseguir com $metodo, informe um CPF válido nos seus dados pessoais e tente novamente.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Agora não'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.amareloCerveja,
              foregroundColor: Colors.black,
            ),
            icon: const Icon(Icons.badge_rounded),
            label: const Text('Atualizar dados'),
          ),
        ],
      ),
    );
    if (atualizar == true && mounted) {
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => DadosPessoaisScreen(
            abertaComoRota: true,
            mostrarEndereco: mostrarEndereco,
          ),
        ),
      );
      _atualizarPerfilPagamento();
    }
  }

  bool _temEnderecoCobrancaCompleto(Map<String, dynamic> perfil) {
    final cep = (perfil['cepcliente'] ?? '').toString().replaceAll(
      RegExp(r'[^0-9]'),
      '',
    );
    return [
          perfil['endcliente'],
          perfil['nrendcliente'],
          perfil['bairrocliente'],
          perfil['cidadecliente'],
          perfil['ufcliente'],
        ].every((campo) => (campo ?? '').toString().trim().isNotEmpty) &&
        cep.length == 8;
  }

  bool _temCpfValido(Map<String, dynamic> perfil) {
    return CpfUtils.validar(perfil['nrcpfcliente']?.toString());
  }

  Future<bool> _garantirEnderecoParaCartao() async {
    final perfil = await apiService.buscarMeuPerfil();
    if (!mounted || _orientarCpfNoPagamento(perfil)) return false;
    final temEndereco = _temEnderecoCobrancaCompleto(perfil);
    final temCpf = _temCpfValido(perfil);
    if (temEndereco && temCpf) {
      return true;
    }

    final formKey = GlobalKey<FormState>();
    final cepCtrl = TextEditingController(
      text: (perfil['cepcliente'] ?? '').toString(),
    );
    final cpfCtrl = TextEditingController(
      text: CpfUtils.formatar(perfil['nrcpfcliente']?.toString()),
    );
    final enderecoCtrl = TextEditingController(
      text: (perfil['endcliente'] ?? '').toString(),
    );
    final numeroCtrl = TextEditingController(
      text: (perfil['nrendcliente'] ?? '').toString(),
    );
    final complementoCtrl = TextEditingController(
      text: (perfil['complcliente'] ?? '').toString(),
    );
    final bairroCtrl = TextEditingController(
      text: (perfil['bairrocliente'] ?? '').toString(),
    );
    final cidadeCtrl = TextEditingController(
      text: (perfil['cidadecliente'] ?? '').toString(),
    );
    final ufCtrl = TextEditingController(
      text: (perfil['ufcliente'] ?? '').toString().toUpperCase(),
    );
    var consultandoCep = false;
    String? ultimoCepConsultado;

    Future<void> buscarCep(StateSetter setSheetState) async {
      final cep = cepCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
      if (cep.length != 8 || consultandoCep || cep == ultimoCepConsultado) {
        return;
      }

      setSheetState(() => consultandoCep = true);
      try {
        final endereco = await CepService().buscar(cep);
        if (!mounted) return;

        setSheetState(() {
          ultimoCepConsultado = cep;
          if (endereco.logradouro.isNotEmpty) {
            enderecoCtrl.text = endereco.logradouro;
          }
          if (endereco.bairro.isNotEmpty) {
            bairroCtrl.text = endereco.bairro;
          }
          cidadeCtrl.text = endereco.cidade;
          ufCtrl.text = endereco.uf;
        });
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceFirst('Exception: ', '')),
              backgroundColor: Colors.red,
            ),
          );
        }
      } finally {
        if (mounted) {
          setSheetState(() => consultandoCep = false);
        }
      }
    }

    final salvo = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        var salvando = false;
        InputDecoration campo(String label, {IconData? icone}) =>
            InputDecoration(
              labelText: label,
              prefixIcon: icone == null ? null : Icon(icone),
              border: const OutlineInputBorder(),
            );

        return StatefulBuilder(
          builder: (context, setSheetState) => SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                20 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Endereço para pagamento com cartão',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        temCpf
                            ? 'Para prosseguir com cartão, informe seu endereço. Esses dados ficam salvos para as próximas compras com cartão.'
                            : temEndereco
                                ? 'Para prosseguir com cartão, informe um CPF válido. Esses dados ficam salvos para as próximas compras com cartão.'
                                : 'Para prosseguir com cartão, informe um CPF válido e seu endereço. Esses dados ficam salvos para as próximas compras com cartão.',
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: cpfCtrl,
                        keyboardType: TextInputType.number,
                        decoration: campo('CPF', icone: Icons.badge_outlined),
                        onChanged: (value) {
                          final formatado = CpfUtils.formatar(value);
                          if (formatado != value) {
                            cpfCtrl.value = TextEditingValue(
                              text: formatado,
                              selection: TextSelection.collapsed(
                                offset: formatado.length,
                              ),
                            );
                          }
                        },
                        validator: (value) => CpfUtils.validar(value)
                            ? null
                            : 'Informe um CPF válido',
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: cepCtrl,
                        keyboardType: TextInputType.number,
                        decoration: campo('CEP', icone: Icons.pin_drop_outlined)
                            .copyWith(
                              suffixIcon: consultandoCep
                                  ? const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    )
                                  : IconButton(
                                      tooltip: 'Buscar CEP',
                                      onPressed: () => buscarCep(setSheetState),
                                      icon: const Icon(Icons.search_rounded),
                                    ),
                            ),
                        onChanged: (value) {
                          final cep = value.replaceAll(RegExp(r'[^0-9]'), '');
                          if (cep != ultimoCepConsultado) {
                            ultimoCepConsultado = null;
                          }
                          if (cep.length == 8) buscarCep(setSheetState);
                        },
                        onFieldSubmitted: (_) => buscarCep(setSheetState),
                        validator: (value) =>
                            value?.replaceAll(RegExp(r'[^0-9]'), '').length == 8
                            ? null
                            : 'Informe um CEP válido',
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: enderecoCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: campo(
                          'Logradouro',
                          icone: Icons.signpost_outlined,
                        ),
                        validator: (value) => (value ?? '').trim().isEmpty
                            ? 'Informe o logradouro'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: numeroCtrl,
                              decoration: campo('Número'),
                              validator: (value) => (value ?? '').trim().isEmpty
                                  ? 'Informe o número'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: complementoCtrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: campo('Complemento (opcional)'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: bairroCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: campo('Bairro'),
                        validator: (value) => (value ?? '').trim().isEmpty
                            ? 'Informe o bairro'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextFormField(
                              controller: cidadeCtrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: campo('Cidade'),
                              validator: (value) => (value ?? '').trim().isEmpty
                                  ? 'Informe a cidade'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: ufCtrl,
                              maxLength: 2,
                              textCapitalization: TextCapitalization.characters,
                              decoration: campo('UF').copyWith(counterText: ''),
                              validator: (value) =>
                                  (value ?? '').trim().length == 2
                                  ? null
                                  : 'UF inválida',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              onPressed: salvando
                                  ? null
                                  : () => Navigator.pop(sheetContext, false),
                              child: const Text('Agora não'),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              onPressed: salvando
                                  ? null
                                  : () async {
                                      if (!formKey.currentState!.validate()) {
                                        return;
                                      }
                                      setSheetState(() => salvando = true);
                                      try {
                                        await apiService.atualizarMeuPerfil(
                                          nome: (perfil['nmcliente'] ?? '')
                                              .toString(),
                                          telefone:
                                              (perfil['nrtelcliente'] ?? '')
                                                  .toString(),
                                          cpf: CpfUtils.somenteNumeros(
                                            cpfCtrl.text,
                                          ),
                                          endereco: enderecoCtrl.text,
                                          numero: numeroCtrl.text,
                                          complemento: complementoCtrl.text,
                                          bairro: bairroCtrl.text,
                                          cep: cepCtrl.text.replaceAll(
                                            RegExp(r'[^0-9]'),
                                            '',
                                          ),
                                          cidade: cidadeCtrl.text,
                                          uf: ufCtrl.text,
                                        );
                                        if (context.mounted) {
                                          Navigator.pop(sheetContext, true);
                                        }
                                      } catch (e) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                apiService.mensagemErroAmigavel(
                                                  e,
                                                ),
                                              ),
                                              backgroundColor: Colors.red,
                                            ),
                                          );
                                        }
                                      } finally {
                                        if (context.mounted) {
                                          setSheetState(() => salvando = false);
                                        }
                                      }
                                    },
                              icon: salvando
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.save_outlined),
                              label: const Text('Salvar e continuar'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    cepCtrl.dispose();
    enderecoCtrl.dispose();
    numeroCtrl.dispose();
    complementoCtrl.dispose();
    bairroCtrl.dispose();
    cidadeCtrl.dispose();
    ufCtrl.dispose();
    return salvo == true;
  }

  Future<void> _pagarNaEntrega() async {
    if (!entregaSelecionada || carregandoPagamento) return;
    if (usarCashback) {
      setState(() => usarCashback = false);
      AppSnackBar.info(
        context,
        'O cashback não é aplicado em pedidos pagos na entrega.',
      );
    }
    Map<String, dynamic> perfil;
    try {
      perfil = await apiService.buscarMeuPerfil();
    } catch (_) {
      if (mounted) AppSnackBar.erro(context, 'Não foi possível carregar seu endereço. Tente novamente.');
      return;
    }
    if (!mounted) return;

    final formKey = GlobalKey<FormState>();
    final cep = TextEditingController(text: '${perfil['cepcliente'] ?? ''}');
    final endereco = TextEditingController(
      text: '${perfil['endcliente'] ?? ''}',
    );
    final numero = TextEditingController(
      text: '${perfil['nrendcliente'] ?? ''}',
    );
    final complemento = TextEditingController(
      text: '${perfil['complcliente'] ?? ''}',
    );
    final bairro = TextEditingController(
      text: '${perfil['bairrocliente'] ?? ''}',
    );
    final cidade = TextEditingController(
      text: '${perfil['cidadecliente'] ?? ''}',
    );
    final uf = TextEditingController(text: '${perfil['ufcliente'] ?? ''}');
    final observacao = TextEditingController();

    final dialogo = DialogRoute<Map<String, String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Entrega e pagamento'),
        content: SizedBox(
          width: 420,
          child: Theme(
            data: Theme.of(context).copyWith(
              inputDecorationTheme: const InputDecorationTheme(
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
              ),
            ),
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Você pagará ao receber. Confirme o endereço de entrega.',
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: cep,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'CEP'),
                      validator: (v) =>
                          (v ?? '').replaceAll(RegExp(r'[^0-9]'), '').length ==
                              8
                          ? null
                          : 'CEP inválido',
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: endereco,
                      decoration: const InputDecoration(labelText: 'Endereço'),
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? 'Informe o endereço'
                          : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: numero,
                      decoration: const InputDecoration(labelText: 'Número'),
                      validator: (v) =>
                          (v ?? '').trim().isEmpty ? 'Informe o número' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: complemento,
                      decoration: const InputDecoration(
                        labelText: 'Complemento (opcional)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: bairro,
                      decoration: const InputDecoration(labelText: 'Bairro'),
                      validator: (v) =>
                          (v ?? '').trim().isEmpty ? 'Informe o bairro' : null,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: cidade,
                            decoration: const InputDecoration(
                              labelText: 'Cidade',
                            ),
                            validator: (v) => (v ?? '').trim().isEmpty
                                ? 'Informe a cidade'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 64,
                          child: TextFormField(
                            controller: uf,
                            maxLength: 2,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'UF',
                              counterText: '',
                            ),
                            validator: (v) =>
                                (v ?? '').trim().length == 2 ? null : 'UF',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: observacao,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Referência ou observação (opcional)',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Voltar'),
          ),
          FilledButton.icon(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(dialogContext, {
                'cep': cep.text.replaceAll(RegExp(r'[^0-9]'), ''),
                'endereco': endereco.text.trim(),
                'numero': numero.text.trim(),
                'complemento': complemento.text.trim(),
                'bairro': bairro.text.trim(),
                'cidade': cidade.text.trim(),
                'uf': uf.text.trim().toUpperCase(),
                'observacao': observacao.text.trim(),
              });
            },
            icon: const Icon(Icons.delivery_dining_rounded),
            label: const Text('Enviar pedido'),
          ),
        ],
      ),
    );
    final dados = await Navigator.of(context, rootNavigator: true).push(dialogo);
    await dialogo.completed;
    for (final controller in [
      cep,
      endereco,
      numero,
      complemento,
      bairro,
      cidade,
      uf,
      observacao,
    ]) {
      controller.dispose();
    }
    if (dados == null || !mounted) return;

    setState(() => _metodoPagamentoProcessando = 'ENTREGA');
    try {
      String atual(String campo) => (perfil[campo] ?? '').toString().trim();
      final mudouEndereco = dados['cep'] != atual('cepcliente').replaceAll(RegExp(r'[^0-9]'), '') ||
          dados['endereco'] != atual('endcliente') || dados['numero'] != atual('nrendcliente') ||
          dados['complemento'] != atual('complcliente') || dados['bairro'] != atual('bairrocliente') ||
          dados['cidade'] != atual('cidadecliente') || dados['uf'] != atual('ufcliente').toUpperCase();
      if (mudouEndereco) {
        await apiService.salvarEnderecoCobranca(
          cep: dados['cep']!, endereco: dados['endereco']!, numero: dados['numero']!,
          complemento: dados['complemento'], bairro: dados['bairro']!,
          cidade: dados['cidade']!, uf: dados['uf']!,
        );
        await _carregarEnderecoEntrega();
      }
      final clienteId = await authStorage.obterClienteId();
      if (clienteId == null) throw Exception('Cliente não identificado.');
      await apiService.criarPedidoEntrega(
        clienteId: clienteId,
        organizacaoId: widget.loja.organizacaoId,
        lojaId: widget.loja.id,
        cep: dados['cep']!,
        endereco: dados['endereco']!,
        numero: dados['numero']!,
        complemento: dados['complemento'],
        bairro: dados['bairro']!,
        cidade: dados['cidade']!,
        uf: dados['uf']!,
        observacao: dados['observacao'],
      );
      final quantidade = await apiService.buscarQuantidadeCarrinho(
        clienteId: clienteId,
      );
      CartBadgeNotifier.atualizar(quantidade);
      CarteiraBadgeNotifier.atualizar();
      if (!mounted) return;
      AppSnackBar.sucesso(
        context,
        'Pedido enviado. Acompanhe o aceite na sua Carteira.',
      );
      MainNavigationController.abrirTela(const CarteiraScreen());
    } catch (e) {
      if (mounted) {
        AppSnackBar.erro(context, apiService.mensagemErroAmigavel(e));
      }
    } finally {
      if (mounted) setState(() => _metodoPagamentoProcessando = null);
    }
  }

  Future<Map<String, String>?> _enderecoEntregaDoPerfil({
    bool avisarEnderecoIncompleto = true,
  }) async {
    final perfil = await apiService.buscarMeuPerfil();
    String valor(String campo) => '${perfil[campo] ?? ''}'.trim();
    final endereco = <String, String>{
      'cep': valor('cepcliente').replaceAll(RegExp(r'[^0-9]'), ''),
      'endereco': valor('endcliente'),
      'numero': valor('nrendcliente'),
      'complemento': valor('complcliente'),
      'bairro': valor('bairrocliente'),
      'cidade': valor('cidadecliente'),
      'uf': valor('ufcliente').toUpperCase(),
      'observacao': '',
    };
    final incompleto =
        endereco['cep']!.length != 8 ||
        [
          'endereco',
          'numero',
          'bairro',
          'cidade',
          'uf',
        ].any((campo) => endereco[campo]!.isEmpty) ||
        endereco['uf']!.length != 2;
    if (incompleto) {
      if (mounted && avisarEnderecoIncompleto) {
        AppSnackBar.aviso(
          context,
          'Para receber o pedido, complete seu endereço em Perfil/Dados pessoais.',
        );
      }
      return null;
    }
    return endereco;
  }

  Future<Map<String, dynamic>> _cartoesParaCheckout() async {
    Map<String, dynamic> central = {};
    Map<String, dynamic> local = {};
    try { central = await apiService.listarCartoesGlobais(widget.loja.id); } catch (_) {}
    try { local = await apiService.listarCartoesMercadoPagoTeste(widget.loja.id); } catch (_) {}
    final temCentral = (central['cards'] as List? ?? []).isNotEmpty;
    final temLocal = (local['cards'] as List? ?? []).isNotEmpty;
    var escolherCentral = temCentral || !temLocal;
    if (temCentral && temLocal && mounted) {
      final escolha = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
        title: const Text('Meus cartões'),
        content: const Text('Você tem cartões salvos no Clubbar e nesta loja. Qual deseja usar?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cartões desta loja')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Cartões Clubbar')),
        ],
      ));
      if (escolha == null) return {'cancelado': true};
      escolherCentral = escolha;
    }
    return {'central': central, 'selecionado': escolherCentral ? central : local, 'global': escolherCentral};
  }

  Map<String, String>? _dadosParaSalvarCartao(Map<String, dynamic>? resultado) {
    final dados = resultado?['dados_cartao'];
    if (dados is! Map) return null;
    final email = dados['email']?.toString().trim() ?? '';
    final cpf = CpfUtils.somenteNumeros(dados['cpf']?.toString() ?? '');
    if (email.isEmpty || cpf.length != 11) return null;
    return {'email': email, 'cpf': cpf};
  }

  Future<Map<String, dynamic>> _enviarCartaoMercadoPago(
    Map<String, dynamic> dados, {
    required int clienteId,
    required String metodo,
    required double? valorConfirmado,
    required Map<String, String>? entrega,
    bool usarCartaoGlobal = false,
    bool usarCartaoSalvo = false,
  }) async {
    final dadosPagador = dados['payer'];
    final payer = dadosPagador is Map ? dadosPagador : null;
    final identification = payer?['identification'];
    final documento = identification is Map
        ? identification['number']?.toString()
        : null;
    final parcelas = int.tryParse('${dados['installments']}');
    final reservaId = widget.reservaIngressoId;
    if (reservaId != null) {
      return apiService.criarCheckoutReservaMercadoPago(
        reservaId: reservaId,
        clienteId: clienteId,
        metodo: metodo,
        valorTotalConfirmado: valorConfirmado,
        cardToken: dados['token']?.toString(),
        paymentMethodId: dados['payment_method_id']?.toString(),
        issuerId: dados['issuer_id']?.toString(),
        installments: parcelas ?? 1,
        payerEmail: payer?['email']?.toString(),
        payerDocument: documento,
        deviceId: dados['device_id']?.toString(),
        usarCartaoGlobal: usarCartaoGlobal,
        usarCartaoSalvo: usarCartaoSalvo,
        cartaoSalvoId: dados['cartao_salvo_id']?.toString(),
      );
    }
    return apiService.pagarMercadoPago(
      clienteId: clienteId,
      organizacaoId: widget.loja.organizacaoId,
      lojaId: widget.loja.id,
      metodo: metodo,
      percentualTaxaIngresso: percentualTaxaIngresso,
      percentualTaxaProduto: percentualTaxaProduto,
      usarCashback: usarCashback,
      valorCashback: usarCashback ? cashbackUtilizavel : null,
      entrega: entrega,
      cardToken: dados['token']?.toString(),
      paymentMethodId: dados['payment_method_id']?.toString(),
      issuerId: dados['issuer_id']?.toString(),
      installments: parcelas,
      payerEmail: payer?['email']?.toString(),
      payerDocument: documento,
      deviceId: dados['device_id']?.toString(),
      usarCartaoGlobal: usarCartaoGlobal,
      usarCartaoSalvo: usarCartaoSalvo,
      cartaoSalvoId: dados['cartao_salvo_id']?.toString(),
    );
  }

  Future<void> _pagarPrimeiroCartaoMercadoPago({
    required int clienteId,
    required String metodo,
    required double? valorConfirmado,
    required Map<String, String>? entrega,
    required Map<String, dynamic> perfil,
    required Widget Function(
      String cpfInicial,
      Future<bool> Function(Map<String, dynamic>) confirmar,
    ) criarFormulario,
  }) async {
    if (!mounted || _reservaExpirada || _orientarCpfNoPagamento(perfil)) return;
    if (perfil.isEmpty) {
      throw Exception('Não foi possível carregar seu cadastro. Tente novamente.');
    }
    final cpfInicial = CpfUtils.somenteNumeros(perfil['nrcpfcliente']?.toString());

    Map<String, dynamic>? confirmacao;
    (Object, StackTrace)? falha;
    var enviado = false;

    Future<bool> confirmar(Map<String, dynamic> dados) async {
      if (enviado || _reservaExpirada) return false;
      enviado = true;
      try {
        final resposta = await _enviarCartaoMercadoPago(
          dados,
          clienteId: clienteId,
          metodo: metodo,
          valorConfirmado: valorConfirmado,
          entrega: entrega,
        ).timeout(const Duration(seconds: 45));
        confirmacao = await _consultarCompraMercadoPago(resposta, clienteId);
        return true;
      } catch (erro, stack) {
        falha = (erro, stack);
        return false;
      }
    }

    final resultado = await Navigator.of(context, rootNavigator: true)
        .push<Map<String, dynamic>>(
          MaterialPageRoute(
            builder: (_) => criarFormulario(cpfInicial, confirmar),
          ),
        );
    if (falha case (final erro, final stack)) {
      Error.throwWithStackTrace(erro, stack);
    }
    final compraConfirmada = confirmacao;
    if (compraConfirmada == null || !mounted) return;
    final token = resultado?['token_para_salvar'] as String?;
    final dadosCartao = _dadosParaSalvarCartao(resultado);
    if (token != null && dadosCartao != null) {
      try {
        if (await authStorage.obterClienteId() == clienteId && mounted) {
          await apiService
              .salvarCartaoGlobal(widget.loja.id, token, dadosCartao: dadosCartao)
              .timeout(const Duration(seconds: 10));
        }
      } catch (_) {
        // A compra confirmada deve seguir mesmo se o cartão não for salvo.
      }
    }
    if (!mounted) return;
    _abrirTelaPagamentoSucesso(compraConfirmada);
  }

  Future<void> _abrirCheckoutMercadoPago({
    required String metodo,
    required int clienteId,
    Map<String, String>? entrega,
  }) async {
    final valorConfirmado = widget.reservaIngressoId != null
        ? (_cotacaoIngresso?['total'] as num?)?.toDouble()
        : null;
    if (widget.reservaIngressoId != null && valorConfirmado == null) {
      throw Exception('Não foi possível confirmar o resumo da compra. Tente novamente.');
    }
    final valorCheckout = valorConfirmado ?? totalPagar;
    if (metodo.toUpperCase() == 'CREDIT_CARD' && kIsWeb) {
      final publicKey = _mercadoPagoPublicKey;
      if (publicKey == null || publicKey.isEmpty) {
        throw Exception(
          'A chave pública do Mercado Pago não está configurada.',
        );
      }
      Map<String, dynamic> perfil = {};
      try {
        perfil = await apiService.buscarMeuPerfil();
      } catch (_) {
        // O cliente ainda pode preencher os dados manualmente.
      }
      String? clienteMercadoPagoTeste;
      String? chaveLojaTeste;
      bool salvarNovoCartao = false;
      bool usarCartaoGlobal = false;
      List<String> cartoesTeste = [];
      List<Map<String, String>> detalhesCartoesTeste = [];
      {
        try {
          final fontes = await _cartoesParaCheckout();
          if (fontes['cancelado'] == true) return;
          final cadastro = fontes['selecionado'] as Map<String, dynamic>;
          final central = fontes['central'] as Map<String, dynamic>;
          final detalhes = (cadastro['cards'] as List? ?? [])
              .whereType<Map>()
              .map((card) => {
                    'id': card['id']?.toString() ?? '',
                    'final': card['final']?.toString() ?? '',
                    'bandeira': card['bandeira']?.toString() ?? '',
                    if (card['issuer_id'] != null)
                      'issuer_id': card['issuer_id'].toString(),
                  })
              .where((card) => card['id']!.isNotEmpty && card['bandeira']!.isNotEmpty)
              .toList();
          if (cadastro['customer_id'] != null && detalhes.isNotEmpty && mounted) {
            final escolha = await showDialog<EscolhaCartaoSalvo>(
              context: context,
              builder: (_) => CartaoSalvoDialog(cartoes: detalhes),
            );
            if (escolha == null || !mounted) return;
            final cartao = escolha.cartao;
            if (cartao != null) {
              final chave = cadastro['public_key']?.toString();
              if (chave == null || chave.isEmpty) {
                throw Exception('Chave da loja indisponível.');
              }
              clienteMercadoPagoTeste = cadastro['customer_id'].toString();
              cartoesTeste = [cartao['id']!];
              detalhesCartoesTeste = [cartao];
              chaveLojaTeste = chave;
              usarCartaoGlobal = fontes['global'] == true;
            }
          }
          final chaveCentral = central['public_key']?.toString();
          if (clienteMercadoPagoTeste == null && chaveCentral != null && chaveCentral.isNotEmpty && mounted) {
            salvarNovoCartao = true;
            chaveLojaTeste = chaveCentral;
          }
        } catch (_) {
          // A opção de teste pode não estar habilitada para este cliente e loja.
        }
      }
      if (!mounted) return;
      if (clienteMercadoPagoTeste == null && !salvarNovoCartao) {
        throw Exception('Não foi possível preparar o armazenamento seguro do cartão. Tente novamente.');
      }
      Widget formulario(
        String cpfInicial,
        Future<bool> Function(Map<String, dynamic>)? confirmar,
      ) =>
          MercadoPagoBrickScreen(
            publicKey: chaveLojaTeste ?? publicKey,
            amount: valorCheckout,
            payerEmail: perfil['emailcliente']?.toString() ?? '',
            payerDocument: cpfInicial,
            permiteParcelamento: false,
            tempoReserva: _tempoReservaParaCheckout,
            nomeLoja: widget.loja.nome,
            customerId: clienteMercadoPagoTeste,
            cardIds: cartoesTeste,
            cardDetails: detalhesCartoesTeste,
            confirmarPrimeiroPagamento: confirmar,
          );
      if (salvarNovoCartao) {
        await _pagarPrimeiroCartaoMercadoPago(
          clienteId: clienteId,
          metodo: metodo,
          valorConfirmado: valorConfirmado,
          entrega: entrega,
          perfil: perfil,
          criarFormulario: formulario,
        );
        return;
      }
      final dados = await Navigator.of(
        context,
        rootNavigator: true,
      ).push<Map<String, dynamic>>(
        MaterialPageRoute(builder: (_) => formulario('', null)),
      );
      if (dados == null) return;
      final resposta = await _enviarCartaoMercadoPago(
        dados,
        clienteId: clienteId,
        metodo: metodo,
        valorConfirmado: valorConfirmado,
        entrega: entrega,
        usarCartaoGlobal: usarCartaoGlobal,
        usarCartaoSalvo: !usarCartaoGlobal,
      );
      await _confirmarMercadoPago(resposta, clienteId);
      return;
    }
    if (metodo.toUpperCase() == 'CREDIT_CARD' && !kIsWeb) {
      final publicKey = _mercadoPagoPublicKey;
      if (publicKey == null || publicKey.isEmpty) {
        throw Exception(
          'A chave pública do Mercado Pago não está configurada.',
        );
      }
      final perfil = await apiService.buscarMeuPerfil();
      if (!mounted) return;
      String? chaveVendedor;
      String? chaveCentral;
      bool cartaoGlobal = false;
      List<Map<String, String>> cartoes = [];
      {
        try {
          final fontes = await _cartoesParaCheckout();
          if (fontes['cancelado'] == true) return;
          final cadastro = fontes['selecionado'] as Map<String, dynamic>;
          chaveCentral = (fontes['central'] as Map<String, dynamic>)['public_key']?.toString();
          cartaoGlobal = fontes['global'] == true;
          chaveVendedor = cadastro['public_key']?.toString();
          cartoes = (cadastro['cards'] as List? ?? []).whereType<Map>().map((card) => {
            'id': card['id']?.toString() ?? '', 'final': card['final']?.toString() ?? '',
            'bandeira': card['bandeira']?.toString() ?? '',
            if (card['issuer_id'] != null)
              'issuer_id': card['issuer_id'].toString(),
          }).where((card) => card['id']!.isNotEmpty && card['bandeira']!.isNotEmpty).toList();
        } catch (_) { /* O pagamento normal continua disponível. */ }
      }
      if (!mounted) return;
      Map<String, String>? cartaoSalvo;
      if (cartoes.isNotEmpty && chaveVendedor?.isNotEmpty == true) {
        final escolha = await showDialog<EscolhaCartaoSalvo>(
          context: context,
          builder: (_) => CartaoSalvoDialog(cartoes: cartoes),
        );
        if (escolha == null || !mounted) return;
        cartaoSalvo = escolha.cartao;
      }
      final emailPagamento = perfil['emailcliente']?.toString();
      final cartaoSelecionado = cartaoSalvo;
      if (cartaoSelecionado == null) {
        if (chaveCentral == null || chaveCentral.isEmpty) {
          throw Exception('Não foi possível preparar o armazenamento seguro do cartão. Tente novamente.');
        }
        await _pagarPrimeiroCartaoMercadoPago(
          clienteId: clienteId,
          metodo: metodo,
          valorConfirmado: valorConfirmado,
          entrega: entrega,
          perfil: perfil,
          criarFormulario: (cpfInicial, confirmar) => MercadoPagoPrimeiroCartaoScreen(
            publicKey: chaveCentral!,
            email: emailPagamento ?? '',
            documento: cpfInicial,
            tempoReserva: _tempoReservaParaCheckout,
            nomeLoja: widget.loja.nome,
            confirmarPrimeiroPagamento: confirmar,
          ),
        );
        return;
      }
      final tokenizado = await Navigator.of(context, rootNavigator: true)
          .push<MercadoPagoCardData>(MaterialPageRoute(
        builder: (_) => MercadoPagoCartaoSalvoScreen(
          publicKey: chaveVendedor!,
          cards: [cartaoSelecionado],
        ),
      ));
      if (tokenizado == null) return;
      final clienteToken = await authStorage.obterClienteId();
      if (clienteToken == null || clienteToken == 0) {
        throw Exception('Cliente não identificado');
      }
      final respostaTransparente = widget.reservaIngressoId != null
          ? await apiService.criarCheckoutReservaMercadoPago(
              reservaId: widget.reservaIngressoId!,
              clienteId: clienteToken,
              metodo: metodo,
              valorTotalConfirmado: valorConfirmado,
              cardToken: tokenizado.token,
              paymentMethodId: tokenizado.paymentMethodId,
              issuerId: tokenizado.issuerId,
              installments: tokenizado.installments,
              payerEmail: emailPagamento,
              payerDocument: tokenizado.payerDocument,
              usarCartaoGlobal: cartaoGlobal,
              usarCartaoSalvo: !cartaoGlobal,
              cartaoSalvoId: tokenizado.cartaoSalvoId,
            )
          : await apiService.pagarMercadoPago(
              clienteId: clienteToken,
              organizacaoId: widget.loja.organizacaoId,
              lojaId: widget.loja.id,
              metodo: metodo,
              percentualTaxaIngresso: percentualTaxaIngresso,
              percentualTaxaProduto: percentualTaxaProduto,
              usarCashback: usarCashback,
              valorCashback: usarCashback ? cashbackUtilizavel : null,
              entrega: entrega,
              cardToken: tokenizado.token,
              payerEmail: emailPagamento,
              payerDocument: tokenizado.payerDocument,
              paymentMethodId: tokenizado.paymentMethodId,
              issuerId: tokenizado.issuerId,
              installments: tokenizado.installments,
              usarCartaoSalvo: !cartaoGlobal,
              usarCartaoGlobal: cartaoGlobal,
              cartaoSalvoId: tokenizado.cartaoSalvoId,
            );
      await _confirmarMercadoPago(respostaTransparente, clienteToken);
      return;
    }
    final resposta = widget.reservaIngressoId != null
        ? await apiService.criarCheckoutReservaMercadoPago(
            reservaId: widget.reservaIngressoId!,
            clienteId: clienteId,
            metodo: metodo,
            valorTotalConfirmado: valorConfirmado,
          )
        : await apiService.pagarMercadoPago(
            clienteId: clienteId,
            organizacaoId: widget.loja.organizacaoId,
            lojaId: widget.loja.id,
            metodo: metodo,
            percentualTaxaIngresso: percentualTaxaIngresso,
            percentualTaxaProduto: percentualTaxaProduto,
            usarCashback: usarCashback,
            valorCashback: usarCashback ? cashbackUtilizavel : null,
            entrega: entrega,
          );
    _sincronizarPrazoReserva(resposta);
    final codigoPix = resposta['pix_copia_cola']?.toString().trim() ?? '';
    if (metodo.toUpperCase() == 'PIX' && codigoPix.isNotEmpty) {
      if (!mounted) return;
      if (widget.reservaIngressoId != null) _timerReserva?.cancel();
      final reservaEncerrada = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => PixPagamentoScreen(
            loja: widget.loja,
            pagamento: resposta,
            mercadoPago: true,
            reservaIngressoId: widget.reservaIngressoId,
            clienteId: clienteId,
          ),
        ),
      );
      if (mounted &&
          widget.reservaIngressoId != null &&
          reservaEncerrada == true) {
        _reservaExpirada = true;
        Navigator.pop(context, false);
        return;
      }
      if (mounted && widget.reservaIngressoId != null && !_reservaExpirada) {
        _atualizarTempoReserva();
        if (_tempoReservaRestante > Duration.zero) {
          _timerReserva = Timer.periodic(
            const Duration(seconds: 1),
            (_) => _atualizarTempoReserva(),
          );
        }
      }
      return;
    }
    final checkoutUrl = resposta['checkout_url']?.toString() ?? '';
    if (checkoutUrl.isEmpty) {
      throw Exception('Checkout Mercado Pago não retornado.');
    }
    if (!mounted) return;
    if (kIsWeb) {
      await launchUrl(Uri.parse(checkoutUrl), webOnlyWindowName: '_self');
      return;
    }
    final resultado = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<bool>(
      MaterialPageRoute(
        builder: (_) => AsaasCheckoutScreen(
          url: checkoutUrl,
          tempoReserva: _tempoReservaParaCheckout,
          nomeLoja: widget.loja.nome,
        ),
      ),
    );
    if (resultado != true || !mounted) {
      if (mounted) {
        AppSnackBar.aviso(context, _mensagemPagamentoNaoConcluido);
      }
      return;
    }
    Map<String, dynamic>? confirmacao;
    for (var tentativa = 0; tentativa < 6; tentativa++) {
      confirmacao = widget.reservaIngressoId != null
          ? await apiService.consultarReserva(
              reservaId: widget.reservaIngressoId!,
              clienteId: clienteId,
            )
          : await apiService.consultarCheckoutMercadoPago(
              preferenceId: resposta['pagamento_id'].toString(),
            );
      if ((confirmacao['status_pagamento'] ?? '').toString().toUpperCase() ==
          'ESTORNADO') {
        if (mounted) await _encerrarReservaComAviso(PrazoExpiradoTipo.estorno);
        return;
      }
      if ((confirmacao['status'] ?? '').toString().toUpperCase() == 'PAGO' ||
          (confirmacao['status_pagamento'] ?? '').toString().toUpperCase() ==
              'PAGO') {
        break;
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    final confirmado =
        (confirmacao?['status'] ?? '').toString().toUpperCase() == 'PAGO' ||
        (confirmacao?['status_pagamento'] ?? '').toString().toUpperCase() ==
            'PAGO';
    if (!confirmado) {
      if (mounted) AppSnackBar.aviso(context, _mensagemPagamentoNaoConfirmado);
      return;
    }
    if (!mounted) return;
    _abrirTelaPagamentoSucesso(confirmacao);
  }

  void _abrirTelaPagamentoSucesso(Map<String, dynamic>? confirmacao) {
    CartBadgeNotifier.limpar();
    CarteiraBadgeNotifier.atualizar();
    PagamentoSucessoScreen.abrir(
      context,
      tela: PagamentoSucessoScreen(
        sucesso: true,
        cashbackGerado: double.tryParse('${confirmacao?['cashback_gerado'] ?? 0}') ?? 0,
        lojaDestino: widget.loja,
        ingresso: widget.reservaIngressoId != null,
      ),
    );
  }

  Future<void> _carregarGooglePayCielo() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android ||
        !AppConfig.googlePayCieloSandbox || !compraDeProdutos) {
      return;
    }
    try {
      final dados = await apiService.googlePayCieloDisponibilidade(widget.loja.id);
      if (!mounted) return;
      setState(() {
        _cieloSandboxMerchant = dados['disponivel'] == true
            ? dados['merchant_id'] as String?
            : null;
        _cieloSandboxPedido = dados['pedido_pendente'] as String?;
      });
    } catch (_) {
      // A disponibilidade do piloto não interfere nos meios usuais.
    }
  }

  Future<void> _processarGooglePayCielo({String? token, int? centavos}) async {
    if (!mounted || carregandoPagamento) return;
    if (token != null && (usarCashback || entregaSelecionada ||
        centavos != (totalPagar * 100).round())) {
      AppSnackBar.aviso(context, 'Confira novamente o total da compra.');
      return;
    }
    final pedido = _cieloSandboxPedido;
    if (pedido == null && (token == null || centavos == null)) return;
    setState(() => _metodoPagamentoProcessando = 'GOOGLE_PAY_CIELO');
    try {
      final resultado = pedido != null
          ? await apiService.googlePayCieloStatus(pedido)
          : await apiService.pagarGooglePayCielo(
              lojaId: widget.loja.id, valorCentavos: centavos!, token: token!,
            );
      if (!mounted) return;
      final status = resultado['status'];
      setState(() => _cieloSandboxPedido = status == 'PENDENTE'
          ? resultado['pedido']?.toString() : null);
      if (status == 'PAGO' && resultado['venda_id'] != null &&
          resultado['split_confirmado'] == true) {
        _abrirTelaPagamentoSucesso(resultado);
      } else if (status == 'RECUSADO') {
        AppSnackBar.aviso(context, 'Pagamento de homologação recusado pela Cielo.');
      } else {
        AppSnackBar.aviso(context, 'Aguardando confirmação da Cielo em homologação.');
      }
    } catch (erro) {
      await _carregarGooglePayCielo();
      if (mounted) AppSnackBar.erro(context, apiService.mensagemErroAmigavel(erro));
    } finally {
      if (mounted) setState(() => _metodoPagamentoProcessando = null);
    }
  }

  Widget _botaoGooglePayCielo(String merchantId) {
    if (_cieloSandboxPedido != null) {
      return OutlinedButton(
        onPressed: carregandoPagamento ? null : () => _processarGooglePayCielo(),
        child: const Text('Consultar Google Pay de homologação'),
      );
    }
    final centavos = (totalPagar * 100).round();
    return IgnorePointer(
      ignoring: carregandoPagamento,
      child: GooglePayCieloButton(
        key: ValueKey((merchantId, centavos)),
        merchantId: merchantId,
        valorCentavos: centavos,
        onToken: (token) => _processarGooglePayCielo(token: token, centavos: centavos),
        onError: () => AppSnackBar.aviso(context, 'A Carteira do Google não concluiu o teste.'),
      ),
    );
  }

  Future<void> _confirmarMercadoPago(
    Map<String, dynamic> resposta,
    int clienteId,
  ) async {
    final confirmacao = await _consultarCompraMercadoPago(resposta, clienteId);
    if (mounted) {
      _abrirTelaPagamentoSucesso(confirmacao);
    }
  }

  Future<Map<String, dynamic>> _consultarCompraMercadoPago(
    Map<String, dynamic> resposta,
    int clienteId,
  ) async {
    final statusInicial = (resposta['status'] ?? '').toString().toUpperCase();
    if (statusInicial == 'REJECTED' || statusInicial == 'CANCELLED') {
      throw Exception(
        'O pagamento não foi aprovado. Confira os dados do cartão ou escolha outra forma de pagamento.',
      );
    }
    for (var tentativa = 0; tentativa < 6; tentativa++) {
      final confirmacao = widget.reservaIngressoId != null
          ? await apiService.consultarReserva(
              reservaId: widget.reservaIngressoId!,
              clienteId: clienteId,
            )
          : await apiService.consultarCheckoutMercadoPago(
              preferenceId: resposta['pagamento_id'].toString(),
            );
      if ((confirmacao['status_pagamento'] ?? confirmacao['status'] ?? '')
              .toString()
              .toUpperCase() ==
          'PAGO') {
        return confirmacao;
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    throw Exception(_mensagemPagamentoNaoConfirmado);
  }

  Future<void> abrirPix() async {
    if (_reservaExpirada) return;
    if (totalPagar <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('O valor do pagamento deve ser maior que zero.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    setState(() => _metodoPagamentoProcessando = 'PIX');
    try {
      final perfil = await apiService.buscarMeuPerfil();
      if (!mounted || _orientarCpfNoPagamento(perfil)) return;
      if (!_temCpfValido(perfil)) {
        final cpfSalvo = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => PixCpfScreen(loja: widget.loja, apiService: apiService),
          ),
        );
        if (cpfSalvo != true || !mounted || _reservaExpirada) return;
        _atualizarPerfilPagamento();
      }
      // A escolha do parceiro pode ter acabado de ser alterada. Atualizamos
      // antes de criar a cobrança para nunca abrir o checkout anterior por
      // causa da consulta assíncrona iniciada no carregamento da tela.
      await _carregarProvedorPagamento(obrigatorio: true);
      await _validarProvedorDoResumo();
      final clienteId = await authStorage.obterClienteId();
      if (clienteId == null || clienteId == 0) {
        throw Exception('Cliente não identificado');
      }
      final entrega = entregaSelecionada
          ? await _enderecoEntregaDoPerfil()
          : null;
      if (entregaSelecionada && entrega == null) return;
      if (_usaStripe && (!_stripePix || !compraDeProdutos)) {
        throw Exception('Pix indisponível para esta compra.');
      }
      if (_usaMercadoPago || _usaStripe) {
        await _abrirCheckoutMercadoPago(
          metodo: 'PIX',
          clienteId: clienteId,
          entrega: entrega,
        );
        return;
      }
      final pagamento = widget.reservaIngressoId != null
          ? await apiService.criarPixReserva(
              reservaId: widget.reservaIngressoId!,
              clienteId: clienteId,
            )
          : await apiService.criarPixAsaas(
              clienteId: clienteId,
              organizacaoId: widget.loja.organizacaoId,
              lojaId: widget.loja.id,
              percentualTaxaIngresso: percentualTaxaIngresso,
              percentualTaxaProduto: percentualTaxaProduto,
              usarCashback: usarCashback,
              valorCashback: usarCashback ? cashbackUtilizavel : null,
              entrega: entrega,
            );
      if (!mounted) return;
      if (widget.reservaIngressoId != null) _timerReserva?.cancel();
      final resultadoPix = await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PixPagamentoScreen(
            loja: widget.loja,
            pagamento: pagamento,
            reservaIngressoId: widget.reservaIngressoId,
            clienteId: clienteId,
          ),
        ),
      );
      if (mounted &&
          (resultadoPix == false ||
              (widget.reservaIngressoId != null && resultadoPix == true))) {
        if (resultadoPix == true) _reservaExpirada = true;
        Navigator.pop(context, resultadoPix == true ? false : null);
      } else if (mounted &&
          widget.reservaIngressoId != null &&
          !_reservaExpirada) {
        _atualizarTempoReserva();
        if (_tempoReservaRestante > Duration.zero) {
          _timerReserva = Timer.periodic(
            const Duration(seconds: 1),
            (_) => _atualizarTempoReserva(),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      await _mostrarErroPix(e);
    } finally {
      if (mounted) setState(() => _metodoPagamentoProcessando = null);
    }
  }

  Future<void> _abrirStripeApplePayPiloto() async {
    if (carregandoPagamento || !_mostrarStripeApplePayPiloto) return;
    setState(() => _metodoPagamentoProcessando = 'STRIPE_APPLE_PAY_PILOTO');
    try {
      final url = await apiService.iniciarApplePayStripePiloto(
        lojaId: widget.loja.id,
      );
      if (!mounted) return;
      if (!await launchUrl(url, webOnlyWindowName: '_self')) {
        throw Exception('Não foi possível abrir o teste do Apple Pay via Stripe.');
      }
    } catch (erro) {
      if (mounted) AppSnackBar.erro(context, apiService.mensagemErroAmigavel(erro));
    } finally {
      if (mounted) setState(() => _metodoPagamentoProcessando = null);
    }
  }

  Future<void> _abrirStripeApplePay() async {
    if (carregandoPagamento || !_mostrarStripeApplePay) return;
    setState(() => _metodoPagamentoProcessando = 'STRIPE_APPLE_PAY');
    try {
      final checkout = await _prepararStripeApplePay(embutido: false);
      if (!mounted || checkout == null) return;
      final url = checkout.url;
      if (!await launchUrl(
        kIsWeb
            ? url.replace(queryParameters: {...url.queryParameters, 'retorno': 'web'})
            : url,
        mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.inAppBrowserView,
        webOnlyWindowName: '_self',
      )) {
        throw Exception('Não foi possível abrir o Apple Pay.');
      }
    } catch (erro) {
      if (mounted) AppSnackBar.erro(context, apiService.mensagemErroAmigavel(erro));
    } finally {
      if (mounted) setState(() => _metodoPagamentoProcessando = null);
    }
  }

  Future<({Uri url, String? referencia})?> _prepararStripeApplePay({
    required bool embutido,
  }) async {
    final pedidoEntrega = entregaSelecionada;
    final valor = totalPagar;
    final cashback = cashbackAplicado;
    final clienteId = await authStorage.obterClienteId();
    if (!mounted) return null;
    if (clienteId == null || clienteId == 0) {
      throw Exception('Cliente não identificado.');
    }
    final entrega = pedidoEntrega
        ? await _enderecoEntregaDoPerfil(avisarEnderecoIncompleto: !embutido)
        : null;
    if (!mounted || (pedidoEntrega && entrega == null)) return null;
    return apiService.iniciarApplePayStripe(
      lojaId: widget.loja.id,
      clienteId: clienteId,
      valor: valor,
      valorCashback: cashback,
      entrega: entrega,
      embutido: embutido,
    );
  }

  Widget _botaoStripeApplePay() {
    final direto = kIsWeb && widget.loja.id == 2;
    final aoTocar = carregandoPagamento ? null : _abrirStripeApplePay;
    final alternativo = direto
        ? TextButton(
            onPressed: carregandoPagamento
                ? null
                : () => setState(() => _tentativaApplePayDireto++),
            child: const Text('Tentar Apple Pay novamente'),
          )
        : botaoApplePayStripe(
            onPressed: aoTocar,
            alternativo: _botaoApplePayPadrao(onPressed: aoTocar),
          );
    if (!direto && (!kIsWeb || !_stripeApplePayEmbutido)) return alternativo;
    const metodo = 'STRIPE_APPLE_PAY_EMBUTIDO';
    return StripeApplePayEmbutido(
      key: ValueKey((widget.loja.id, totalPagar, cashbackAplicado,
          entregaSelecionada, entregaSelecionada ? _perfilEntrega : null,
          _tentativaApplePayDireto)),
      direto: direto,
      preparar: () => _prepararStripeApplePay(embutido: true),
      preparando: botaoApplePayStripe(
        rotulo: 'Preparando Apple Pay',
        alternativo: _botaoApplePayPadrao(),
      ),
      alternativo: alternativo,
      bloqueado: carregandoPagamento && _metodoPagamentoProcessando != metodo,
      aoProcessar: (processando) {
        if (!mounted) return;
        if (processando && _metodoPagamentoProcessando == null) {
          setState(() => _metodoPagamentoProcessando = metodo);
        } else if (!processando && _metodoPagamentoProcessando == metodo) {
          setState(() => _metodoPagamentoProcessando = null);
        }
      },
    );
  }

  Future<void> _abrirApplePay() async {
    if (_reservaExpirada || totalPagar <= 0) return;
    setState(() => _metodoPagamentoProcessando = 'APPLE_PAY');
    try {
      await _carregarProvedorPagamento(obrigatorio: true);
      await _validarProvedorDoResumo();
      if (!_usaMercadoPago) throw Exception('Apple Pay indisponível para este estabelecimento.');
      final clienteId = await authStorage.obterClienteId();
      if (clienteId == null || clienteId == 0) throw Exception('Cliente não identificado.');
      final publicKey = _mercadoPagoPublicKey;
      if (publicKey == null || publicKey.isEmpty) throw Exception('Chave do Mercado Pago indisponível.');
      final perfil = await apiService.buscarMeuPerfil();
      if (!mounted || _orientarCpfNoPagamento(perfil)) return;
      if (!_temCpfValido(perfil)) {
        await _solicitarCpfParaPagamento('Apple Pay');
        return;
      }
      final entrega = entregaSelecionada ? await _enderecoEntregaDoPerfil() : null;
      if (entregaSelecionada && entrega == null) return;
      final valorConfirmado = widget.reservaIngressoId != null
          ? (_cotacaoIngresso?['total'] as num?)?.toDouble()
          : null;
      if (widget.reservaIngressoId != null && valorConfirmado == null) {
        throw Exception('Não foi possível confirmar o resumo da compra.');
      }
      final valor = valorConfirmado ?? totalPagar;
      if (!_podeUsarApplePay(valor)) {
        throw Exception('Apple Pay indisponível para esta compra.');
      }
      Map<String, dynamic>? resposta;
      if (!mounted) return;
      final aprovado = await Navigator.of(context, rootNavigator: true).push<bool>(
        MaterialPageRoute(
          builder: (_) => ApplePayCheckoutScreen(
            publicKey: publicKey,
            amount: valor,
            merchantId: AppConfig.applePayMerchantId,
            certificateId: AppConfig.applePayCertificateId,
            domainName: kIsWeb ? Uri.base.host : '',
            onToken: (token, metodo, deviceId) async {
              resposta = await _enviarApplePay(
                clienteId: clienteId, perfil: perfil, valor: valor,
                entrega: entrega, token: token, metodo: metodo, deviceId: deviceId,
              );
              return (resposta?['status'] ?? '').toString().toUpperCase() == 'APPROVED';
            },
          ),
        ),
      );
      if (aprovado == true && resposta != null && mounted) {
        await _confirmarMercadoPago(resposta!, clienteId);
      }
    } catch (e) {
      if (mounted) AppSnackBar.erro(context, apiService.mensagemErroAmigavel(e));
    } finally {
      if (mounted) setState(() => _metodoPagamentoProcessando = null);
    }
  }

  double get _valorApplePay =>
      (_cotacaoIngresso?['total'] as num?)?.toDouble() ?? totalPagar;

  Future<Map<String, dynamic>> _consultarPerfilPagamento() async {
    try {
      return await apiService.buscarMeuPerfil();
    } catch (_) {
      return {};
    }
  }

  void _atualizarPerfilPagamento() {
    if (!mounted) return;
    _cpfNoPagamentoCtrl.clear();
    final perfil = _consultarPerfilPagamento();
    setState(() {
      _perfilPagamento = perfil;
    });
  }

  bool _faltaCpfNoCadastro(Map<String, dynamic> perfil) =>
      perfil.isNotEmpty &&
      (perfil['nrcpfcliente']?.toString().trim().isEmpty ?? true);

  bool _orientarCpfNoPagamento(Map<String, dynamic> perfil) {
    if (!_faltaCpfNoCadastro(perfil)) return false;

    final campo = _campoCpfNoPagamento.currentContext;
    if (campo == null) {
      setState(() => _perfilPagamento = Future.value(perfil));
    } else {
      _campoCpfNoPagamento.currentState?.validate();
      unawaited(
        Scrollable.ensureVisible(
          campo,
          duration: const Duration(milliseconds: 200),
          alignment: 0.5,
        ),
      );
    }
    AppSnackBar.aviso(context, 'Informe um CPF válido para prosseguir');
    return true;
  }

  Future<void> _prosseguirComCpf(
    Future<void> Function() acao, {
    bool cpfOpcional = false,
  }) async {
    if (carregandoPagamento) return;
    final perfil = await _perfilPagamento;
    if (!mounted || carregandoPagamento) return;
    if (!cpfOpcional || _cpfNoPagamentoCtrl.text.isNotEmpty) {
      final preparacao = _prepararCpfNoPagamento(perfil);
      if (preparacao == null || !await preparacao) return;
    }
    if (mounted && !carregandoPagamento) await acao();
  }

  Future<bool>? _prepararCpfNoPagamento(Map<String, dynamic> perfil) {
    if (!mounted || carregandoPagamento) return null;
    if (!_faltaCpfNoCadastro(perfil)) return Future.value(true);
    final cpf = CpfUtils.somenteNumeros(_cpfNoPagamentoCtrl.text);
    if (!CpfUtils.validar(cpf)) {
      _orientarCpfNoPagamento(perfil);
      return null;
    }
    return _salvarCpfNoPagamento(perfil, cpf);
  }

  Future<bool> _salvarCpfNoPagamento(
    Map<String, dynamic> perfil,
    String cpf,
  ) async {
    FocusScope.of(context).unfocus();
    setState(() => _salvandoCpfNoPagamento = true);
    try {
      final cpfSalvo = await apiService.preencherCpfDoCadastro(cpf);
      if (!mounted) return false;
      setState(() {
        _perfilPagamento = Future.value({...perfil, 'nrcpfcliente': cpfSalvo});
      });
      return true;
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(context, apiService.mensagemErroAmigavel(erro));
      }
      return false;
    } finally {
      if (mounted) setState(() => _salvandoCpfNoPagamento = false);
    }
  }

  Widget _formularioCpfNoPagamento() => FutureBuilder<Map<String, dynamic>>(
    future: _perfilPagamento,
    builder: (context, snapshot) {
      final perfil = snapshot.data;
      if (snapshot.connectionState != ConnectionState.done ||
          perfil == null ||
          !_faltaCpfNoCadastro(perfil)) {
        return const SizedBox.shrink();
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          const Text('Informe o CPF e escolha como pagar'),
          const SizedBox(height: 8),
          TextFormField(
            key: _campoCpfNoPagamento,
            controller: _cpfNoPagamentoCtrl,
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            enabled: !carregandoPagamento,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(11),
            ],
            decoration: const InputDecoration(
              labelText: 'CPF',
              border: OutlineInputBorder(),
            ),
            validator: (cpf) =>
                CpfUtils.validar(cpf) ? null : 'Informe um CPF válido',
          ),
        ],
      );
    },
  );

  Future<Map<String, dynamic>> _enviarApplePay({
    required int clienteId,
    required Map<String, dynamic> perfil,
    required double valor,
    required Map<String, String>? entrega,
    required String token,
    required String metodo,
    required String? deviceId,
  }) {
    final email = perfil['emailcliente']?.toString();
    final cpf = perfil['nrcpfcliente']?.toString();
    final reservaId = widget.reservaIngressoId;
    if (reservaId != null) {
      return apiService.criarCheckoutReservaMercadoPago(
        reservaId: reservaId, clienteId: clienteId, metodo: 'CREDIT_CARD',
        valorTotalConfirmado: valor, cardToken: token, paymentMethodId: metodo,
        installments: 1, deviceId: deviceId, payerEmail: email, payerDocument: cpf,
      );
    }
    return apiService.pagarMercadoPago(
      applePayOrders: kIsWeb && AppConfig.usarOrdersApplePay(),
      valorTotalConfirmado: valor, clienteId: clienteId,
      organizacaoId: widget.loja.organizacaoId, lojaId: widget.loja.id,
      metodo: 'CREDIT_CARD', percentualTaxaIngresso: percentualTaxaIngresso,
      percentualTaxaProduto: percentualTaxaProduto, usarCashback: usarCashback,
      valorCashback: usarCashback ? cashbackUtilizavel : null, entrega: entrega,
      cardToken: token, paymentMethodId: metodo, deviceId: deviceId,
      installments: 1, payerEmail: email, payerDocument: cpf,
    );
  }

  Future<bool> _confirmarApplePayWeb({
    required double valor,
    required String publicKey,
    required String token,
    required String metodo,
    required String? deviceId,
  }) async {
    if (!mounted || carregandoPagamento || _applePayEnviado) {
      throw const ApplePayNaoEnviado('Já existe um pagamento em andamento.');
    }
    setState(() => _metodoPagamentoProcessando = 'APPLE_PAY');
    try {
      final perfil = await _perfilPagamento;
      if (!_temCpfValido(perfil)) {
        throw const ApplePayNaoEnviado('Informe um CPF válido para prosseguir');
      }
      await _carregarProvedorPagamento(obrigatorio: true);
      await _validarProvedorDoResumo();
      final clienteId = await authStorage.obterClienteId();
      if (clienteId == null || clienteId == 0) {
        throw const ApplePayNaoEnviado('Entre na sua conta para pagar.');
      }
      final pedeEntrega = entregaSelecionada;
      final entrega = pedeEntrega ? await _enderecoEntregaDoPerfil() : null;
      if (pedeEntrega && entrega == null) {
        throw const ApplePayNaoEnviado('Confira o endereço de entrega e tente novamente.');
      }
      if (!mounted || _reservaExpirada || !_podeUsarApplePay(valor) ||
          publicKey != _mercadoPagoPublicKey || valor != _valorApplePay ||
          pedeEntrega != entregaSelecionada) {
        throw const ApplePayNaoEnviado('Confira os dados atualizados da compra.');
      }

      _applePayEnviado = true;
      final resposta = await _enviarApplePay(
        clienteId: clienteId, perfil: perfil, valor: valor, entrega: entrega,
        token: token, metodo: metodo, deviceId: deviceId,
      );
      final status = resposta['status'];
      final aprovado = AppConfig.usarOrdersApplePay()
          ? await confirmarOrderApplePay(
              resposta,
              (ref) => apiService.consultarCheckoutMercadoPagoPorReferencia(referencia: ref),
            )
          : status == 'APPROVED';
      if (!aprovado && (status == 'REJECTED' || status == 'CANCELLED')) {
        throw const ApplePayRecusado();
      }
      if (aprovado && mounted) await _confirmarMercadoPago(resposta, clienteId);
      return aprovado;
    } on ApplePayRecusado {
      _applePayEnviado = false;
      rethrow;
    } catch (erro) {
      if (!_applePayEnviado && erro is! ApplePayNaoEnviado) {
        throw ApplePayNaoEnviado(apiService.mensagemErroAmigavel(erro));
      }
      rethrow;
    } finally {
      if (mounted) setState(() => _metodoPagamentoProcessando = null);
    }
  }

  Widget _botaoApplePayPadrao({VoidCallback? onPressed}) => SizedBox(
    height: 56,
    child: ElevatedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.apple, size: 24),
      label: const Text(
        'Apple Pay',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );

  Widget _botaoApplePayWeb() {
    return FutureBuilder<Map<String, dynamic>>(
      future: _perfilPagamento,
      builder: (context, snapshot) {
        final perfil = snapshot.data ?? const <String, dynamic>{};
        if (snapshot.connectionState != ConnectionState.done &&
            (perfil.isEmpty || _cpfNoPagamentoCtrl.text.isEmpty)) {
          return const Center(child: Text('Preparando Apple Pay…'));
        }
        final faltaCpf = _faltaCpfNoCadastro(perfil);
        if (!faltaCpf && !_temCpfValido(perfil)) {
          final cpfPendente = perfil.isNotEmpty;
          return TextButton(
            onPressed: carregandoPagamento ? null : () async {
              if (cpfPendente) {
                await _solicitarCpfParaPagamento('Apple Pay');
              } else {
                _atualizarPerfilPagamento();
              }
            },
            child: Text(cpfPendente ? 'Atualizar CPF para usar Apple Pay' : 'Carregar Apple Pay'),
          );
        }
        final valor = _valorApplePay;
        final publicKey = _mercadoPagoPublicKey!;
        return ApplePayCheckoutScreen(
          key: ValueKey((publicKey, valor, _montagemApplePay)),
          publicKey: publicKey,
          amount: valor,
          merchantId: AppConfig.applePayMerchantId,
          certificateId: AppConfig.applePayCertificateId,
          domainName: Uri.base.host,
          desabilitado: carregandoPagamento || _applePayEnviado,
          prepararPagamento: faltaCpf
              ? () => _prepararCpfNoPagamento(perfil)
              : null,
          aoReiniciar: (mensagem) {
            if (mensagem.isNotEmpty && mensagem != 'Pagamento cancelado.') {
              AppSnackBar.aviso(context, mensagem);
            }
            setState(() => _montagemApplePay++);
          },
          onToken: (token, metodo, deviceId) => _confirmarApplePayWeb(
            valor: valor, publicKey: publicKey,
            token: token, metodo: metodo, deviceId: deviceId,
          ),
        );
      },
    );
  }

  Future<void> abrirAsaas() async {
    if (_reservaExpirada) return;
    if (totalPagar <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('O valor do pagamento deve ser maior que zero.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    setState(() => _metodoPagamentoProcessando = 'CARTAO');

    try {
      // Veja a observação equivalente no fluxo PIX acima.
      await _carregarProvedorPagamento(obrigatorio: true);
      await _validarProvedorDoResumo();
      final clienteId = await authStorage.obterClienteId();

      if (clienteId == null || clienteId == 0) {
        throw Exception('Cliente não identificado');
      }

      if (_usaStripe) {
        throw Exception('Cartão de crédito indisponível para esta compra.');
      }
      if (_usaMercadoPago) {
        final entrega = entregaSelecionada
            ? await _enderecoEntregaDoPerfil()
            : null;
        if (entregaSelecionada && entrega == null) return;
        await _abrirCheckoutMercadoPago(
          metodo: 'CREDIT_CARD',
          clienteId: clienteId,
          entrega: entrega,
        );
        return;
      }

      if (!await _garantirEnderecoParaCartao()) return;
      final entrega = entregaSelecionada
          ? await _enderecoEntregaDoPerfil()
          : null;
      if (entregaSelecionada && entrega == null) return;

      final resposta = widget.reservaIngressoId != null
          ? await apiService.criarCheckoutReserva(
              reservaId: widget.reservaIngressoId!,
              clienteId: clienteId,
            )
          : await apiService.pagarAsaas(
              clienteId: clienteId,
              organizacaoId: widget.loja.organizacaoId,
              lojaId: widget.loja.id,
              percentualTaxaIngresso: percentualTaxaIngresso,
              percentualTaxaProduto: percentualTaxaProduto,
              usarCashback: usarCashback,
              valorCashback: usarCashback ? cashbackUtilizavel : null,
              entrega: entrega,
            );

      final checkoutUrl = resposta['checkout_url'];
      _sincronizarPrazoReserva(resposta);

      if (checkoutUrl == null || checkoutUrl.toString().isEmpty) {
        throw Exception('Checkout Asaas não retornado.');
      }

      if (!mounted) return;
      if (kIsWeb) {
        await launchUrl(Uri.parse(checkoutUrl), webOnlyWindowName: '_self');
      } else {
        final resultado = await Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(
            builder: (_) => AsaasCheckoutScreen(
              url: checkoutUrl.toString(),
              tempoReserva: _tempoReservaParaCheckout,
              nomeLoja: widget.loja.nome,
            ),
          ),
        );

        if (resultado != true) {
          if (!mounted) return;
          AppSnackBar.aviso(context, _mensagemPagamentoNaoConcluido);
          Navigator.pop(context);
          return;
        }
        if (resultado == true) {
          if (!mounted) return;

          Map<String, dynamic>? confirmacao;
          for (var tentativa = 0; tentativa < 6; tentativa++) {
            confirmacao = widget.reservaIngressoId != null
                ? await apiService.consultarReserva(
                    reservaId: widget.reservaIngressoId!,
                    clienteId: clienteId,
                  )
                : await apiService.consultarCheckoutAsaas(
                    checkoutId: resposta['pagamento_id'].toString(),
                  );
            if ((confirmacao['status'] ?? '').toString().toUpperCase() ==
                    'PAGO' ||
                (confirmacao['status_pagamento'] ?? '')
                        .toString()
                        .toUpperCase() ==
                    'PAGO') {
              break;
            }
            await Future<void>.delayed(const Duration(seconds: 2));
          }
          final confirmado =
              (confirmacao?['status'] ?? '').toString().toUpperCase() ==
                  'PAGO' ||
              (confirmacao?['status_pagamento'] ?? '')
                      .toString()
                      .toUpperCase() ==
                  'PAGO';

          if (!confirmado) {
            if (!mounted) return;
            AppSnackBar.aviso(context, _mensagemPagamentoNaoConfirmado);
            Navigator.pop(context);
            return;
          }

          if (!mounted) return;
          _abrirTelaPagamentoSucesso(confirmacao);
          return;
        }
      }
    } catch (e) {
      if (!mounted) return;

      final erro = e.toString().toLowerCase();
      if (widget.reservaIngressoId != null &&
          (erro.contains('reserva não está disponível') ||
              erro.contains('reserva de ingressos expirou'))) {
        await _verificarExpiracaoDaReserva();
        return;
      }
      final mensagem = erro.contains('timeout')
          ? 'A conexão demorou. Antes de tentar pagar novamente, confira se a compra apareceu na carteira.'
          : erro.contains('reserva não está disponível') ||
                erro.contains('reserva de ingressos expirou')
          ? 'Sua reserva expirou. Inicie uma nova compra de ingresso.'
          : erro.contains('asaas_pendente') ||
                erro.contains('recebimentos ainda') ||
                erro.contains('temporariamente indisponível')
          ? 'Esta compra ainda não pode ser concluída porque o estabelecimento está finalizando a configuração de recebimentos. Tente novamente após a aprovação ou entre em contato com o estabelecimento.'
          : e.toString().replaceFirst('Exception: ', '');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mensagem), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) {
        setState(() => _metodoPagamentoProcessando = null);
      }
    }
  }

  Widget _linhaResumo(String titulo, double valor, {bool destaque = false}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            titulo,
            style: TextStyle(
              fontSize: destaque ? 18 : 15,
              fontWeight: destaque ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ),
        Text(
          _moeda(valor),
          style: TextStyle(
            fontSize: destaque ? 18 : 15,
            fontWeight: destaque ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _linhaCashback() {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Cashback',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        Text(
          '- ${_moeda(cashbackAplicado)}',
          style: const TextStyle(
            color: Colors.red,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _linhaResumoComIcone({
    required IconData icon,
    required String titulo,
    required double valor,
  }) {
    return Row(
      children: [
        Icon(icon, size: 24, color: Colors.black87),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            titulo,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        Text(
          _moeda(valor),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  Widget _cartaoCampanhaDoacao() {
    final campanha = campanhaDoacao;
    if (campanha == null) return const SizedBox.shrink();
    final nome = '${campanha['nome'] ?? ''}'.trim();
    final beneficiario = '${campanha['beneficiario'] ?? ''}'.trim();
    final mensagem = '${campanha['mensagem'] ?? ''}'.trim();
    final percentual = double.tryParse('${campanha['percentual_doacao']}') ?? 0;
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF7EE),
        border: Border.all(color: const Color(0xFF8BC9A1)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.volunteer_activism_outlined,
            color: Color(0xFF18743A),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Para quem doar?',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF155D30),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  beneficiario.isEmpty ? nome : '$nome • $beneficiario',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  'O estabelecimento destina ${percentual.toStringAsFixed(percentual % 1 == 0 ? 0 : 2)}% do valor líquido recebido a esta campanha.',
                  style: const TextStyle(fontSize: 12, height: 1.3),
                ),
                if (mensagem.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    mensagem,
                    style: const TextStyle(fontSize: 12, height: 1.3),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _irParaNavegacaoPrincipal(VoidCallback selecionarDestino) {
    if (_metodoPagamentoProcessando != null) return;
    MainNavigationScreen.retornarComDestino(context, selecionarDestino);
  }

  Future<void> _abrirCarteiraPelaBarra() async {
    if (_metodoPagamentoProcessando != null) return;
    final logado = await authStorage.estaLogado();
    if (!mounted) return;
    if (!logado) {
      AppSnackBar.info(context, 'Faça login para acessar sua carteira');
      return;
    }
    _irParaNavegacaoPrincipal(MainNavigationController.irParaCarteira);
  }

  Future<void> _abrirPerfil() async {
    if (_metodoPagamentoProcessando != null) return;
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const PerfilScreen()),
    );
    _atualizarPerfilPagamento();
  }

  @override
  Widget build(BuildContext context) {
    final usaBarraPrincipal =
        context.findAncestorWidgetOfExactType<MainNavigationScreen>() != null;
    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      bottomNavigationBar: usaBarraPrincipal
          ? null
          : ClubbarNavigationBar(
              onHome: () =>
                  _irParaNavegacaoPrincipal(MainNavigationController.irParaHome),
              onCarteira: _abrirCarteiraPelaBarra,
              onCora: () => _irParaNavegacaoPrincipal(() {
                MainNavigationController.irParaHome();
                MainNavigationController.abrirTela(const AtendimentoCoraScreen());
              }),
            ),
      appBar: ClubbarAppBar(
        titulo: widget.loja.nome,
        tituloAlinhadoEsquerda: true,
        larguraMaximaNomeSessao:
            (MediaQuery.sizeOf(context).width * 0.34).clamp(80.0, 160.0),
        actions: [
          if (widget.reservaIngressoId != null && _reservaExpiracaoAtual != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.timer_outlined, color: Colors.red, size: 18),
                  const SizedBox(width: 4),
                  Text(
                    _tempoReservaFormatado,
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
        ],
        mostrarVoltar: true,
        usarIconePerfilNoLogin: true,
        onPerfilTap: _abrirPerfil,
        onVoltar: widget.onVoltar,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(22),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Resumo da compra',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 16),
                if (compraDeProdutos) ...[
                  _linhaResumoComIcone(
                    icon: Icons.shopping_bag_outlined,
                    titulo: 'Produtos',
                    valor: widget.totalProdutos,
                  ),
                  if (cashbackAtivo) ...[
                    const SizedBox(height: 16),
                    _linhaCashback(),
                  ],
                ] else if (_carregandoResumoIngresso) ...[
                  const Center(child: CircularProgressIndicator()),
                ] else if (_erroResumoIngresso) ...[
                  Text(_conexaoMercadoPagoPendente
                      ? 'Pagamento temporariamente indisponível. O estabelecimento ainda precisa conectar a conta de recebimentos.'
                      : 'Não foi possível carregar o resumo da compra.'),
                  TextButton(onPressed: _carregarResumoIngresso, child: const Text('Tentar novamente')),
                ] else ...[
                  _linhaResumoComIcone(
                    icon: Icons.confirmation_number_outlined,
                    titulo: 'Ingressos',
                    valor: (_cotacaoIngresso?['ingressos'] as num?)?.toDouble() ?? widget.totalIngressos,
                  ),
                  const SizedBox(height: 10),
                  _linhaResumo(_tituloTaxaConveniencia,
                    (_cotacaoIngresso?['conveniencia'] as num?)?.toDouble() ?? taxaIngressoCliente),
                  if (_cotacaoIngresso != null) ...[
                    const SizedBox(height: 10),
                    _linhaResumo('Taxa de processamento (2%)',
                      (_cotacaoIngresso!['processamento'] as num).toDouble()),
                  ],
                ],
                if (compraDeProdutos || (!_carregandoResumoIngresso && !_erroResumoIngresso)) ...[
                  const Divider(height: 28),
                  _linhaResumo(
                    'Total a pagar',
                    (_cotacaoIngresso?['total'] as num?)?.toDouble() ?? totalPagar,
                    destaque: true,
                  ),
                  if (!compraDeProdutos)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => mostrarExplicacaoTaxas(context),
                        child: const Text('Entenda as taxas'),
                      ),
                    ),
                ],
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _barraTempoReserva(),
                if (compraDeProdutos) ...[
                  if (entregaDisponivel) ...[
                    const Divider(height: 24),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: !receberNoEndereco,
                      onChanged: carregandoPagamento
                          ? null
                          : (valor) => setState(() => receberNoEndereco = !valor),
                      secondary: Icon(
                        Icons.storefront_outlined,
                        color: Colors.amber.shade800,
                      ),
                      title: const Text(
                        'Retirar no estabelecimento',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        receberNoEndereco
                            ? 'O pedido será enviado após o aceite do estabelecimento.'
                            : 'Você retirará o pedido no estabelecimento.',
                      ),
                    ),
                    if (entregaSelecionada) _enderecoEntrega(),
                  ],
                  if (cashbackAtivo) ...[
                    const Divider(height: 24),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: usarCashback,
                      onChanged: _provedorConfirmado &&
                              !carregandoCashback &&
                              !falhaConsultaCashback &&
                              cashbackUtilizavel > 0 && !carregandoPagamento
                          ? (value) => setState(() => usarCashback = value)
                          : null,
                      secondary: const Icon(
                        Icons.savings_outlined,
                        color: Colors.amber,
                      ),
                      title: const Text(
                        'Usar saldo cashback',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        _falhaProvedor
                            ? 'Não foi possível identificar o processador do pagamento.'
                            : !_provedorConfirmado || carregandoCashback
                            ? 'Consultando saldo e forma de pagamento...'
                            : falhaConsultaCashback
                            ? 'Não foi possível consultar o saldo de cashback.'
                            : 'Saldo: ${_moeda(saldoCashback)} • Uso nesta compra: ${_moeda(cashbackUtilizavel)}',
                      ),
                    ),
                    if (_falhaProvedor)
                      TextButton.icon(
                        onPressed: _carregarProvedorPagamento,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Tentar identificar o pagamento novamente'),
                      ),
                  ],
                  if (falhaConsultaCashback)
                    TextButton.icon(
                      onPressed: _carregarCashback,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Tentar consultar cashback novamente'),
                    ),
                ],
                if (entregaSelecionada)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Text(
                      'O estabelecimento confirma o pedido antes de enviá-lo.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black54, fontSize: 12),
                    ),
                  ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 12, 0, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Meios de pagamento',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 12),
                        if (entregaSelecionada) ...[
                          SizedBox(
                            height: 56,
                            child: OutlinedButton.icon(
                              onPressed: carregandoPagamento
                                  ? null
                                  : () => _prosseguirComCpf(
                                      _pagarNaEntrega,
                                      cpfOpcional: true,
                                    ),
                              icon: _metodoPagamentoProcessando == 'ENTREGA'
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.delivery_dining_rounded, size: 26),
                              label: const Text(
                                'Pagar na entrega',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF0F6B3B),
                                side: const BorderSide(
                                  color: Color(0xFF0F6B3B),
                                  width: 1.5,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],

                        if (!_usaStripe || (_stripePix && compraDeProdutos))
                        SizedBox(
                          height: 56,
                          child: ElevatedButton.icon(
                            onPressed: carregandoPagamento || _pixIngressoIndisponivel
                                ? null
                                : () => _prosseguirComCpf(abrirPix),
                            icon: _metodoPagamentoProcessando == 'PIX'
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.pix, size: 25),
                            label: const Text(
                              'Pix',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF5B9BD5),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),

                        if (!_usaStripe && _pixIngressoIndisponivel && !_carregandoResumoIngresso && !_erroResumoIngresso)
                          const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Text(
                              'Pix temporariamente indisponível para ingressos neste estabelecimento.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: Colors.black54),
                            ),
                          ),
                        const SizedBox(height: 12),

                        if (!_usaStripe)
                        SizedBox(
                          height: 56,
                          child: ElevatedButton.icon(
                            onPressed: carregandoPagamento
                                ? null
                                : () => _prosseguirComCpf(abrirAsaas),
                            icon: _metodoPagamentoProcessando == 'CARTAO'
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.black87,
                                    ),
                                  )
                                : const Icon(
                                    Icons.account_balance_wallet_outlined,
                                    size: 24,
                                  ),
                            label: const Text(
                              'Cartão de crédito',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFFD166),
                              foregroundColor: Colors.black,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        if (_cieloSandboxMerchant != null &&
                            (_cieloSandboxPedido != null ||
                                (!usarCashback && totalPagar > 0))) ...[
                          const SizedBox(height: 12),
                          _botaoGooglePayCielo(_cieloSandboxMerchant!),
                        ],
                        if (_podeUsarApplePay(_valorApplePay)) ...[
                          const SizedBox(height: 12),
                          if (kIsWeb)
                            _botaoApplePayWeb()
                          else
                            _botaoApplePayPadrao(
                              onPressed: carregandoPagamento
                                  ? null
                                  : () => _prosseguirComCpf(_abrirApplePay),
                            ),
                        ],
                        if (_mostrarStripeApplePay) ...[
                          const SizedBox(height: 12),
                          _botaoStripeApplePay(),
                        ] else if (_mostrarStripeApplePayPiloto) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 56,
                            child: OutlinedButton(
                              onPressed: carregandoPagamento
                                  ? null
                                  : _abrirStripeApplePayPiloto,
                              child: Text(
                                _metodoPagamentoProcessando == 'STRIPE_APPLE_PAY_PILOTO'
                                    ? 'Abrindo teste do Apple Pay…'
                                    : 'Testar Apple Pay via Stripe · R\$ 10,00',
                              ),
                            ),
                          ),
                        ],
                        if (_usaStripe &&
                            !(compraDeProdutos && (_stripePix ||
                                _mostrarStripeApplePay ||
                                _mostrarStripeApplePayPiloto)))
                          const Text(
                            'Nenhum meio de pagamento disponível para esta compra.',
                            textAlign: TextAlign.center,
                          ),
                        _formularioCpfNoPagamento(),
                      ],
                    ),
                  ),
                ),
                if (compraDeProdutos && _conexaoMercadoPagoPendente)
                  const Text(
                    'Pagamento temporariamente indisponível. O estabelecimento ainda precisa conectar a conta de recebimentos.',
                    textAlign: TextAlign.center,
                  ),
                _cartaoCampanhaDoacao(),
                const SizedBox(height: 16),
                if (_provedorConfirmado) Text(
                  switch (_provedorPagamento) {
                    'MERCADO_PAGO' => 'Os pagamentos são processados com segurança pelo Mercado Pago.',
                    'STRIPE' => 'Os pagamentos são processados com segurança pela Stripe.',
                    _ => 'Os pagamentos são processados com segurança pelo Asaas.',
                  },
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54, height: 1.4),
                ),

                const SizedBox(height: 12),

                TextButton.icon(
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute(
                        builder: (_) => PoliticaCompraScreen(
                          tipo: compraDeProdutos ? 'PRODUTO' : 'INGRESSO',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.policy_outlined),
                  label: Text(
                    compraDeProdutos
                        ? 'Política de compra de produto'
                        : 'Política de compra de ingresso',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (!compraDeProdutos)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(32, 0, 32, 8),
                    child: Text(
                      'Para alterar os participantes, acesse sua Carteira/Ingressos.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15),
                    ),
                  ),
              ],
            ),
          ),

        ],
      ),
    );
  }
}
