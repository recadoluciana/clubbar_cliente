import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../models/loja.dart';
import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../../services/cart_badge_notifier.dart';
import '../../utils/value_formatters.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../screens/produtos_loja/produtos_loja_screen.dart';
import '../../services/main_navigation_controller.dart';
import '../../utils/app_snackbar.dart';
import '../../utils/login_redirect.dart';

import 'package:clubbar_cliente/config/app_config.dart';

class ProdutoCompartilhadoScreen extends StatefulWidget {
  final int produtoId;
  final int lojaId;
  final bool abertoDoCardapio;

  const ProdutoCompartilhadoScreen({
    super.key,
    required this.produtoId,
    required this.lojaId,
    this.abertoDoCardapio = false,
  });

  @override
  State<ProdutoCompartilhadoScreen> createState() =>
      _ProdutoCompartilhadoScreenState();
}

class VisualizacaoFotoProduto extends StatefulWidget {
  final String url;

  const VisualizacaoFotoProduto({super.key, required this.url});

  @override
  State<VisualizacaoFotoProduto> createState() =>
      _VisualizacaoFotoProdutoState();
}

class _VisualizacaoFotoProdutoState extends State<VisualizacaoFotoProduto> {
  final _transformacao = TransformationController();

  @override
  void dispose() {
    _transformacao.dispose();
    super.dispose();
  }

