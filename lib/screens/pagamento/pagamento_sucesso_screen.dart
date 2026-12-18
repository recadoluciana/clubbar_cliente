import 'package:material_ui/material_ui.dart';

import '../../models/loja.dart';
import '../../services/api_service.dart';
import '../../services/cart_badge_notifier.dart';
import '../../services/carteira_badge_notifier.dart';
import '../../services/auth_storage.dart';
import '../../services/main_navigation_controller.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../widgets/confetes_celebracao.dart';
import '../../widgets/confirmar_email_dialog.dart';
import '../detalhe_loja/detalhe_loja_screen.dart';
import '../main/main_navigation_screen.dart';

typedef CartaoPendente = ({
  int clienteId,
  String token,
  Map<String, String>? dados,
});

class PagamentoSucessoScreen extends StatefulWidget {
  final bool sucesso;
  final double cashbackGerado;
  final String? tituloSucesso;
  final String? descricaoSucesso;
  final String tituloAppBar;
  final Loja? lojaDestino;
  final bool oferecerCardapio;
  final bool resgateCortesia;
  final String? avisoCartao;
  final CartaoPendente? cartaoPendente;

  const PagamentoSucessoScreen({
    super.key,
    this.sucesso = true,
    this.cashbackGerado = 0,
    this.tituloSucesso,
    this.descricaoSucesso,
    this.tituloAppBar = 'Pagamento',
    this.lojaDestino,
    this.oferecerCardapio = false,
    this.resgateCortesia = false,
    this.avisoCartao,
    this.cartaoPendente,
  });

  static void abrirResgate(
    BuildContext context, {
    required PagamentoSucessoScreen tela,
  }) => abrir(context, tela: tela);

  static void abrir(
    BuildContext context, {
    required PagamentoSucessoScreen tela,
  }) {
    final navigator = Navigator.of(context, rootNavigator: true);
    // A operação terminou: não retornar ao fluxo de compra ou resgate.
    MainNavigationController.irParaHome();
    MainNavigationController.abrirTela(tela);
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      (_) => false,
    );
  }

  @override
  State<PagamentoSucessoScreen> createState() => _PagamentoSucessoScreenState();
}

