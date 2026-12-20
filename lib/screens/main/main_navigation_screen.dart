import 'package:flutter/foundation.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/loja.dart';
import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../carrinho/carrinho_screen.dart';
import '../carteira/carteira_screen.dart';
import '../carteira/carteira_loja_screen.dart';
import '../carteira/carteira_ingressos_screen.dart';
import '../carteira/carteira_fichas_loja_screen.dart';
import '../cortesias/cortesias_disponiveis_screen.dart';
import '../carrinho/carrinho_lojas_screen.dart';
import '../home/home_screen.dart';
import '../perfil/perfil_screen.dart';
import '../../services/cart_badge_notifier.dart';
import '../../services/carteira_badge_notifier.dart';
import '../../services/main_navigation_controller.dart';
import '../produtos_loja/produto_compartilhado_screen.dart';
import '../produtos_loja/produtos_loja_screen.dart';
import '../detalhe_evento/detalhe_evento_screen.dart';
import '../agenda/agenda_eventos_screen.dart';
import '../detalhe_loja/detalhe_loja_screen.dart';
import '../../utils/url_cleaner.dart';
import '../../utils/app_snackbar.dart';
import '../../services/deep_link_service.dart';
import '../../widgets/clubbar_navigation_bar.dart';
import '../atendimento_cora/atendimento_cora_screen.dart';
import '../pagamento/pagamento_sucesso_screen.dart';
import '../pagamento/stripe_apple_pay_embutido_stub.dart'
    if (dart.library.js_interop) '../pagamento/stripe_apple_pay_embutido_web.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  static void retornarComDestino(
    BuildContext context,
    VoidCallback selecionarDestino,
  ) {
    final navigator = Navigator.of(context, rootNavigator: true);
    final rotaEhRaiz = ModalRoute.of(context)?.isFirst == true;
    MainNavigationController.ocultarBarra.value = false;
    selecionarDestino();
    if (rotaEhRaiz) {
      navigator.pushReplacement(
        MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      );
    } else {
      navigator.popUntil((rota) => rota.isFirst);
    }
  }

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  final authStorage = AuthStorage();
  final apiService = ApiService();

  int currentIndex = 0;
  bool logado = false;

  @override
  void initState() {
    super.initState();
    carregarBadgeCarrinho();
    carregarBadgeCarteira();
    _carregarSessao();

    CarteiraBadgeNotifier.refresh.addListener(carregarBadgeCarteira);
    _verificarLinkProdutoCompartilhado();
    retomarApplePayStripe();
    _verificarRetornoPagamentoWeb();
    _iniciarDeepLinksAndroid();
  }

  Widget _barraNavegacao(Widget? telaInterna) {
    final carrinhoAberto =
        telaInterna is CarrinhoLojasScreen || telaInterna is CarrinhoScreen;
    final carteiraAberta =
        telaInterna is CarteiraScreen ||
        telaInterna is CarteiraIngressosScreen ||
        telaInterna is CarteiraLojaScreen;
    final coraAtiva = telaInterna is AtendimentoCoraScreen;
    final carteiraDaLoja =
        telaInterna is CarteiraScreen && telaInterna.lojaSelecionadaId != null;
    final carrinhoDaLoja = telaInterna is CarrinhoScreen;
    final exibirQuantidadeDaLoja =
        telaInterna is DetalheLojaScreen ||
        telaInterna is AgendaEventosScreen ||
        telaInterna is ProdutosLojaScreen ||
        telaInterna is DetalheEventoScreen ||
        carteiraDaLoja ||
        carrinhoDaLoja;
    final abaSelecionada = coraAtiva
        ? 3
        : carteiraAberta
        ? 2
        : carrinhoAberto
        ? 1
        : currentIndex;
    return ClubbarNavigationBar(
      abaSelecionada: abaSelecionada,
      mostrarQuantidadeDaLoja: exibirQuantidadeDaLoja,
      onHome: () => _aoTocarNaAba(0),
      onCarteira: () => switch (telaInterna) {
        DetalheLojaScreen(:final loja) ||
        AgendaEventosScreen(:final loja) ||
        ProdutosLojaScreen(:final loja) ||
        DetalheEventoScreen(:final loja) => _abrirCarteiraDaLoja(loja),
        _ => _aoTocarNaAba(2),
      },
      onCora: () => MainNavigationController.abrirTela(
        const AtendimentoCoraScreen(),
      ),
    );
  }

  Future<void> _aoTocarNaAba(int index) async {
    if (index == currentIndex) {
      MainNavigationController.limparTelasInternas();
      return;
    }

    final navegacaoAutorizada = await _selecionarAba(index);

    if (!mounted || !navegacaoAutorizada) return;

    MainNavigationController.limparTelasInternas();
    MainNavigationController.abaIndex.value = index;
  }

  Future<void> _abrirCarteiraDaLoja(Loja loja) async {
    final logado = await _estaLogado();
    if (!mounted) return;

    if (!logado) {
      AppSnackBar.aviso(context, 'Faça login para acessar sua carteira');
      return;
    }

    MainNavigationController.abrirTela(
      CarteiraScreen(
        lojaSelecionadaId: loja.id,
        nomeLojaSelecionada: loja.nome,
        abrirItensDaLojaDiretamente: true,
        onVoltarDaLoja: () =>
            MainNavigationController.abrirTela(DetalheLojaScreen(loja: loja)),
      ),
    );
  }

  Widget _buildPage() {
    switch (currentIndex) {
      case 0:
        return const HomeScreen();
      case 1:
        return const CarrinhoLojasScreen();
      case 2:
        return const CarteiraScreen();
      default:
        return const HomeScreen();
    }
  }

  Future<void> _carregarSessao() async {
    final token = await authStorage.obterToken();
    if (!mounted) return;
    setState(() {
      logado = token != null && token.isNotEmpty;
    });
    if (logado) {
      unawaited(_reconciliarPagamentosPendentes());
    }
  }

  Future<void> _reconciliarPagamentosPendentes() async {
    final confirmados = <dynamic>[];

    Future<void> conciliar(
      Future<Map<String, dynamic>> Function() executar,
    ) async {
      try {
        final resultado = await executar();
        confirmados.addAll(
          resultado['pagamentos_confirmados'] as List? ?? const [],
        );
      } catch (_) {
        // Os provedores são independentes. Uma indisponibilidade pontual de
        // um deles não pode impedir a reconciliação do outro.
      }
    }

    await conciliar(apiService.reconciliarPagamentosPendentesAsaas);
    await conciliar(apiService.reconciliarPagamentosPendentesMercadoPago);
    if (confirmados.isEmpty) return;

    try {
      await carregarBadgeCarrinho();
      await carregarBadgeCarteira();
      if (mounted) {
        AppSnackBar.sucesso(
          context,
          confirmados.length == 1
              ? 'Seu pagamento pendente foi confirmado.'
              : '${confirmados.length} pagamentos pendentes foram confirmados.',
        );
      }
    } catch (_) {
      // A venda já foi conciliada; falhas ao atualizar os badges não mudam
      // seu status e serão corrigidas na próxima abertura do aplicativo.
    }
  }

  Future<bool> _estaLogado() async {
    final token = await authStorage.obterToken();
    return token != null && token.isNotEmpty;
  }

  Future<void> _iniciarDeepLinksAndroid() async {
    if (kIsWeb) return;

    final initialUri = await DeepLinkService.instance.getInitialLink();

    if (initialUri != null) {
      _abrirLinkCompartilhado(initialUri, limparUrl: false);
    }

    DeepLinkService.instance.start((uri) {
      _abrirLinkCompartilhado(uri, limparUrl: false);
    });
  }

  void _abrirLinkCompartilhado(Uri uri, {required bool limparUrl}) {
    final produtoIdTexto = uri.queryParameters['produto_id'];
    final eventoId = int.tryParse(uri.queryParameters['evento_id'] ?? '');
    final lojaId = int.tryParse(uri.queryParameters['loja_id'] ?? '');
    final produtoId = int.tryParse(produtoIdTexto ?? '');
    final abrirCardapio = uri.queryParameters['cardapio'] == '1';

    if (produtoId == null && eventoId == null && lojaId == null) return;

    if (!mounted) return;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (produtoId != null) {
          if (lojaId == null || lojaId <= 0) {
            if (mounted) {
              AppSnackBar.erro(
                context,
                'O link do produto não informa a loja.',
              );
            }
            return;
          }
          MainNavigationController.abrirTela(
            ProdutoCompartilhadoScreen(produtoId: produtoId, lojaId: lojaId),
          );
          return;
        }

        if (lojaId == null) return;
        final loja = await apiService.buscarDadosLoja(lojaId);
        if (!mounted) return;

        MainNavigationController.abrirTela(
          eventoId != null && abrirCardapio
              ? ProdutosLojaScreen(loja: loja, eventoId: eventoId)
              : eventoId != null
              ? DetalheEventoScreen(eventoId: eventoId, loja: loja)
              : abrirCardapio
              ? ProdutosLojaScreen(loja: loja)
              : DetalheLojaScreen(loja: loja),
        );
      } catch (e) {
        if (mounted) {
          AppSnackBar.erro(
            context,
            'Não foi possível abrir o link compartilhado.',
          );
        }
      } finally {
        if (limparUrl) {
          limparUrlWeb();
        }
      }
    });
  }

  Future<void> _verificarRetornoPagamentoWeb() async {
    if (!kIsWeb) return;

    final checkoutId = Uri.base.queryParameters['checkout_id'];
    final referenciaMercadoPago = Uri.base.queryParameters['referencia'];
    final retorno = Uri.base.queryParameters['pagamento'];
    if (retorno == 'stripe_apple_pay') {
      final referencia = Uri.base.queryParameters['referencia'];
      if (referencia != null && referencia.isNotEmpty) {
        await _abrirCompraApplePayStripe(referencia);
      }
      return;
    }
    final retornoMercadoPago = retorno == 'mercado_pago';
    final retornoAsaas = checkoutId != null && checkoutId.isNotEmpty;
    if (retorno == null ||
        (!retornoAsaas &&
            !(retornoMercadoPago &&
                referenciaMercadoPago != null &&
                referenciaMercadoPago.isNotEmpty))) {
      return;
    }
    limparUrlWeb();

    try {
      final api = ApiService();

      final response = retornoMercadoPago
          ? await api.consultarCheckoutMercadoPagoPorReferencia(
              referencia: referenciaMercadoPago!,
            )
          : await api.consultarCheckoutAsaas(checkoutId: checkoutId!);

      final status = (response['status'] ?? '').toString().toUpperCase();
      final compraDeIngresso =
          (response['tipo_compra'] ?? '').toString().toUpperCase() ==
          'INGRESSO';

      final clienteId = await AuthStorage().obterClienteId();

      if (clienteId != null && clienteId > 0) {
        final totalCarrinho = await api.buscarQuantidadeCarrinho(
          clienteId: clienteId,
        );

        CartBadgeNotifier.atualizar(totalCarrinho);
        CarteiraBadgeNotifier.atualizar();
      }

      Loja? lojaDestino;
      final lojaId = int.tryParse('${response['loja_id'] ?? ''}');
      if (status == 'PAGO' && lojaId != null && lojaId > 0) {
        try {
          lojaDestino = await api.buscarDadosLoja(lojaId);
        } catch (erro) {
          debugPrint('Não foi possível carregar a loja do pagamento: $erro');
        }
      }

      if (!mounted) return;

      if (status == 'PAGO') {
        // O Mercado Pago conclui no seu próprio ambiente. Quando a pessoa
        // retorna ao Clubbar, exibimos uma confirmação explícita para que ela
        // saiba que a compra foi registrada e onde encontrar o QR Code.
        MainNavigationController.limparTelasInternas();
        MainNavigationController.abrirTela(
          PagamentoSucessoScreen(
            tituloSucesso: 'Pagamento realizado com sucesso',
            descricaoSucesso: 'Seu produto já está disponível na Carteira.\nO QR Code também será enviado por e-mail.',
            lojaDestino: lojaDestino,
            oferecerCardapio: compraDeIngresso,
          ),
        );
      } else {
        if (!compraDeIngresso) {
          MainNavigationController.irParaCarrinho();
        }
        AppSnackBar.erro(
          context,
          compraDeIngresso ? 'Pagamento do ingresso não confirmado.' : 'Pagamento não confirmado. Os produtos selecionados foram mantidos.',
        );
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          'Não foi possível confirmar o retorno do pagamento.',
        );
      }
    }
  }

  Future<void> _abrirCompraApplePayStripe(String referencia) async {
    try {
      final resultado = await apiService
          .consultarRetornoApplePayStripe(referencia: referencia)
          .timeout(const Duration(seconds: 10));
      if (resultado['status'] != 'PAGO') return;

      Loja? loja;
      final lojaId = int.tryParse('${resultado['loja_id']}');
      if (lojaId != null && lojaId > 0) {
        try {
          loja = await apiService
              .buscarDadosLoja(lojaId)
              .timeout(const Duration(seconds: 4));
        } catch (erro) {
          debugPrint('Não foi possível carregar a loja do Apple Pay: $erro');
        }
      }
      if (!mounted) return;

      limparUrlWeb();
      MainNavigationController.limparTelasInternas();
      MainNavigationController.abrirTela(
        PagamentoSucessoScreen(
          lojaDestino: loja,
          cashbackGerado:
              double.tryParse('${resultado['cashback_gerado'] ?? 0}') ?? 0,
        ),
      );
    } catch (_) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          'Não foi possível abrir a confirmação do Apple Pay. Confira a sua Carteira.',
        );
      }
    }
  }

  Future<void> carregarBadgeCarrinho() async {
    try {
      final clienteId = await authStorage.obterClienteId();

      if (clienteId == null || clienteId == 0) {
        CartBadgeNotifier.limpar();
        return;
      }

      final total = await apiService.buscarQuantidadeCarrinho(
        clienteId: clienteId,
      );

      CartBadgeNotifier.atualizar(total);
    } catch (_) {
      CartBadgeNotifier.limpar();
    }
  }

  Future<void> carregarBadgeCarteira() async {
    try {
      final clienteId = await authStorage.obterClienteId();

      if (clienteId == null || clienteId == 0) {
        if (!mounted) return;
        CarteiraBadgeNotifier.quantidadeTotal.value = 0;
        return;
      }

      final total = await apiService.buscarQuantidadeCarteira(
        clienteId: clienteId,
      );

      if (!mounted) return;

      CarteiraBadgeNotifier.quantidadeTotal.value = total;
    } catch (_) {
      if (!mounted) return;
      CarteiraBadgeNotifier.quantidadeTotal.value = 0;
    }
  }

  Future<void> _verificarLinkProdutoCompartilhado() async {
    if (!kIsWeb) return;

    _abrirLinkCompartilhado(Uri.base, limparUrl: true);
  }

  @override
  void dispose() {
    CarteiraBadgeNotifier.refresh.removeListener(carregarBadgeCarteira);
    DeepLinkService.instance.dispose();
    super.dispose();
  }

  Future<bool> _selecionarAba(int index) async {
    final exigeLogin = index == 1 || index == 2;

    if (exigeLogin) {
      final logado = await _estaLogado();

      if (!logado) {
        if (!mounted) return false;

        String mensagem = 'Faça login para continuar';

        if (index == 1) {
          mensagem = 'Faça login para acessar sua compra';
        } else if (index == 2) {
          mensagem = 'Faça login para acessar sua carteira';
        }
        AppSnackBar.info(context, mensagem);
        return false;
      }
    }

    if (!mounted) return false;

    setState(() {
      currentIndex = index;
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: MainNavigationController.abaIndex,
      builder: (context, abaAtual, _) {
        currentIndex = abaAtual;

        return ValueListenableBuilder<Widget?>(
          valueListenable: MainNavigationController.telaInterna,
          builder: (context, telaInterna, _) {
            final manterNavegacaoVisivel =
                telaInterna == null ||
                telaInterna is PerfilScreen ||
                telaInterna is AtendimentoCoraScreen ||
                telaInterna is DetalheLojaScreen ||
                telaInterna is DetalheEventoScreen ||
                telaInterna is AgendaEventosScreen ||
                telaInterna is ProdutosLojaScreen ||
                telaInterna is CarrinhoScreen ||
                telaInterna is CortesiasDisponiveisScreen ||
                (telaInterna is PagamentoSucessoScreen &&
                    !telaInterna.sucesso) ||
                telaInterna is CarteiraScreen ||
                telaInterna is CarteiraFichasLojaScreen ||
                telaInterna is CarteiraLojaScreen ||
                telaInterna is CarteiraIngressosScreen;

            return Scaffold(
              body: PopScope(
                canPop: telaInterna == null && currentIndex == 0,
                onPopInvokedWithResult: (didPop, _) {
                  // Carteira e evento tratam seu próprio histórico de telas.
                  if (!didPop &&
                      telaInterna is! CarteiraIngressosScreen &&
                      telaInterna is! DetalheEventoScreen) {
                    if (telaInterna is DetalheLojaScreen) {
                      MainNavigationController.irParaHome();
                    } else if (telaInterna != null) {
                      MainNavigationController.fecharTelaInterna();
                    } else {
                      MainNavigationController.irParaHome();
                    }
                  }
                },
                child: telaInterna ?? _buildPage(),
              ),
              bottomNavigationBar: ValueListenableBuilder<bool>(
                valueListenable: MainNavigationController.ocultarBarra,
                builder: (context, ocultarBarra, _) =>
                    manterNavegacaoVisivel &&
                        (!ocultarBarra ||
                            (telaInterna is PagamentoSucessoScreen &&
                                !telaInterna.sucesso))
                    ? _barraNavegacao(telaInterna)
                    : const SizedBox.shrink(),
              ),
            );
          },
        );
      },
    );
  }
}
