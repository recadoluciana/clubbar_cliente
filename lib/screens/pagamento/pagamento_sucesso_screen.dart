import 'package:material_ui/material_ui.dart';

import '../../models/loja.dart';
import '../../services/api_service.dart';
import '../../services/cart_badge_notifier.dart';
import '../../services/carteira_badge_notifier.dart';
import '../../services/auth_storage.dart';
import '../../services/main_navigation_controller.dart';
import '../../utils/value_formatters.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../widgets/confetes_celebracao.dart';
import '../carteira/carteira_screen.dart';
import '../detalhe_loja/detalhe_loja_screen.dart';
import '../main/main_navigation_screen.dart';
import '../produtos_loja/produtos_loja_screen.dart';

class PagamentoSucessoScreen extends StatefulWidget {
  final bool sucesso;
  final double cashbackGerado;
  final String? produtoResgatado;
  final String tituloAppBar;
  final Loja? lojaDestino;
  final int? lojaIdCarteira;
  final bool ingresso;
  final bool resgateCortesia;

  const PagamentoSucessoScreen({
    super.key,
    this.sucesso = true,
    this.cashbackGerado = 0,
    this.produtoResgatado,
    this.tituloAppBar = 'Pagamento',
    this.lojaDestino,
    this.lojaIdCarteira,
    this.ingresso = false,
    this.resgateCortesia = false,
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
    MainNavigationController.ocultarBarra.value = false;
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

  Loja? get _estabelecimento {
    final loja = widget.lojaDestino;
    return loja != null && loja.id > 0 && loja.atendimentoFisico ? loja : null;
  }

  String get _descricaoSucesso {
    if (widget.ingresso) {
      return widget.resgateCortesia
          ? 'Ingresso disponível em sua carteira.'
          : 'Ingresso(s) disponível(is) em sua carteira.';
    }
    final produto = widget.produtoResgatado?.trim();
    if (widget.resgateCortesia && produto != null && produto.isNotEmpty) {
      return 'Produto $produto disponível em sua carteira.';
    }
    return 'Produto(s) disponível(is) em sua carteira.';
  }

  void _irParaDestino(VoidCallback selecionarDestino) {
    final naNavegacaoPrincipal =
        context.findAncestorWidgetOfExactType<MainNavigationScreen>() != null;
    MainNavigationController.ocultarBarra.value = false;
    selecionarDestino();
    if (naNavegacaoPrincipal) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      (_) => false,
    );
  }

  void _abrirCarteira() {
    final loja = widget.lojaDestino;
    final lojaId = widget.lojaIdCarteira ?? loja?.id;
    _irParaDestino(() {
      MainNavigationController.irParaCarteira();
      if (lojaId == null || lojaId <= 0) return;
      MainNavigationController.abrirTela(
        CarteiraScreen(
          lojaSelecionadaId: lojaId,
          nomeLojaSelecionada: loja?.nome,
          abrirItensDaLojaDiretamente: true,
          onVoltarDaLoja: MainNavigationController.irParaCarteira,
        ),
      );
    });
  }

  void _voltarAoApp() {
    final loja = widget.sucesso ? _estabelecimento : widget.lojaDestino;
    _irParaDestino(() {
      MainNavigationController.irParaHome();
      if (loja != null) {
        MainNavigationController.abrirTela(DetalheLojaScreen(loja: loja));
      }
    });
  }

  void _abrirCardapio(Loja loja) {
    _irParaDestino(() {
      MainNavigationController.irParaHome();
      MainNavigationController.abrirTela(DetalheLojaScreen(loja: loja));
      MainNavigationController.abrirTela(ProdutosLojaScreen(loja: loja));
    });
  }

  @override
  Widget build(BuildContext context) {
    final sucesso = widget.sucesso;
    final loja = _estabelecimento;
    final mostrarCardapio =
        loja != null && (!widget.ingresso || loja.vendeProdutos);
    final exibirCashback =
        !widget.ingresso &&
        !widget.resgateCortesia &&
        loja?.exibeMensagemCashback == true &&
        widget.cashbackGerado.isFinite &&
        widget.cashbackGerado > 0;
    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),

      appBar: ClubbarAppBar(
        titulo: sucesso
            ? (widget.resgateCortesia ? 'Resgate' : 'Ver minha compra')
            : widget.tituloAppBar,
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

                        if (sucesso) ...[
                          if (exibirCashback) ...[
                            const SizedBox(height: 10),
                            Text(
                              'Você ganhou ${ValueFormatters.moeda(widget.cashbackGerado)} '
                              'de cashback para usar nas próximas compras nesta loja.',
                              textAlign: TextAlign.center,
                            ),
                          ],
                          const SizedBox(height: 10),
                          Text(_descricaoSucesso, textAlign: TextAlign.center),
                        ],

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
                                'Ver carteira',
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
                          if (mostrarCardapio) ...[
                            if (widget.ingresso) ...[
                              const SizedBox(height: 12),
                              const Text(
                                'Deseja ver a lista de produtos à venda e eventuais '
                                'promoções e cortesias nesta loja?',
                                textAlign: TextAlign.center,
                              ),
                            ],
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: () => _abrirCardapio(loja),
                                child: Text(
                                  widget.ingresso
                                      ? 'Ver cardápio'
                                      : 'Voltar ao cardápio',
                                ),
                              ),
                            ),
                          ],
                          TextButton(
                            onPressed: _voltarAoApp,
                            child: Text(
                              loja == null ? 'Ir para Home' : 'Voltar à loja',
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
          if (sucesso) const Positioned.fill(child: ConfetesCelebracao()),
        ],
      ),
    );
  }
}
