import 'package:material_ui/material_ui.dart';

import '../../models/carrinho_item.dart';
import '../../models/loja.dart';
import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../../services/cart_badge_notifier.dart';
import '../../services/main_navigation_controller.dart';
import '../../utils/app_snackbar.dart';
import '../../utils/value_formatters.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../widgets/clubbar_navigation_bar.dart';
import '../atendimento_cora/atendimento_cora_screen.dart';
import '../main/main_navigation_screen.dart';
import '../pagamento/escolha_pagamento_screen.dart';
import '../pagamento/pagamento_sucesso_screen.dart';
import '../perfil/perfil_screen.dart';
import '../produtos_loja/produtos_loja_screen.dart';

class ItemCarrinhoAgrupado {
  final int itCarrinhoId;
  final int produtoId;
  final int? cardapioItemId;
  final int? campanhaId;
  final int? grupoItemId;
  final int? beneficioResgateId;
  final String? tipoCampanha;
  final String? nomeBrinde;
  final int? produtoBrindeId;
  final int? quantidadePacote;
  final double? valorPacote;
  final String nome;
  final String observacao;
  final String fotoUrl;
  final double valorEconomia;
  final double precoOriginal;
  final double precoFinal;
  final bool descontoAtivo;
  final String tipodesconto;
  final double vrdesconto;
  final int quantidade;
  final String nmparticipante;
  final String cpfparticipante;
  final String idtipoproduto;

  ItemCarrinhoAgrupado({
    required this.itCarrinhoId,
    required this.produtoId,
    this.cardapioItemId,
    this.campanhaId,
    this.grupoItemId,
    this.beneficioResgateId,
    this.tipoCampanha,
    this.nomeBrinde,
    this.produtoBrindeId,
    this.quantidadePacote,
    this.valorPacote,
    required this.nome,
    required this.observacao,
    required this.fotoUrl,
    this.valorEconomia = 0,
    required this.precoOriginal,
    required this.precoFinal,
    required this.descontoAtivo,
    required this.tipodesconto,
    required this.vrdesconto,
    required this.quantidade,
    required this.nmparticipante,
    required this.cpfparticipante,
    required this.idtipoproduto,
  });

  double get subtotal => precoFinal * quantidade;
}

class CarrinhoScreen extends StatelessWidget {
  final Loja loja;
  final bool abertaNaNavegacaoPrincipal;

  const CarrinhoScreen({
    super.key,
    required this.loja,
    this.abertaNaNavegacaoPrincipal = false,
  });

  @override
  Widget build(BuildContext context) {
    return ScaffoldMessenger(
      child: _CarrinhoDaLoja(
        loja: loja,
        abertaNaNavegacaoPrincipal: abertaNaNavegacaoPrincipal,
      ),
    );
  }
}

class _CarrinhoDaLoja extends StatefulWidget {
  final Loja loja;
  final bool abertaNaNavegacaoPrincipal;

  const _CarrinhoDaLoja({
    required this.loja,
    required this.abertaNaNavegacaoPrincipal,
  });

  @override
  State<_CarrinhoDaLoja> createState() => _CarrinhoScreenState();
}

class _CarrinhoScreenState extends State<_CarrinhoDaLoja> {
  final apiService = ApiService();
  final authStorage = AuthStorage();

  bool carregando = true;
  String? erro;
  int? clienteId;
  int? carrinhoId;
  bool alterandoQuantidade = false;
  bool abrindoPagamento = false;
  bool resgatandoCortesia = false;
  bool verificandoPrecos = false;
  bool confirmandoPrecos = false;
  List<Map<String, dynamic>> precosPendentes = [];
  List<ItemCarrinho> itensCarrinho = [];

  @override
  void initState() {
    super.initState();
    carregarCarrinho();
  }

  void _mostrarSucessoDaCompra(String mensagem) {
    AppSnackBar.sucessoNoMessenger(
      ScaffoldMessenger.of(context),
      mensagem,
      duracao: const Duration(seconds: 2),
    );
  }