class _PagamentoSucessoScreenState extends State<PagamentoSucessoScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animacaoCelebracao;
  late String? _avisoCartao = widget.avisoCartao;
  late CartaoPendente? _cartaoPendente = widget.cartaoPendente;
  bool _ocupadoComCartao = false;

  @override
  void initState() {
    super.initState();
    _animacaoCelebracao = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    );
    if (widget.sucesso) _animacaoCelebracao.forward();
    _atualizarBadges();
  }

  @override
  void dispose() {
    _animacaoCelebracao.dispose();
    super.dispose();
  }

  Future<void> _atualizarBadges() async {
    try {
      final clienteId = await AuthStorage().obterClienteId();

      if (clienteId == null || clienteId == 0) return;

      final qtdCarrinho = await ApiService().buscarQuantidadeCarrinho(
        clienteId: clienteId,
      );

      CartBadgeNotifier.atualizar(qtdCarrinho);

      // força atualização da carteira
      CarteiraBadgeNotifier.atualizar();
    } catch (e) {
      debugPrint('Erro ao atualizar badges: $e');
    }
  }

  void _voltarAoApp() {
    final naNavegacaoPrincipal =
        context.findAncestorWidgetOfExactType<MainNavigationScreen>() != null;
    final loja = widget.lojaDestino;
    if (loja != null) {
      MainNavigationController.limparTelasInternas();
      MainNavigationController.abrirTela(DetalheLojaScreen(loja: loja));
    } else {
      MainNavigationController.irParaHome();
    }

    if (naNavegacaoPrincipal) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      (_) => false,
    );
  }

  void _abrirCarteira() {
    final naNavegacaoPrincipal =
        context.findAncestorWidgetOfExactType<MainNavigationScreen>() != null;
    MainNavigationController.ocultarBarra.value = false;
    MainNavigationController.irParaCarteira();
    if (naNavegacaoPrincipal) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      (_) => false,
    );
  }

  Future<void> _confirmarEmailESalvarCartao() async {
    final pendente = _cartaoPendente;
    final loja = widget.lojaDestino;
    if (pendente == null || loja == null || _ocupadoComCartao) return;
    setState(() => _ocupadoComCartao = true);
    try {
      final auth = AuthStorage();
      if (await auth.obterClienteId() != pendente.clienteId || !mounted) return;
      if (!await ConfirmarEmailDialog.abrir(context) || !mounted) return;
      if (await auth.obterClienteId() != pendente.clienteId || !mounted) return;

      // Repete apenas o cadastro, com o token de salvamento da compra aprovada.
      setState(() => _cartaoPendente = null);
      try {
        await ApiService().salvarCartaoGlobal(
          loja.id,
          pendente.token,
          dadosCartao: pendente.dados,
        );
        if (mounted)
          setState(() => _avisoCartao = 'Cartão salvo para próximas compras.');
      } catch (_) {
        if (mounted)
          setState(() {
            _avisoCartao =
                'E-mail confirmado. Não foi possível salvar o cartão.';
          });
      }
    } finally {
      if (mounted) setState(() => _ocupadoComCartao = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sucesso = widget.sucesso;
    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),

      appBar: ClubbarAppBar(
        titulo: sucesso ? 'Ver minha compra' : widget.tituloAppBar,
        mostrarVoltar: false,
        mostrarSessao: false,
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 420,
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (sucesso)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              ScaleTransition(
                                scale: Tween<double>(begin: .85, end: 1)
                                    .animate(
                                      CurvedAnimation(
                                        parent: _animacaoCelebracao,
                                        curve: const Interval(
                                          0,
                                          .08,
                                          curve: Curves.easeOutBack,
                                        ),
                                      ),
                                    ),
                                child: const Text(
                                  '🎉',
                                  style: TextStyle(fontSize: 52),
                                ),
                              ),
                              Container(
                                width: 76,
                                height: 76,
                                decoration: BoxDecoration(
                                  color: Colors.green.withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.check_circle,
                                  color: Colors.green,
                                  size: 56,
                                ),
                              ),
                            ],
                          )
                        else
                          Container(
                            width: 92,
                            height: 92,
                            decoration: BoxDecoration(
                              color: (sucesso ? Colors.green : Colors.red)
                                  .withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              sucesso
                                  ? Icons.check_circle
                                  : Icons.error_outline,
                              color: sucesso ? Colors.green : Colors.red,
                              size: 64,
                            ),
                          ),

                        const SizedBox(height: 20),

                        Text(
                          sucesso
                              ? 'Ver minha compra'
                              : 'Pagamento cancelado pelo cliente',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),

                        if (!sucesso) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Não foi possível concluir o pagamento. Você pode tentar novamente com os produtos selecionados.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 15,
                              color: Colors.grey.shade700,
                              height: 1.4,
                            ),
                          ),
                        ],

                        const SizedBox(height: 26),

                        if (sucesso) ...[
                          SizedBox(
                            width: double.infinity,
                            height: 54,
                            child: ElevatedButton.icon(
                              onPressed: _abrirCarteira,
                              icon: const Icon(
                                Icons.account_balance_wallet_outlined,
                              ),
                              label: const Text(
                                'Ver item comprado na sua carteira',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.amber,
                                foregroundColor: Colors.black,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                        ] else
                          SizedBox(
                            width: double.infinity,
                            height: 54,
                            child: ElevatedButton.icon(
                              onPressed: _voltarAoApp,
                              icon: Icon(
                                widget.lojaDestino == null
                                    ? Icons.home
                                    : Icons.storefront_outlined,
                              ),
                              label: Text(
                                widget.lojaDestino == null
                                    ? 'Ir para Home'
                                    : 'Voltar para ${widget.lojaDestino!.nome}',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.amber,
                                foregroundColor: Colors.black,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_avisoCartao case final aviso? when sucesso) ...[
                    const SizedBox(height: 16),
                    Text(aviso, textAlign: TextAlign.center),
                    if (_cartaoPendente != null)
                      TextButton(
                        onPressed: _ocupadoComCartao
                            ? null
                            : _confirmarEmailESalvarCartao,
                        child: const Text('Confirmar e-mail'),
                      ),
                    if (_ocupadoComCartao && _cartaoPendente == null)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: CircularProgressIndicator(),
                      ),
                  ],
                ],
              ),
            ),
          ),
          if (sucesso) const Positioned.fill(child: ConfetesCelebracao()),
        ],
      ),
    );
  }
}