  void _alterarZoom(double fator) {
    final escala = (_transformacao.value.getMaxScaleOnAxis() * fator).clamp(
      1.0,
      4.0,
    );
    _transformacao.value = Matrix4.diagonal3Values(escala, escala, 1);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(12),
      child: SizedBox(
        width: double.infinity,
        height: MediaQuery.sizeOf(context).height * .75,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                transformationController: _transformacao,
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: Image.network(
                    widget.url,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.image_not_supported_outlined,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filled(
                tooltip: 'Fechar foto',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
            Positioned(
              bottom: 8,
              right: 8,
              child: Row(
                children: [
                  IconButton.filled(
                    tooltip: 'Diminuir foto',
                    onPressed: () => _alterarZoom(1 / 1.5),
                    icon: const Icon(Icons.remove),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Aumentar foto',
                    onPressed: () => _alterarZoom(1.5),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProdutoCompartilhadoScreenState
    extends State<ProdutoCompartilhadoScreen> {
  final apiService = ApiService();
  final authStorage = AuthStorage();
  final _quantidadeCtrl = TextEditingController(text: '1');

  bool carregando = true;
  bool adicionando = false;
  bool produtoAdicionado = false;
  bool vendasHabilitadas = true;
  String? erro;

  Map<String, dynamic>? produto;
  Loja? loja;

  @override
  void dispose() {
    _quantidadeCtrl.dispose();
    super.dispose();
  }

  int get _quantidade => int.tryParse(_quantidadeCtrl.text) ?? 1;

  bool get _ehCortesia {
    final item = produto;
    if (item == null) return false;
    final descontoAtivo =
        item['descontoativo'] == true ||
        item['descontoativo'] == 1 ||
        item['descontoativo']?.toString().toLowerCase() == 'true';
    final preco = _valorDouble(
      descontoAtivo
          ? item['vrprecofinal'] ?? item['vrprecoprod']
          : item['vrprecoprod'],
    );
    return preco <= 0;
  }

  int get _limiteQuantidade => _ehCortesia ? 1 : 999;

  void _alterarQuantidade(int valor) {
    final novaQuantidade = valor.clamp(1, _limiteQuantidade);
    _quantidadeCtrl.value = TextEditingValue(
      text: '$novaQuantidade',
      selection: TextSelection.collapsed(offset: '$novaQuantidade'.length),
    );
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    carregarProduto();
  }

  String _urlImagem(String? url) {
    if (url == null || url.trim().isEmpty) return '';

    if (url.startsWith('http')) {
      return url;
    }

    return '${AppConfig.apiBaseUrl}$url';
  }

  double _valorDouble(dynamic valor) {
    if (valor == null) return 0;

    if (valor is int) return valor.toDouble();
    if (valor is double) return valor;
    if (valor is num) return valor.toDouble();

    return double.tryParse(valor.toString()) ?? 0;
  }

  Future<void> carregarProduto() async {
    setState(() {
      carregando = true;
      erro = null;
    });

    try {
      final prod = await apiService.buscarProdutoCompartilhado(
        produtoId: widget.produtoId,
        lojaId: widget.lojaId,
      );

      final lojaDados = await apiService.buscarDadosLoja(widget.lojaId);

      if (!mounted) return;

      setState(() {
        produto = prod;
        vendasHabilitadas = prod['vendas_habilitadas'] != false;
        loja = lojaDados;
        carregando = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        erro = e.toString().replaceFirst('Exception: ', '');
        carregando = false;
      });
    }
  }

  Future<void> adicionarAoCarrinho() async {
    if (produto == null || loja == null) return;
    if (!vendasHabilitadas) {
      AppSnackBar.aviso(
        context,
        'Este estabelecimento ainda está implantando o seu cardápio. Logo estará disponível para vendas.',
      );
      return;
    }

    final quantidade = int.tryParse(_quantidadeCtrl.text);
    if (quantidade == null ||
        quantidade < 1 ||
        quantidade > _limiteQuantidade) {
      AppSnackBar.aviso(
        context,
        _ehCortesia
            ? 'Cortesia limitada a 1 unidade por transação.'
            : 'Informe uma quantidade entre 1 e 999.',
      );
      return;
    }

    setState(() => adicionando = true);

    try {
      final clienteId = await authStorage.obterClienteId();
      if (!mounted) return;

      if (clienteId == null || clienteId == 0) {
        await direcionarParaLogin(
          context,
          mensagem: 'Faça login para selecionar o produto para sua compra.',
        );
        return;
      }

      await apiService.adicionarAoCarrinho(
        clienteId: clienteId,
        organizacaoId: loja!.organizacaoId,
        lojaId: loja!.id,
        produtoId: produto!['produto_id'],
        cardapioItemId: produto!['cardapioitem_id'],
        quantidade: quantidade,
        // A observação continua suportada pelo carrinho, mas não é solicitada
        // nesta tela neste momento.
        observacao: '',
      );

      final total = await apiService.buscarQuantidadeCarrinho(
        clienteId: clienteId,
      );

      CartBadgeNotifier.atualizar(total);

      if (!mounted) return;

      if (widget.abertoDoCardapio) {
        Navigator.pop(context, quantidade);
        return;
      }

      AppSnackBar.sucesso(
        context,
        quantidade == 1
            ? 'Produto incluído na compra.'
            : '$quantidade produtos incluídos na compra.',
      );

      MainNavigationController.abrirTela(
        ProdutosLojaScreen(
          loja: loja!,
          onVoltar: () {
            Navigator.pop(context);
          },
        ),
      );
    } catch (e) {
      if (!mounted) return;

      AppSnackBar.erro(context, apiService.mensagemErroAmigavel(e));
    } finally {
      if (mounted) {
        setState(() => adicionando = false);
      }
    }
  }

  Widget _botaoAdicionar() {
    return SizedBox(
      height: 56,
      child: ElevatedButton.icon(
        onPressed: adicionando || !vendasHabilitadas
            ? null
            : adicionarAoCarrinho,
        icon: adicionando
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.black,
                ),
              )
            : const Icon(Icons.add_circle_outline),
        label: Text(
          !vendasHabilitadas
              ? 'Vendas indisponíveis no momento'
              : _ehCortesia
              ? 'Resgatar cortesia'
              : 'Comprar $_quantidade',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.amber,
          foregroundColor: Colors.black,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Widget _fotoProduto(BuildContext context, String imagemUrl, String? selo) {
    final alturaLimite = MediaQuery.sizeOf(context).height * .45;
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height: min(constraints.maxWidth * 9 / 16, alturaLimite),
        child: Stack(
          fit: StackFit.expand,
          children: [
            InkWell(
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => VisualizacaoFotoProduto(url: imagemUrl),
              ),
              child: Image.network(
                imagemUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: Colors.grey.shade300,
                  child: const Icon(
                    Icons.image_not_supported_outlined,
                    size: 42,
                  ),
                ),
              ),
            ),
            if (selo != null)
              Positioned(
                left: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    selo,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = produto;

    final imagemUrl = _urlImagem(p?['urlfotoproduto']?.toString());

    final precoOriginal = _valorDouble(p?['vrprecoprod'] ?? 0);
    final precoFinal = _valorDouble(
      p?['vrprecofinal'] ?? p?['vrprecoprod'] ?? 0,
    );
    final descontoAtivo =
        p?['descontoativo'] == true ||
        p?['descontoativo'] == 1 ||
        p?['descontoativo']?.toString().toLowerCase() == 'true';
    final tipoDesconto = (p?['tipodesconto'] ?? '').toString().toUpperCase();
    final valorDesconto = _valorDouble(p?['vrdesconto']);
    final seloDesconto = tipoDesconto == 'PERCENTUAL'
        ? '${valorDesconto.toStringAsFixed(0)}% OFF'
        : '${ValueFormatters.moeda(valorDesconto)} OFF';

    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      appBar: ClubbarAppBar(
        titulo: loja?.nome,
        mostrarVoltar: true,
        mostrarSessao: false,
        mostrarLogo: false,
      ),
      body: carregando
          ? const Center(child: CircularProgressIndicator())
          : erro != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  erro!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            )
          : CustomScrollView(
              slivers: [
                if (imagemUrl.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _fotoProduto(
                      context,
                      imagemUrl,
                      descontoAtivo ? seloDesconto : null,
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  sliver: SliverList.list(
                    children: [
                      Text(
                        p?['nmproduto']?.toString() ?? '',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if ((p?['dsproduto'] ?? '').toString().isNotEmpty)
                        Text(
                          p?['dsproduto']?.toString() ?? '',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade700,
                            height: 1.35,
                          ),
                        ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                descontoAtivo ? 'Preço promocional' : 'Preço',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (descontoAtivo)
                                  Text(
                                    ValueFormatters.moeda(precoOriginal),
                                    style: const TextStyle(
                                      color: Colors.grey,
                                      fontSize: 14,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                Text(
                                  ValueFormatters.moeda(
                                    descontoAtivo ? precoFinal : precoOriginal,
                                  ),
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: descontoAtivo
                                        ? Colors.green.shade700
                                        : Colors.black,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: [
                            const Text(
                              'Quantidade',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Spacer(),
                            IconButton.filledTonal(
                              tooltip: 'Diminuir quantidade',
                              onPressed: _quantidade > 1
                                  ? () => _alterarQuantidade(_quantidade - 1)
                                  : null,
                              icon: const Icon(Icons.remove_rounded, size: 20),
                              style: IconButton.styleFrom(
                                minimumSize: const Size(40, 40),
                                padding: EdgeInsets.zero,
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 42,
                              height: 36,
                              child: TextField(
                                controller: _quantidadeCtrl,
                                textAlign: TextAlign.center,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(3),
                                ],
                                onChanged: (_) => setState(() {}),
                                onEditingComplete: () {
                                  _alterarQuantidade(
                                    int.tryParse(_quantidadeCtrl.text) ?? 1,
                                  );
                                  FocusScope.of(context).unfocus();
                                },
                                decoration: InputDecoration(
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 10,
                                  ),
                                  filled: true,
                                  fillColor: Colors.grey.shade50,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                ),
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: 'Aumentar quantidade',
                              onPressed: _quantidade < _limiteQuantidade
                                  ? () => _alterarQuantidade(_quantidade + 1)
                                  : null,
                              icon: const Icon(Icons.add_rounded, size: 20),
                              style: IconButton.styleFrom(
                                minimumSize: const Size(40, 40),
                                padding: EdgeInsets.zero,
                              ),
                            ),
                            if (_ehCortesia) const SizedBox(width: 12),
                            if (_ehCortesia) Text(
                              'Máximo $_limiteQuantidade',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (!vendasHabilitadas)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Este estabelecimento ainda está implantando o seu cardápio. Logo estará disponível para vendas.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      _botaoAdicionar(),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