  List<ItemCarrinhoAgrupado> get itensAgrupados {
    final Map<String, ItemCarrinhoAgrupado> mapa = {};

    for (final item in itensCarrinho) {
      final obs = item.observacao.trim();
      final nome = item.nmparticipante.trim();
      final cpf = item.cpfparticipante.trim();

      final chave =
          '${item.produtoId}__${item.cardapioItemId ?? 'sem-cardapio'}__'
          '${item.campanhaId ?? 'sem-campanha'}__${item.grupoItemId ?? 'sem-grupo'}__${item.beneficioResgateId ?? 'sem-premio'}__${item.produtoBrindeId ?? 'sem-brinde'}__'
          '${obs.toLowerCase()}__'
          '${nome.toLowerCase()}__${cpf.toLowerCase()}';

      if (mapa.containsKey(chave)) {
        final atual = mapa[chave]!;

        mapa[chave] = ItemCarrinhoAgrupado(
          itCarrinhoId: atual.itCarrinhoId,
          produtoId: atual.produtoId,
          cardapioItemId: atual.cardapioItemId,
          campanhaId: atual.campanhaId,
          grupoItemId: atual.grupoItemId,
          beneficioResgateId: atual.beneficioResgateId,
          tipoCampanha: atual.tipoCampanha,
          nomeBrinde: atual.nomeBrinde,
          produtoBrindeId: atual.produtoBrindeId,
          quantidadePacote: atual.quantidadePacote,
          valorPacote: atual.valorPacote,
          nome: atual.nome,
          observacao: atual.observacao,
          fotoUrl: atual.fotoUrl,
          valorEconomia: atual.valorEconomia + item.valorEconomia,
          precoOriginal: atual.precoOriginal,
          precoFinal: atual.precoFinal,
          descontoAtivo: atual.descontoAtivo,
          tipodesconto: atual.tipodesconto,
          vrdesconto: atual.vrdesconto,
          quantidade: atual.quantidade + item.quantidade,
          nmparticipante: atual.nmparticipante,
          cpfparticipante: atual.cpfparticipante,
          idtipoproduto: atual.idtipoproduto,
        );
      } else {
        mapa[chave] = ItemCarrinhoAgrupado(
          itCarrinhoId: item.itCarrinhoId,
          produtoId: item.produtoId,
          cardapioItemId: item.cardapioItemId,
          campanhaId: item.campanhaId,
          grupoItemId: item.grupoItemId,
          beneficioResgateId: item.beneficioResgateId,
          tipoCampanha: item.tipoCampanha,
          nomeBrinde: item.nomeBrinde,
          produtoBrindeId: item.produtoBrindeId,
          quantidadePacote: item.quantidadePacote,
          valorPacote: item.valorPacote,
          nome: item.nome,
          observacao: obs,
          fotoUrl: item.fotoUrl,
          valorEconomia: item.valorEconomia,
          precoOriginal: item.precoOriginal,
          precoFinal: item.precoFinal,
          descontoAtivo: item.descontoAtivo,
          tipodesconto: item.tipodesconto,
          vrdesconto: item.vrdesconto,
          quantidade: item.quantidade,
          nmparticipante: item.nmparticipante,
          cpfparticipante: item.cpfparticipante,
          idtipoproduto: item.idtipoproduto.trim().toUpperCase(),
        );
      }
    }

    return mapa.values.toList();
  }

  double get total {
    return itensAgrupados.fold<double>(0, (soma, item) => soma + item.subtotal);
  }

  double get totalProdutos {
    double total = 0;

    for (final item in itensCarrinho) {
      if (item.idtipoproduto == 'P') {
        total += item.precoFinal * item.quantidade;
      }
    }

    return total;
  }

  double get totalIngressos {
    double total = 0;

    for (final item in itensCarrinho) {
      if (item.idtipoproduto == 'I') {
        total += item.precoFinal * item.quantidade;
      }
    }

    return total;
  }

  Future<void> _atualizarCarrinhoEBadge() async {
    await carregarCarrinho();

    if (clienteId == null || clienteId == 0) return;

    final quantidade = await apiService.buscarQuantidadeCarrinho(
      clienteId: clienteId!,
    );

    CartBadgeNotifier.atualizar(quantidade);
  }

  Future<void> aumentarQuantidade(ItemCarrinhoAgrupado item) async {
    if (alterandoQuantidade) return;

    if (item.idtipoproduto == 'I') {
      AppSnackBar.aviso(
        context,
        'Para adicionar outro ingresso, informe os dados do novo participante.',
      );
      return;
    }

    if (clienteId == null || clienteId == 0) {
      AppSnackBar.erro(context, 'Cliente não identificado.');
      return;
    }

    setState(() {
      alterandoQuantidade = true;
    });

    try {
      await apiService.adicionarAoCarrinho(
        clienteId: clienteId!,
        organizacaoId: widget.loja.organizacaoId,
        lojaId: widget.loja.id,
        produtoId: item.produtoId,
        cardapioItemId: item.cardapioItemId,
        campanhaId: item.campanhaId,
        grupoItemId: item.grupoItemId,
        quantidade: 1,
        observacao: item.observacao,
      );

      await _atualizarCarrinhoEBadge();

      if (!mounted) return;

      _mostrarSucessoDaCompra('Quantidade de "${item.nome}" aumentada.');
    } catch (e) {
      if (!mounted) return;

      AppSnackBar.erro(context, apiService.mensagemErroAmigavel(e));
    } finally {
      if (mounted) {
        setState(() {
          alterandoQuantidade = false;
        });
      }
    }
  }

