import 'package:material_ui/material_ui.dart';

import '../../models/loja.dart';
import '../../services/api_service.dart';
import '../../services/cart_badge_notifier.dart';
import '../../services/carteira_badge_notifier.dart';
import '../../services/auth_storage.dart';
import '../../services/main_navigation_controller.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../widgets/confetes_celebracao.dart';
import '../detalhe_loja/detalhe_loja_screen.dart';
import '../main/main_navigation_screen.dart';
import '../produtos_loja/produtos_loja_screen.dart';
import '../atendimento_cora/atendimento_cora_screen.dart';

class PagamentoSucessoScreen extends StatefulWidget {
  final bool sucesso;
  final double cashbackGerado;
  final String? tituloSucesso;
  final String? descricaoSucesso;
  final String tituloAppBar;
  final Loja? lojaDestino;
  final bool oferecerCardapio;
  final bool resgateCortesia;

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
  });

  static void abrirResgate(
    BuildContext context, {
    required PagamentoSucessoScreen tela,
  }) {
    final naNavegacaoPrincipal =
        context.findAncestorWidgetOfExactType<MainNavigationScreen>() != null;
    final navigator = Navigator.of(context, rootNavigator: true);
    // O resgate terminou: o histórico não deve reabrir a compra concluída.
    MainNavigationController.irParaHome();
    MainNavigationController.abrirTela(tela);
    if (!naNavegacaoPrincipal) {
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
        (_) => false,
      );
    }
  }

  @override
  State<PagamentoSucessoScreen> createState() => _PagamentoSucessoScreenState();
}

class _PagamentoSucessoScreenState extends State<PagamentoSucessoScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animacaoCelebracao;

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

  void _abrirCardapio() {
    final loja = widget.lojaDestino;
    if (loja == null) return;
    final naNavegacaoPrincipal =
        context.findAncestorWidgetOfExactType<MainNavigationScreen>() != null;
    MainNavigationController.limparTelasInternas();
    MainNavigationController.abrirTela(DetalheLojaScreen(loja: loja));
    MainNavigationController.abrirTela(ProdutosLojaScreen(loja: loja));
    if (naNavegacaoPrincipal) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      (_) => false,
    );
  }

  void _abrirCarteira() {
    final naNavegacaoPrincipal =
        context.findAncestorWidgetOfExactType<MainNavigationScreen>() != null;
    MainNavigationController.irParaCarteira();
    if (naNavegacaoPrincipal) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      (_) => false,
    );
  }

  void _abrirCora() {
    final naNavegacaoPrincipal =
        context.findAncestorWidgetOfExactType<MainNavigationScreen>() != null;
    MainNavigationController.irParaHome();
    MainNavigationController.abrirTela(const AtendimentoCoraScreen());
    if (!naNavegacaoPrincipal) {
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sucesso = widget.sucesso;
    final oferecerCardapio = sucesso &&
        widget.lojaDestino != null &&
        (widget.oferecerCardapio || widget.resgateCortesia || widget.tituloAppBar == 'Pagamento');
    final perguntarCardapio = widget.oferecerCardapio || !widget.resgateCortesia;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),

      appBar: ClubbarAppBar(
        titulo: widget.tituloAppBar,
        mostrarVoltar: false,
        mostrarSessao: false,
      ),
      bottomNavigationBar: context.findAncestorWidgetOfExactType<MainNavigationScreen>() != null
          ? null
          : BottomNavigationBar(
              currentIndex: 0,
              onTap: (indice) {
                if (indice == 0) {
                  MainNavigationController.irParaHome();
                  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const MainNavigationScreen()), (_) => false);
                } else if (indice == 1) {
                  _abrirCarteira();
                } else {
                  _abrirCora();
                }
              },
              items: [
                const BottomNavigationBarItem(icon: Icon(Icons.home_outlined), label: 'Home'),
                const BottomNavigationBarItem(icon: Icon(Icons.account_balance_wallet_outlined), label: 'Carteira'),
                BottomNavigationBarItem(
                  icon: Image.asset('assets/images/corujao.png', width: 22, height: 22),
                  label: 'Cora responde',
                ),
              ],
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
                                scale: Tween<double>(begin: .85, end: 1).animate(
                                  CurvedAnimation(parent: _animacaoCelebracao,
                                    curve: const Interval(0, .08, curve: Curves.easeOutBack)),
                                ),
                                child: const Text('🎉', style: TextStyle(fontSize: 52)),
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
                              ? (widget.resgateCortesia
                                    ? 'Resgate realizado com sucesso!'
                                    : 'Compra realizada com sucesso!')
                              : 'Pagamento cancelado pelo cliente',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),

                        if (sucesso && !widget.resgateCortesia && !widget.oferecerCardapio && widget.cashbackGerado > 0) ...[
                          const SizedBox(height: 18),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: .16),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: Colors.amber.shade600),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.savings_rounded,
                                  color: Colors.amber,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Você ganhou ${_moeda(widget.cashbackGerado)} de cashback para usar nas próximas compras nesta loja.',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      height: 1.4,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 10),

                        Text(
                          sucesso
                              ? (widget.resgateCortesia
                                    ? (widget.oferecerCardapio
                                        ? 'Ingresso disponível em sua carteira.'
                                        : widget.descricaoSucesso ?? 'Produto disponível em sua carteira.')
                                    : widget.oferecerCardapio
                                        ? 'Ingresso(s) disponível(is) em sua carteira.'
                                        : 'Produto(s) disponível(is) em sua carteira.')
                              : 'Não foi possível concluir o pagamento. Você pode tentar novamente com os produtos selecionados.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            color: Colors.grey.shade700,
                            height: 1.4,
                          ),
                        ),

                        const SizedBox(height: 26),

                        if (oferecerCardapio) ...[
                          if (perguntarCardapio) ...[
                          Text(
                            widget.oferecerCardapio
                                ? 'Deseja ver a lista de produtos à venda e eventuais promoções e cortesias nesta loja/evento?'
                                : 'Deseja ver a lista de produtos à venda e eventuais promoções e cortesias nesta loja?',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ],
                          SizedBox(
                            width: double.infinity,
                            height: 54,
                            child: ElevatedButton(
                              onPressed: _abrirCardapio,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.amber,
                                foregroundColor: Colors.black,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Text(
                                widget.oferecerCardapio ? 'Sim, ver cardápio' : 'Voltar ao cardápio',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: TextButton(
                              onPressed: _voltarAoApp,
                              child: Text(widget.oferecerCardapio ? 'Não, voltar à loja' : 'Voltar à loja'),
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
                ],
              ),
            ),
          ),
          if (sucesso)
            const Positioned.fill(child: ConfetesCelebracao()),
        ],
      ),
    );
  }

  String _moeda(double valor) =>
      'R\$ ${valor.toStringAsFixed(2).replaceAll('.', ',')}';
}