  Future<void> carregarCarrinho() async {
    setState(() {
      carregando = true;
      erro = null;
    });

    try {
      clienteId = await authStorage.obterClienteId();

      if (clienteId == null || clienteId == 0) {
        throw Exception('Cliente não identificado. Faça login novamente.');
      }

      final data = await apiService.buscarCarrinho(
        clienteId: clienteId!,
        organizacaoId: widget.loja.organizacaoId,
        lojaId: widget.loja.id,
      );
      if (!mounted) return;

      carrinhoId = data['carrinho_id'] as int? ?? 0;

      final lista = (data['itens'] as List? ?? [])
          .map((e) => ItemCarrinho.fromJson(e as Map<String, dynamic>))
          .toList();

      final precosAtualizados = (data['precos_atualizados'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map)).toList();

      setState(() {
        itensCarrinho = lista;
        precosPendentes = precosAtualizados;
        carregando = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        erro = apiService.mensagemErroAmigavel(e);
        itensCarrinho = [];
        carregando = false;
      });
    }
  }

  Future<void> _confirmarPrecos() async {
    if (confirmandoPrecos || carrinhoId == null || clienteId == null) return;
    setState(() => confirmandoPrecos = true);
    try {
      await apiService.revisarPrecosCarrinho(carrinhoId: carrinhoId!,
          clienteId: clienteId!, itens: precosPendentes);
      await carregarCarrinho();
    } catch (e) {
      await carregarCarrinho();
      if (mounted) AppSnackBar.aviso(context, apiService.mensagemErroAmigavel(e));
    } finally {
      if (mounted) setState(() => confirmandoPrecos = false);
    }
  }

  Future<void> diminuirQuantidade(ItemCarrinhoAgrupado item) async {
    if (alterandoQuantidade) return;

    if (carrinhoId == null || carrinhoId == 0) {
      AppSnackBar.erro(context, 'Não foi possível remover o produto da compra.');
      return;
    }

    setState(() {
      alterandoQuantidade = true;
    });

    try {
      await apiService.removerItemCarrinho(
        carrinhoId: carrinhoId!,
        produtoId: item.produtoId,
        cardapioItemId: item.cardapioItemId,
        campanhaId: item.campanhaId,
        grupoItemId: item.grupoItemId,
        beneficioResgateId: item.beneficioResgateId,
        produtoBrindeId: item.produtoBrindeId,
        observacao: item.observacao,
      );

      await _atualizarCarrinhoEBadge();

      if (!mounted) return;

      _mostrarSucessoDaCompra(
        item.quantidade > 1
            ? 'Quantidade de "${item.nome}" diminuída.'
            : '"${item.nome}" removido da compra.',
      );
    } catch (e) {
      if (!mounted) return;

      AppSnackBar.erro(context, apiService.mensagemErroAmigavel(e));
    } finally {
      if (mounted) {
        setState(() {
          alterandoQuantidade = false;
        });
      }
    }
  }

  Future<void> removerItemCompleto(ItemCarrinhoAgrupado item) async {
    if (alterandoQuantidade) return;

    final idCarrinho = carrinhoId;
    if (idCarrinho == null || idCarrinho == 0) {
      AppSnackBar.erro(context, 'Não foi possível remover o produto da compra.');
      return;
    }

    setState(() {
      alterandoQuantidade = true;
    });

    try {
      try {
        for (var i = 0; i < item.quantidade; i++) {
          await apiService.removerItemCarrinho(
            carrinhoId: idCarrinho,
            produtoId: item.produtoId,
            cardapioItemId: item.cardapioItemId,
            campanhaId: item.campanhaId,
            grupoItemId: item.grupoItemId,
            beneficioResgateId: item.beneficioResgateId,
            produtoBrindeId: item.produtoBrindeId,
            observacao: item.observacao,
          );
        }
      } finally {
        if (mounted) await _atualizarCarrinhoEBadge();
      }

      if (!mounted) return;

      _mostrarSucessoDaCompra('"${item.nome}" removido da compra.');
    } catch (e) {
      if (!mounted) return;

      AppSnackBar.erro(context, apiService.mensagemErroAmigavel(e));
    } finally {
      if (mounted) {
        setState(() {
          alterandoQuantidade = false;
        });
      }
    }
  }

  Widget _controleQuantidade(ItemCarrinhoAgrupado item) {
    final ehCortesia = item.precoFinal <= 0;
    final ehPacote = item.tipoCampanha == 'PACOTE';
    final permiteAumentar = item.idtipoproduto != 'I' && !ehCortesia && item.beneficioResgateId == null;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Diminuir quantidade',
                onPressed: alterandoQuantidade
                    ? null
                    : () => diminuirQuantidade(item),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.remove_rounded, size: 19),
              ),
              Text(
                ehPacote
                    ? '${item.quantidade} ${item.quantidade == 1 ? 'pacote' : 'pacotes'}'
                    : '${item.quantidade}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              IconButton(
                tooltip: permiteAumentar
                    ? (ehPacote
                          ? 'Adicionar outro pacote'
                          : 'Aumentar quantidade')
                    : item.beneficioResgateId != null
                    ? 'Benefício válido para uma unidade'
                    : ehCortesia
                    ? 'Cortesia limitada a 1 unidade por transação'
                    : 'Adicione outro ingresso pela agenda',
                onPressed: alterandoQuantidade || !permiteAumentar
                    ? null
                    : () => aumentarQuantidade(item),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.add_rounded, size: 19),
              ),
            ],
          ),
        ),

      ],
    );
  }

  Future<void> abrirEscolhaPagamento() async {
    if (abrindoPagamento || alterandoQuantidade || resgatandoCortesia || verificandoPrecos) return;
    setState(() => verificandoPrecos = true);
    try {
      await carregarCarrinho();
    } finally {
      if (mounted) setState(() => verificandoPrecos = false);
    }
    if (!mounted || erro != null || precosPendentes.isNotEmpty) return;
    if (itensCarrinho.isEmpty) {
      AppSnackBar.aviso(context, 'Você ainda não selecionou produtos.');
      return;
    }

    if (itensCarrinho.any(
      (item) => item.idtipoproduto.trim().toUpperCase() == 'I',
    )) {
      AppSnackBar.erro(
        context,
        'Ingressos não podem ser pagos junto com produtos.',
      );
      return;
    }

    if (total <= 0) {
      await _resgatarCortesia();
      return;
    }
    setState(() => abrindoPagamento = true);
    try {
      final totalProdutos = itensCarrinho.fold<double>(0, (soma, item) => soma + item.precoFinal * item.quantidade);
      final lojaAtualizada = await apiService.buscarDadosLoja(widget.loja.id);

      if (!mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EscolhaPagamentoScreen(
            loja: lojaAtualizada,
            totalProdutos: totalProdutos,
          ),
        ),
      );
      if (mounted) await carregarCarrinho();
    } catch (e) {
      if (!mounted) return;

      AppSnackBar.erro(
        context,
        apiService.mensagemErroAmigavel(e),
      );
    } finally {
      if (mounted) setState(() => abrindoPagamento = false);
    }
  }

  Future<void> _resgatarCortesia() async {
    if (resgatandoCortesia) return;
    if (clienteId == null || clienteId == 0) {
      AppSnackBar.erro(context, 'Cliente não identificado.');
      return;
    }

    final nomeProduto = itensCarrinho.length == 1
        ? itensCarrinho.single.nome
        : null;
    setState(() => resgatandoCortesia = true);
    try {
      await apiService.resgatarCortesiaCarrinho(
        clienteId: clienteId!,
        organizacaoId: widget.loja.organizacaoId,
        lojaId: widget.loja.id,
      );
      final quantidade = await apiService.buscarQuantidadeCarrinho(
        clienteId: clienteId!,
      );
      CartBadgeNotifier.atualizar(quantidade);

      if (!mounted) return;
      PagamentoSucessoScreen.abrirResgate(
        context,
        tela: PagamentoSucessoScreen(
          resgateCortesia: true,
          produtoResgatado: nomeProduto,
          lojaDestino: widget.loja,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.erro(context, apiService.mensagemErroAmigavel(e));
    } finally {
      if (mounted) setState(() => resgatandoCortesia = false);
    }
  }

  Widget _imagemProduto(String url, {bool ingresso = false}) {
    if (url.isEmpty) {
      return Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          ingresso
              ? Icons.confirmation_number_rounded
              : Icons.shopping_bag_outlined,
          color: ingresso ? Colors.deepPurple : Colors.amber.shade800,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        url,
        width: 40,
        height: 40,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.amber.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.image_not_supported, color: Colors.amber.shade800),
        ),
      ),
    );
  }

  Widget _itemCarrinho(ItemCarrinhoAgrupado item) {
    final bool temDesconto = item.descontoAtivo;
    final bool ehIngresso = item.idtipoproduto == 'I';
    final bool ehCortesia = !ehIngresso && item.precoFinal <= 0;

    final String seloDesconto = item.tipodesconto.toUpperCase() == 'PERCENTUAL'
        ? '${item.vrdesconto.toStringAsFixed(0)}% OFF'
        : 'R\$ ${item.vrdesconto.toStringAsFixed(2)} OFF';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: ehIngresso ? const Color(0xFFF7F3FF) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: ehIngresso
              ? BorderSide(color: Colors.deepPurple.shade200, width: 1.5)
              : BorderSide.none,
        ),
        elevation: 2,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _imagemProduto(item.fotoUrl, ingresso: ehIngresso),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (ehIngresso)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.deepPurple,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.confirmation_number_rounded,
                                  color: Colors.white,
                                  size: 15,
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'INGRESSO',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.7,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (ehCortesia)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(color: Colors.green.shade300),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.card_giftcard_rounded,
                                  color: Colors.green.shade700,
                                  size: 15,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Cortesia',
                                  style: TextStyle(
                                    color: Colors.green.shade800,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (temDesconto)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              seloDesconto,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        Text(
                          item.nome,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (item.tipoCampanha == 'COMPRE_GANHE' && item.nomeBrinde != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            '+ ${item.nomeBrinde} de brinde',
                            style: TextStyle(color: Colors.green.shade700, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                        if (item.valorEconomia > 0) ...[
                          const SizedBox(height: 4),
                          ClipPath(
                            clipper: _EtiquetaDescontoClipper(),
                            child: Container(
                              color: Colors.red.shade700,
                              padding: const EdgeInsets.fromLTRB(7, 3, 13, 3),
                              child: Text(
                                'Economizou ${ValueFormatters.moeda(item.valorEconomia)}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (item.nmparticipante.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: ehIngresso
                                  ? Colors.deepPurple.withValues(alpha: 0.08)
                                  : Colors.blue.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: ehIngresso
                                  ? Border.all(
                                      color: Colors.deepPurple.shade100,
                                    )
                                  : null,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Participante: ${item.nmparticipante}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                if (item.cpfparticipante.isNotEmpty)
                                  Text(
                                    'CPF: ${item.cpfparticipante}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Remover item',
                    onPressed: alterandoQuantidade
                        ? null
                        : () => removerItemCompleto(item),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.red,
                      size: 20,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (temDesconto) ...[
                        Text(
                          ValueFormatters.moeda(item.precoOriginal),
                          style: const TextStyle(
                            fontWeight: FontWeight.w500,
                            fontSize: 13,
                            color: Colors.grey,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          ValueFormatters.moeda(item.precoFinal),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: Colors.green,
                          ),
                        ),
                      ] else
                        Text(
                          ValueFormatters.moeda(item.precoFinal),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),

                    ],
                  ),
                    _controleQuantidade(item),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Subtotal',
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                        ),
                        Text(
                          ValueFormatters.moeda(item.subtotal),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

            ],
          ),
        ),
      ),
    );
  }

  Widget _estadoVazio() {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 64,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 14),
          const Text(
            'Você ainda não selecionou produtos',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Adicione produtos para continuar.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade700, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _erroWidget() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.cloud_off, size: 56),
            const SizedBox(height: 14),
            Text(
              erro ?? 'Erro ao carregar sua compra',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: carregarCarrinho,
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _botaoPagar() {
    final ehSomenteCortesia = total <= 0;
    return SizedBox(
      height: 42,
      child: ElevatedButton(
        onPressed: abrindoPagamento || alterandoQuantidade || resgatandoCortesia || verificandoPrecos || precosPendentes.isNotEmpty
            ? null
            : abrirEscolhaPagamento,
        style: ElevatedButton.styleFrom(
          backgroundColor: ehSomenteCortesia ? Colors.green : Colors.black,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: Text(
          ehSomenteCortesia ? 'Resgatar cortesia' : 'Escolher forma de pagamento',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _resumoCompra() {
    final totalItens = itensAgrupados.fold<int>(
      0,
      (soma, item) => soma + item.quantidade,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Minha compra',
                  style: TextStyle(
                    color: Colors.blue.shade700,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  totalItens == 1 ? '1 produto' : '$totalItens produtos',
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              ValueFormatters.moeda(total),
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  void _abrirPerfil() {
    if (abrindoPagamento || resgatandoCortesia) return;
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const PerfilScreen()),
    );
  }

  void _irParaNavegacaoPrincipal(VoidCallback selecionarDestino) {
    if (abrindoPagamento || resgatandoCortesia) return;
    MainNavigationScreen.retornarComDestino(context, selecionarDestino);
  }

  Future<void> _abrirCarteiraPelaBarra() async {
    final logado = await authStorage.estaLogado();
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (!logado) {
      AppSnackBar.aviso(context, 'Faça login para acessar sua carteira');
      return;
    }
    _irParaNavegacaoPrincipal(MainNavigationController.irParaCarteira);
  }

  @override
  Widget build(BuildContext context) {
    final vazio = itensAgrupados.isEmpty;
    final usaBarraPrincipal =
        context.findAncestorWidgetOfExactType<MainNavigationScreen>() != null;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      appBar: ClubbarAppBar(
        titulo: widget.loja.nome,
        tituloAlinhadoEsquerda: true,
        mostrarVoltar: true,
        usarIconePerfilNoLogin: true,
        larguraMaximaNomeSessao:
            (MediaQuery.sizeOf(context).width * 0.34).clamp(80.0, 160.0),
        onPerfilTap: usaBarraPrincipal ? null : _abrirPerfil,
        onVoltar: widget.abertaNaNavegacaoPrincipal
            ? MainNavigationController.fecharTelaInterna
            : null,
      ),

      body: carregando
          ? const Center(child: CircularProgressIndicator())
          : erro != null
          ? _erroWidget()
          : IgnorePointer(
              ignoring: abrindoPagamento || resgatandoCortesia,
              child: Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: carregarCarrinho,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                      children: [
                        _resumoCompra(),
                        if (vazio)
                          _estadoVazio()
                        else ...[
                          if (precosPendentes.isNotEmpty)
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(color: Colors.amber.shade50,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.amber.shade700)),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                const Text('Preços atualizados', style: TextStyle(fontWeight: FontWeight.bold)),
                                const SizedBox(height: 6),
                                const Text('Revise os novos valores antes de continuar.'),
                                for (final item in precosPendentes)
                                  Padding(padding: const EdgeInsets.only(top: 6), child: Text(
                                    '${item['nmproduto']}: ${ValueFormatters.moeda((item['preco_anterior'] as num).toDouble())} → ${ValueFormatters.moeda((item['preco_atual'] as num).toDouble())}',
                                  )),
                                const SizedBox(height: 8),
                                SizedBox(width: double.infinity, child: OutlinedButton(
                                  onPressed: confirmandoPrecos ? null : _confirmarPrecos,
                                  child: const Text('Revisei os novos valores'),
                                )),
                              ]),
                            ),
                          ...itensAgrupados.map(_itemCarrinho),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              ),
            ),

      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!carregando && erro == null && !vazio)
            SafeArea(
              top: false,
              bottom: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF6F6F6),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextButton(
                      onPressed: () async {
                        final cardapio = ProdutosLojaScreen(loja: widget.loja);
                        if (widget.abertaNaNavegacaoPrincipal) {
                          MainNavigationController.abrirTela(cardapio);
                        } else {
                          await Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => cardapio),
                          );
                          if (mounted) await carregarCarrinho();
                        }
                      },
                      child: const Text(
                        'Continuar escolhendo produtos',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    _botaoPagar(),
                  ],
                ),
              ),
            ),
          if (!usaBarraPrincipal)
            ClubbarNavigationBar(
              onHome: () =>
                  _irParaNavegacaoPrincipal(MainNavigationController.irParaHome),
              onCarteira: _abrirCarteiraPelaBarra,
              onCora: () => _irParaNavegacaoPrincipal(() {
                MainNavigationController.irParaHome();
                MainNavigationController.abrirTela(const AtendimentoCoraScreen());
              }),
            ),
        ],
      ),
    );
  }
}


class _EtiquetaDescontoClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()
    ..moveTo(0, 0)
    ..lineTo(size.width - 9, 0)
    ..lineTo(size.width, size.height / 2)
    ..lineTo(size.width - 9, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_EtiquetaDescontoClipper oldClipper) => false;
}
