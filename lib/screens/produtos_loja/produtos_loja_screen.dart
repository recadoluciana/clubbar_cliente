import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/categoria.dart';
import '../../models/loja.dart';
import '../../models/produto.dart';
import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../../services/cart_badge_notifier.dart';
import '../../services/carteira_badge_notifier.dart';
import '../../utils/value_formatters.dart';
import '../../utils/horario_brasil.dart';
import '../../utils/consumo_promocao.dart';
import '../../utils/app_snackbar.dart';
import '../../utils/login_redirect.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../widgets/clubbar_navigation_bar.dart';
import '../atendimento_cora/atendimento_cora_screen.dart';
import '../main/main_navigation_screen.dart';
import '../pagamento/pagamento_sucesso_screen.dart';
import '../perfil/perfil_screen.dart';
import '../../services/main_navigation_controller.dart';
import 'produto_compartilhado_screen.dart';
import 'roleta_produto_dialog.dart';
import '../../utils/categoria_icon_utils.dart';
import '../../utils/text_normalizer.dart';
import '../../widgets/clubbar_contact_links.dart';
import '../carrinho/carrinho_screen.dart';

class ProdutosLojaScreen extends StatefulWidget {
  final Loja loja;
  final int? eventoId;
  final VoidCallback? onVoltar;

  final ({String tipo, int id})? promocaoInicial;

  const ProdutosLojaScreen({
    super.key,
    required this.loja,
    this.eventoId,
    this.onVoltar,
    this.promocaoInicial,
  });

  @override
  State<ProdutosLojaScreen> createState() => _ProdutosLojaScreenState();
}

class _DescricaoExpansivel extends StatefulWidget {
  const _DescricaoExpansivel({super.key, required this.descricao});

  final String descricao;

  @override
  State<_DescricaoExpansivel> createState() => _DescricaoExpansivelState();
}

class _DescricaoExpansivelState extends State<_DescricaoExpansivel> {
  bool expandida = false;

  @override
  Widget build(BuildContext context) {
    final estilo = TextStyle(fontSize: 13, height: 1.2, color: Colors.grey.shade700);
    return LayoutBuilder(builder: (context, constraints) {
      final medidor = TextPainter(
        text: TextSpan(text: widget.descricao, style: estilo),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 2,
      )..layout(maxWidth: constraints.maxWidth);
      final precisaExpandir = medidor.didExceedMaxLines;
      medidor.dispose();
      if (!precisaExpandir) return Text(widget.descricao, style: estilo);

      const estiloAcao = TextStyle(fontSize: 13, height: 1.2,
        color: Colors.black, fontWeight: FontWeight.bold);
      var texto = widget.descricao;
      if (!expandida) {
        final caracteres = widget.descricao.runes.toList();
        var inicio = 0;
        var fim = caracteres.length;
        while (inicio < fim) {
          final meio = (inicio + fim + 1) ~/ 2;
          final trecho = String.fromCharCodes(caracteres.take(meio)).trimRight();
          final teste = TextPainter(
            text: TextSpan(style: estilo, children: [
              TextSpan(text: '$trecho... '),
              const TextSpan(text: 'Leia mais...', style: estiloAcao),
            ]),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 2,
          )..layout(maxWidth: constraints.maxWidth);
          final cabe = !teste.didExceedMaxLines;
          teste.dispose();
          if (cabe) { inicio = meio; } else { fim = meio - 1; }
        }
        texto = '${String.fromCharCodes(caracteres.take(inicio)).trimRight()}...';
      }
      return Text.rich(TextSpan(style: estilo, children: [
        TextSpan(text: '$texto '),
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: InkWell(
            onTap: () => setState(() => expandida = !expandida),
            child: Text(expandida ? 'Ler menos' : 'Leia mais...', style: estiloAcao),
          ),
        ),
      ]));
    });
  }
}

class _ProdutosLojaScreenState extends State<ProdutosLojaScreen> {
  static const _fundoCardapio = Color(0xFFFAF7F1);
  static const _fundoFoto = Color(0xFFF5F1EA);
  static const _bordaCardapio = Color(0xFFE5DED4);
  static const _textoCardapio = Color(0xFF211B15);
  static const _textoSecundarioCardapio = Color(0xFF655D53);
  static const _douradoCardapio = Color(0xFFFFCB4F);

  static const _formatoCard = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(18)),
    side: BorderSide(color: _bordaCardapio),
  );

  final apiService = ApiService();
  final authStorage = AuthStorage();
  final _mensagensCardapio = GlobalKey<ScaffoldMessengerState>();

  void _confirmarCompra(String mensagem) {
    final messenger = _mensagensCardapio.currentState;
    if (messenger != null) {
      AppSnackBar.sucessoNoMessenger(
        messenger,
        mensagem,
        duracao: const Duration(seconds: 2),
      );
    }
  }

  bool carregando = true;
  Timer? _fimEventoTimer;
  Timer? _viradaDiaTimer;
  Timer? _gruposTimer;
  Timer? _cortesiasTimer;
  bool _atualizandoCortesias = false;
  bool _eventoEncerrado = false;
  String? _validadeEvento;
  int? _diasAteFimEvento;
  int? _validadePadraoFichasDias;
  bool _emIngles = false;
  String _nomeCategoria(Categoria categoria, {bool ofertas = false}) =>
      _emIngles && ofertas ? 'Promotions/Complimentary' :
      _emIngles && categoria.nomeEn.trim().isNotEmpty ? categoria.nomeEn : categoria.nome;
  String _nomeProduto(Produto p) => _emIngles && p.nmprodutoEn.trim().isNotEmpty ? p.nmprodutoEn : p.nmproduto;
  String _descricaoProduto(Produto p) => _emIngles && p.dsprodutoEn.trim().isNotEmpty ? p.dsprodutoEn : p.dsproduto;
  bool semCardapioPublicado = false;
  bool vendasHabilitadas = true;
  String? erro;

  List<Categoria> categorias = [];
  List<Produto> produtos = [];
  int? categoriaSelecionadaId;
  bool _categoriaOfertasSelecionada = false;
  bool _selecaoInicialDefinida = false;
  int? clienteId;
  int? _cardapioAtualId;

  final Map<int, int> quantidadesSelecionadas = {};
  final Map<int, int> _quantidadesPromocaoBusca = {};
  final Map<int, int> _quantidadesCompreGanhe = {};
  final Set<int> produtosEmAlteracao = {};
  final Map<int, Map<String, dynamic>> _promocoesPercentuaisPorProduto = {};
  final Map<int, Map<String, dynamic>> _gruposPorProduto = {};
  final Map<int, Map<String, dynamic>> _cortesiasPorProduto = {};
  final Map<int, Map<String, dynamic>> _pacotesPorProduto = {};
  final Map<int, Map<String, dynamic>> _compreGanhePorProduto = {};
  final Map<int, int> _campanhasRoleta = {};
  final Map<int, Map<String, dynamic>> _ofertasRoletaPorProduto = {};
  final Map<int, ResultadoGiro> _resultadosRoleta = {};
  List<Map<String, dynamic>> _ofertasCampanhas = [];
  List<Map<String, dynamic>> _gruposCampanhas = [];
  Map<String, dynamic>? _campanhaSelecionada;

  final TextEditingController _buscaController = TextEditingController();
  final Map<int, GlobalKey> _chavesCategorias = {};
  final GlobalKey _chaveOfertas = GlobalKey();
  String termoBusca = '';

  int _chaveItemCardapio(Produto produto) =>
      produto.cardapioItemId ?? produto.produtoId;

  bool _temOfertaIndividual(Produto produto) {
    final percentual =
        double.tryParse(
          '${_promocoesPercentuaisPorProduto[produto.produtoId]?['percentual_desconto']}',
        ) ??
        0;
    final valorDesconto = double.tryParse('${_promocoesPercentuaisPorProduto[produto.produtoId]?['valor_desconto']}') ?? 0;
    final pacote = _pacotesPorProduto[produto.produtoId];
    final quantidade = int.tryParse('${pacote?['qtitenspacote']}') ?? 0;
    final valor = double.tryParse('${pacote?['vrpacote']}') ?? 0;
    final cortesia = _cortesiasPorProduto[produto.produtoId];
    final cortesiaExibida =
        cortesia != null &&
        (cortesia['restantes'] == null ||
            (int.tryParse('${cortesia['restantes']}') ?? 0) > 0);
    final preco = produto.descontoativo
        ? produto.vrprecofinal
        : produto.vrprecoprod;
    return (_campanhasRoleta.containsKey(produto.produtoId) && preco > 0) ||
        (produto.descontoativo && preco > 0) ||
        (percentual > 0 && percentual < 100) ||
        (valorDesconto > 0 && valorDesconto < produto.vrprecoprod) ||
        (quantidade >= 2 && valor > 0) ||
        _compreGanhePorProduto.containsKey(produto.produtoId) ||
        cortesiaExibida ||
        (preco <= 0 && produto.cortesiaDisponivel == true);
  }

  bool _grupoDisponivel(Produto produto) {
    final grupo = _gruposPorProduto[produto.produtoId];
    if (grupo == null || produto.vrprecoprod <= 0) return false;
    final agora = HorarioBrasil.agora();
    final inicio = HorarioBrasil.deTextoBrasil(grupo['inicio']);
    final fim = HorarioBrasil.deTextoBrasil(grupo['fim']);
    final preco = double.tryParse('${(grupo['item_grupo'] as Map?)?['preco_promocional']}');
    return (inicio == null || !agora.isBefore(inicio)) &&
        (fim == null || !agora.isAfter(fim)) &&
        (preco == null || (preco > 0 && preco <= produto.vrprecoprod));
  }

  bool _temOfertaDisponivel(Produto produto) =>
      _grupoDisponivel(produto) || _temOfertaIndividual(produto);

  @override
  void initState() {
    super.initState();
    _gruposTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _gruposPorProduto.isNotEmpty) setState(() {});
    });
    _cortesiasTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && !carregando && _cortesiasPorProduto.isNotEmpty) {
        unawaited(_atualizarCortesias());
      }
    });
    CartBadgeNotifier.atualizarItensDaLojaSelecionada(0);
    CarteiraBadgeNotifier.atualizarItensDaLojaSelecionada(0);
    carregarQuantidadeCarrinho();
    _carregarQuantidadeCarteiraLoja();
    CarteiraBadgeNotifier.refresh.addListener(_carregarQuantidadeCarteiraLoja);
    _agendarViradaDia();
    carregarDados();
  }

  void _agendarViradaDia() {
    _viradaDiaTimer?.cancel();
    final agora = HorarioBrasil.agora();
    final proximoDia = DateTime(agora.year, agora.month, agora.day + 1);
    _viradaDiaTimer = Timer(proximoDia.difference(agora), () {
      if (!mounted) return;
      _agendarViradaDia();
      carregarDados();
    });
  }

  @override
  void dispose() {
    _gruposTimer?.cancel();
    _cortesiasTimer?.cancel();
    _fimEventoTimer?.cancel();
    _viradaDiaTimer?.cancel();
    CarteiraBadgeNotifier.refresh.removeListener(
      _carregarQuantidadeCarteiraLoja,
    );
    _buscaController.dispose();
    super.dispose();
  }

  bool _cortesiaEsgotada(Map<String, dynamic> oferta) {
    final restantes = int.tryParse('${oferta['restantes']}');
    return oferta['tipo'] == 'CORTESIA' && restantes != null && restantes <= 0;
  }

  Future<void> _atualizarCortesias() async {
    if (_atualizandoCortesias || _cardapioAtualId == null) return;
    _atualizandoCortesias = true;
    try {
      final ofertas = await apiService.beneficiosProdutosAtivos(
        lojaId: widget.loja.id,
        clienteId: clienteId,
        cardapioId: _cardapioAtualId,
      );
      if (!mounted || carregando) return;
      final cortesias = ofertas.where((oferta) =>
          oferta['tipo'] == 'CORTESIA' && !_cortesiaEsgotada(oferta)).toList();
      setState(() {
        _ofertasCampanhas = [
          ..._ofertasCampanhas.where((oferta) => oferta['tipo'] != 'CORTESIA'),
          ...cortesias,
        ];
        _cortesiasPorProduto.clear();
        for (final cortesia in cortesias) {
          final id = int.tryParse('${cortesia['produto_id']}');
          if (id != null) _cortesiasPorProduto[id] = cortesia;
        }
        if (_campanhaSelecionada?['tipo'] == 'CORTESIA' &&
            !cortesias.any((c) => c['campanha_id'] == _campanhaSelecionada?['campanha_id'])) {
          _campanhaSelecionada = null;
        }
        if (!produtos.any(_temOfertaDisponivel)) {
          _categoriaOfertasSelecionada = false;
        }
      });
    } catch (_) {
      // Mantém o cardápio disponível se a atualização temporária falhar.
    } finally {
      _atualizandoCortesias = false;
    }
  }

  Future<void> _carregarQuantidadeCarteiraLoja() async {
    try {
      final id = await authStorage.obterClienteId();
      if (id == null || id == 0) {
        if (mounted) CarteiraBadgeNotifier.atualizarItensDaLojaSelecionada(0);
        return;
      }
      final itens = await apiService.buscarPendentes(
        clienteId: id,
        lojaId: widget.loja.id,
      );
      final total = itens.fold<int>(
        0,
        (soma, item) => soma + (int.tryParse('${item['qtitvenda'] ?? 0}') ?? 0),
      );
      if (mounted) CarteiraBadgeNotifier.atualizarItensDaLojaSelecionada(total);
    } catch (_) {
      if (mounted) CarteiraBadgeNotifier.atualizarItensDaLojaSelecionada(0);
    }
  }

  Future<void> carregarDados() async {
    setState(() {
      carregando = true;
      erro = null;
      semCardapioPublicado = false;
      quantidadesSelecionadas.clear();
      _quantidadesPromocaoBusca.clear();
      _quantidadesCompreGanhe.clear();
    });

    try {
      clienteId = await authStorage.obterClienteId();

      final cardapio = await apiService.buscarCardapioPublicado(widget.loja.id, eventoId: widget.eventoId);
      _validadePadraoFichasDias = int.tryParse('${cardapio['validade_padrao_fichas_dias']}');
      final fim = HorarioBrasil.deTextoBrasil(cardapio['evento_fim']);
      final hoje = HorarioBrasil.agora();
      _diasAteFimEvento = fim == null ? null : DateTime.utc(fim.year, fim.month, fim.day)
          .difference(DateTime.utc(hoje.year, hoje.month, hoje.day)).inDays;
      String dois(int valor) => valor.toString().padLeft(2, '0');
      _validadeEvento = fim == null ? null : '${dois(fim.day)}/${dois(fim.month)}/${fim.year} às ${dois(fim.hour)}:${dois(fim.minute)}';
      _fimEventoTimer?.cancel();
      _eventoEncerrado = false;
      final segundosRestantes = (cardapio['evento_segundos_restantes'] as num?)?.toDouble();
      if (segundosRestantes != null) {
        final intervalo = segundosRestantes.clamp(0, 86400).toDouble();
        _fimEventoTimer = Timer(Duration(milliseconds: (intervalo * 1000).ceil()), () {
          if (!mounted) return;
          if (segundosRestantes > intervalo) {
            carregarDados();
          } else {
            _eventoEncerrado = true;
            setState(() {
              produtos.clear();
              categorias.clear();
              semCardapioPublicado = true;
              erro = 'O cardápio deste evento não está mais disponível.';
              carregando = false;
            });
          }
        });
      }
      _cardapioAtualId = int.tryParse('${cardapio['cardapio_id']}');
      categorias = (cardapio['categorias'] as List? ?? const [])
          .map((item) => Categoria.fromJson(item))
          .toList();
      produtos = (cardapio['categorias'] as List? ?? const [])
          .expand((categoria) => (categoria['itens'] as List? ?? const []))
          .map((item) => Produto.fromJson(Map<String, dynamic>.from(item)))
          .where((produto) => produto.sitproduto.toUpperCase() == 'ATIVO')
          .toList();
      _promocoesPercentuaisPorProduto.clear();
      _gruposPorProduto.clear();
      _cortesiasPorProduto.clear();
      _pacotesPorProduto.clear();
      _compreGanhePorProduto.clear();
      _campanhasRoleta.clear();
      _ofertasRoletaPorProduto.clear();
      _resultadosRoleta.clear();
      final ofertas = await apiService.beneficiosProdutosAtivos(
        lojaId: widget.loja.id,
        clienteId: clienteId,
        cardapioId: _cardapioAtualId,
      );
      _ofertasCampanhas = ofertas.where((oferta) => !_cortesiaEsgotada(oferta)).toList();
      if (_eventoEncerrado) return;
      for (final oferta in _ofertasCampanhas) {
        final produtoId = int.tryParse('${oferta['produto_id']}');
        if (produtoId == null) continue;
        if (oferta['tipo'] == 'PERCENTUAL' || oferta['tipo'] == 'VALOR') {
          _promocoesPercentuaisPorProduto[produtoId] = oferta;
        } else if (oferta['tipo'] == 'CORTESIA') {
          _cortesiasPorProduto[produtoId] = oferta;
        } else if (oferta['tipo'] == 'PACOTE') {
          _pacotesPorProduto[produtoId] = oferta;
        } else if (oferta['tipo'] == 'COMPRE_GANHE') {
          _compreGanhePorProduto[produtoId] = oferta;
        } else if (oferta['tipo'] == 'ROLETA') {
          _ofertasRoletaPorProduto[produtoId] = oferta;
          final campanhaId = int.tryParse('${oferta['campanha_id']}');
          if (campanhaId != null) _campanhasRoleta[produtoId] = campanhaId;
          final resultado = oferta['resultado_roleta'];
          if (resultado is Map) {
            final id = int.tryParse('${resultado['resgate_id']}');
            final percentual = int.tryParse('${resultado['percentual_desconto']}');
            if (id != null && percentual != null && const [0, 10, 20].contains(percentual)) {
              _resultadosRoleta[produtoId] = (resgateId: id, percentual: percentual);
            }
          }
        }
      }
      final grupos = await apiService.gruposPromocionaisAtivos(lojaId: widget.loja.id, cardapioId: _cardapioAtualId);
      _gruposCampanhas = grupos;
      for (final grupo in grupos) {
        for (final item in (grupo['itens'] as List? ?? const [])) {
          final produtoId = int.tryParse('${item['produto_id']}');
          if (produtoId != null) _gruposPorProduto[produtoId] = {...grupo, 'item_grupo': item};
        }
      }
      if (_campanhaSelecionada != null) {
        final anterior = _campanhaSelecionada!;
        _campanhaSelecionada = _campanhasVisiveis.where((atual) =>
          anterior['_grupo'] == true
              ? atual['_grupo'] == true && atual['grupo_id'] == anterior['grupo_id']
              : anterior['_legado'] == true
                  ? atual['_legado'] == true && atual['produto_id'] == anterior['produto_id']
                  : atual['campanha_id'] == anterior['campanha_id'] && atual['campanha_id'] != null
        ).firstOrNull;
      }
      final categoriasComProdutos = produtos
          .map((produto) => produto.categoriaId)
          .toSet();
      categorias = categorias
          .where((categoria) => categoriasComProdutos.contains(categoria.id))
          .toList();

      final possuiOfertas = produtos.any(_temOfertaDisponivel);
      if (!_selecaoInicialDefinida) {
        _categoriaOfertasSelecionada = possuiOfertas;
        final promocao = widget.promocaoInicial;
        if (possuiOfertas && promocao != null) {
          _campanhaSelecionada = _campanhasVisiveis.where((oferta) {
            final (campo, tipoEsperado) = switch (promocao.tipo) {
              'grupo' => ('grupo_id', oferta['_grupo'] == true),
              'produto' => ('produto_id', oferta['_legado'] == true),
              _ => ('campanha_id', oferta['_grupo'] != true),
            };
            return tipoEsperado && int.tryParse('${oferta[campo]}') == promocao.id;
          }).firstOrNull;
        }
        _selecaoInicialDefinida = true;
      } else if (!possuiOfertas) {
        _categoriaOfertasSelecionada = false;
      }

      categoriaSelecionadaId =
          categorias.any((categoria) => categoria.id == categoriaSelecionadaId)
          ? categoriaSelecionadaId
          : categorias.isNotEmpty
          ? categorias.first.id
          : null;

      setState(() {
        vendasHabilitadas = cardapio['vendas_habilitadas'] != false;
        carregando = false;
      });
      await carregarQuantidadeCarrinho();
    } catch (e) {
      final mensagem = apiService.mensagemErroAmigavel(e);
      final semCardapio = mensagem.toLowerCase().contains(
        'nenhum cardápio publicado',
      ) || mensagem.toLowerCase().contains('cardápio deste evento não está disponível');
      setState(() {
        semCardapioPublicado = semCardapio;
        erro = semCardapio
            ? widget.eventoId == null
                ? 'Este estabelecimento ainda não possui cardápio publicado.'
                : 'O cardápio deste evento não está mais disponível.'
            : mensagem.replaceFirst('Exception: ', '');
        carregando = false;
      });
    }
  }

  Future<void> carregarQuantidadeCarrinho() async {
    try {
      final id = clienteId ?? await authStorage.obterClienteId();

      if (id == null || id == 0) {
        CartBadgeNotifier.limpar();

        if (mounted) CartBadgeNotifier.atualizarItensDaLojaSelecionada(0);

        return;
      }

      final resultados = await Future.wait([
        apiService.buscarQuantidadeCarrinho(clienteId: id),
        apiService.buscarCarrinho(
          clienteId: id,
          organizacaoId: widget.loja.organizacaoId,
          lojaId: widget.loja.id,
        ),
      ]);
      final total = resultados[0] as int;
      final carrinhoLoja = resultados[1] as Map<String, dynamic>;
      final itens = carrinhoLoja['itens'];
      var totalLoja = 0;

      if (itens is List) {
        for (final item in itens) {
          if (item is! Map) continue;
          final quantidade = int.tryParse('${item['qt']}') ?? 1;
          totalLoja += quantidade;
        }
      }

      CartBadgeNotifier.atualizar(total);

      if (!mounted) return;
      CartBadgeNotifier.atualizarItensDaLojaSelecionada(totalLoja);
    } catch (_) {
      CartBadgeNotifier.limpar();

      if (!mounted) return;
      CartBadgeNotifier.atualizarItensDaLojaSelecionada(0);
    }
  }

  Future<void> _entrarParaContinuarNoCardapio(String mensagem) async {
    final entrou = await direcionarParaLogin(
      context,
      mensagem: mensagem,
      retornarAoConcluir: true,
    );
    if (!entrou || !mounted) return;
    await carregarDados();
    if (mounted) await _carregarQuantidadeCarteiraLoja();
  }

  Future<void> _abrirRoleta(Produto produto, int campanhaId) async {
    final cliente = clienteId;
    if (cliente == null || cliente == 0) {
      await _entrarParaContinuarNoCardapio('Entre para girar a roleta.');
      return;
    }
    final cardapioItemId = produto.cardapioItemId;
    if (cardapioItemId == null || produtosEmAlteracao.contains(cardapioItemId)) return;
    setState(() => produtosEmAlteracao.add(cardapioItemId));
    Future<ResultadoGiro>? sorteio;
    try {
      // A compra pode ter sido paga enquanto esta tela ficou aberta.
      if (_resultadosRoleta.containsKey(produto.produtoId)) {
        final ofertas = await apiService.beneficiosProdutosAtivos(
          lojaId: widget.loja.id, clienteId: cliente, cardapioId: _cardapioAtualId,
        );
        final atual = ofertas.where((oferta) =>
          oferta['tipo'] == 'ROLETA' &&
          int.tryParse('${oferta['campanha_id']}') == campanhaId).firstOrNull;
        final dados = atual?['resultado_roleta'];
        if (dados is Map) {
          final id = int.tryParse('${dados['resgate_id']}');
          final percentual = int.tryParse('${dados['percentual_desconto']}');
          if (id != null && percentual != null && const [0, 10, 20].contains(percentual)) {
            _resultadosRoleta[produto.produtoId] = (resgateId: id, percentual: percentual);
          } else {
            _resultadosRoleta.remove(produto.produtoId);
          }
        } else {
          _resultadosRoleta.remove(produto.produtoId);
        }
        if (!mounted) return;
        setState(() {});
      }
      final confirmado = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => RoletaProdutoDialog(
          produto: produto.nmproduto,
          resultadoInicial: _resultadosRoleta[produto.produtoId],
          precoBase: produto.vrprecoprod,
          sortear: () => sorteio ??= apiService.sortearProduto(
            campanhaId: campanhaId, clienteId: cliente, lojaId: widget.loja.id,
            produtoId: produto.produtoId, cardapioItemId: cardapioItemId,
          ),
          confirmar: (resgateId, precoCentavos) => apiService.confirmarGiro(
            campanhaId: campanhaId, resgateId: resgateId, clienteId: cliente,
            lojaId: widget.loja.id, produtoId: produto.produtoId,
            cardapioItemId: cardapioItemId, precoCentavos: precoCentavos,
          ),
          mensagemErro: apiService.mensagemErroAmigavel,
        ),
      );
      if (confirmado != true) {
        if (sorteio != null) {
          final giro = await sorteio;
          if (giro != null && mounted) {
            setState(() => _resultadosRoleta[produto.produtoId] = giro);
          }
        }
        return;
      }
      if (sorteio != null) {
        final giro = await sorteio;
        if (giro != null && mounted) {
          setState(() => _resultadosRoleta[produto.produtoId] = giro);
        }
      }
      if (!mounted) return;
      _confirmarCompra('1 unidade de ${produto.nmproduto} adicionada.');
      await carregarQuantidadeCarrinho();
    } catch (e) {
      if (mounted) AppSnackBar.erro(context, apiService.mensagemErroAmigavel(e));
    } finally {
      if (mounted) setState(() => produtosEmAlteracao.remove(cardapioItemId));
    }
  }

  Future<void> adicionarProdutoAoCarrinho(
    Produto produto, {
    required int quantidade,
    String observacao = '',
    int? beneficioResgateId,
    int? campanhaId,
    int? grupoItemId,
    bool ignorarBeneficioAutomatico = false,
    bool precoNormal = false,
    Map<int, int>? quantidadesParaResetar,
  }) async {
    if (!vendasHabilitadas) {
      AppSnackBar.aviso(
        context,
        'Este estabelecimento ainda está implantando o seu cardápio. Logo estará disponível para vendas.',
      );
      return;
    }
    if (clienteId == null || clienteId == 0) {
      await _entrarParaContinuarNoCardapio(
        'Faça login para selecionar produtos para sua compra.',
      );
      return;
    }

    final chaveItem = _chaveItemCardapio(produto);
    if (produtosEmAlteracao.contains(chaveItem)) return;

    setState(() => produtosEmAlteracao.add(chaveItem));

    try {
      await apiService.adicionarAoCarrinho(
        clienteId: clienteId!,
        organizacaoId: widget.loja.organizacaoId,
        lojaId: widget.loja.id,
        produtoId: produto.produtoId,
        cardapioItemId: produto.cardapioItemId,
        quantidade: quantidade,
        observacao: observacao,
        beneficioResgateId: beneficioResgateId,
        campanhaId: campanhaId,
        grupoItemId: grupoItemId,
        ignorarBeneficioAutomatico: ignorarBeneficioAutomatico,
        precoNormal: precoNormal,
      );

      if (!mounted) return;
      await carregarQuantidadeCarrinho();

      if (!mounted) return;
      setState(() => (quantidadesParaResetar ?? quantidadesSelecionadas)[chaveItem] = 1);
      _confirmarCompra(
        observacao.trim().isEmpty
            ? '"${produto.nmproduto}" incluído na compra. Continue escolhendo ou acesse Minha compra para pagar.'
            : '"${produto.nmproduto}" incluído na compra com observação.',
      );
    } catch (e) {
      if (!mounted) return;

      AppSnackBar.erro(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() => produtosEmAlteracao.remove(chaveItem));
      }
    }
  }

  Future<void> resgatarCortesiaProduto(
    Produto produto,
    Map<String, dynamic>? campanha,
  ) async {
    if (!vendasHabilitadas) return;
    if (clienteId == null || clienteId == 0) {
      await _entrarParaContinuarNoCardapio('Entre para resgatar a cortesia.');
      return;
    }
    if (campanha == null && produto.cardapioItemId == null) {
      AppSnackBar.erro(context, 'Esta cortesia não está disponível agora.');
      return;
    }

    final chaveItem = _chaveItemCardapio(produto);
    if (produtosEmAlteracao.contains(chaveItem)) return;

    final confirmou = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Resgatar cortesia'),
        content: Text('Confirma o resgate da cortesia ${produto.nmproduto}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
            ),
            child: const Text('Resgatar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmou != true) return;

    setState(() => produtosEmAlteracao.add(chaveItem));

    try {
      if (campanha != null) {
        await apiService.resgatarCortesiaDaCampanha(
          campanhaId: int.parse('${campanha['campanha_id']}'),
          clienteId: clienteId!,
          cardapioItemId: produto.cardapioItemId,
        );
      } else {
        await apiService.resgatarCortesiaProduto(
          clienteId: clienteId!,
          organizacaoId: widget.loja.organizacaoId,
          lojaId: widget.loja.id,
          cardapioItemId: produto.cardapioItemId!,
        );
      }
      CarteiraBadgeNotifier.atualizar();
      await carregarDados();
      if (!mounted) return;
      PagamentoSucessoScreen.abrirResgate(
        context,
        tela: PagamentoSucessoScreen(
          lojaDestino: widget.loja,
          produtoResgatado: produto.nmproduto,
          resgateCortesia: true,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.erro(context, apiService.mensagemErroAmigavel(e));
    } finally {
      if (mounted) {
        setState(() => produtosEmAlteracao.remove(chaveItem));
      }
    }
  }

  List<Produto> get produtosFiltrados {
    final pesquisa = normalizarTextoBusca(termoBusca);

    // Se está pesquisando, ignora categoria e busca em todos os produtos
    if (pesquisa.isNotEmpty) {
      return produtos.where((produto) {
        final categoria = categorias
            .firstWhere(
              (c) => c.id == produto.categoriaId,
              orElse: () => Categoria(id: 0, nome: ''),
            );

        return normalizarTextoBusca(produto.nmproduto).contains(pesquisa) ||
            normalizarTextoBusca(produto.dsproduto).contains(pesquisa) ||
            normalizarTextoBusca(produto.nmprodutoEn).contains(pesquisa) ||
            normalizarTextoBusca(produto.dsprodutoEn).contains(pesquisa) ||
            normalizarTextoBusca(categoria.nome).contains(pesquisa) ||
            normalizarTextoBusca(categoria.nomeEn).contains(pesquisa);
      }).toList();
    }

    // Se não está pesquisando, usa a categoria selecionada normalmente
    if (_categoriaOfertasSelecionada) {
      return produtos.where(_temOfertaDisponivel).toList();
    }
    if (categoriaSelecionadaId == null) return produtos;

    return produtos
        .where((p) => p.categoriaId == categoriaSelecionadaId)
        .toList();
  }

  List<Map<String, dynamic>> get _campanhasVisiveis {
    final itens = <Map<String, dynamic>>[];
    for (final grupo in _gruposCampanhas) {
      final ids = (grupo['itens'] as List? ?? const [])
          .map((item) => int.tryParse('${item['produto_id']}')).toSet();
      if (produtos.any((p) => ids.contains(p.produtoId) && _grupoDisponivel(p))) {
        itens.add({...grupo, '_grupo': true});
      }
    }
    for (final oferta in _ofertasCampanhas) {
      final id = int.tryParse('${oferta['produto_id']}');
      if (!_cortesiaEsgotada(oferta) && produtos.any((p) => p.produtoId == id && _temOfertaIndividual(p))) {
        itens.add({...oferta, '_grupo': false});
      }
    }
    for (final produto in produtos) {
      if (produto.descontoativo ||
          (produto.vrprecoprod <= 0 && produto.cortesiaDisponivel == true &&
              !_cortesiasPorProduto.containsKey(produto.produtoId))) {
        itens.add({'_legado': true, 'produto_id': produto.produtoId,
          'nmcampanha': _nomeProduto(produto), 'urlimagem': produto.urlfotoproduto});
      }
    }
    return itens;
  }

  String _validadeFichas(Map<String, dynamic>? campanha, {bool resumo = false, bool cortesia = false}) =>
      validadeFichasPromocao(campanha, diasPadrao: _validadePadraoFichasDias,
          diasAteFimEvento: _diasAteFimEvento, emIngles: _emIngles, resumo: resumo, cortesia: cortesia);

  String _validadeQrCode(Map<String, dynamic>? campanha, {bool cortesia = false}) {
    final proprio = int.tryParse('${campanha?['validade_ticket_dias']}') ?? 0;
    final dias = proprio > 0 ? proprio : _validadePadraoFichasDias;
    if (dias == null) return '';
    if (_validadeEvento != null && _diasAteFimEvento != null &&
        (dias == 0 || dias >= _diasAteFimEvento!)) {
      return _emIngles ? 'QR code valid until\n$_validadeEvento' : 'QR Code válido até\n$_validadeEvento';
    }
    if (dias == 0) return _emIngles ? 'QR code does not expire' : 'QR Code sem prazo de validade';
    if (_emIngles) return 'QR code valid for $dias ${dias == 1 ? 'day' : 'days'}\nafter ${cortesia ? 'claiming' : 'purchase'}';
    return 'QR Code válido por $dias ${dias == 1 ? 'dia' : 'dias'}\napós ${cortesia ? 'o resgate' : 'a compra'}';
  }

  Widget _rodapeQrCode(Map<String, dynamic>? campanha, {bool cortesia = false}) {
    final texto = _validadeQrCode(campanha, cortesia: cortesia);
    if (texto.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Center(
        child: Text(
          texto,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 11,
            height: 1.25,
            color: _textoSecundarioCardapio,
          ),
        ),
      ),
    );
  }

  Widget _avisoValidade(String texto) {
    if (texto.isEmpty) return const SizedBox.shrink();
    final cor = Colors.green.shade900;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.schedule_rounded, size: 15, color: cor),
          const SizedBox(width: 4),
          Expanded(child: Text(texto, style: TextStyle(
            fontSize: 12, height: 1.25, color: cor, fontWeight: FontWeight.w600,
          ))),
        ],
      ),
    );
  }

  Widget _vitrineCampanhas() {
    final campanhas = _campanhasVisiveis;
    if (campanhas.isEmpty) return _estadoVazio();
    final escala = MediaQuery.textScalerOf(context);
    return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480),
      child: LayoutBuilder(builder: (context, constraints) => GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: campanhas.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12,
        mainAxisExtent: (constraints.maxWidth - 12) * 0.4 + 30 +
            escala.scale(16) * 2.5,
      ),
      itemBuilder: (context, index) {
        final campanha = campanhas[index];
        final produtoId = int.tryParse('${campanha['produto_id']}');
        final produto = produtos.where((p) => p.produtoId == produtoId).firstOrNull;
        final nome = '${campanha['nome'] ?? campanha['nmcampanha'] ?? (produto == null ? '' : _nomeProduto(produto))}'.trim();
        final fotoProduto = produto?.urlfotoproduto;
        final url = '${campanha['urlimagem'] ?? fotoProduto ?? ''}'.trim();
        return Material(
          color: Colors.white, clipBehavior: Clip.antiAlias,
          shape: _formatoCard,
          child: InkWell(
            onTap: () => setState(() => _campanhaSelecionada = campanha),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: url.isEmpty
                  ? Container(color: Colors.green.shade50,
                      child: Icon(Icons.local_offer_outlined, size: 48, color: Colors.green.shade700))
                  : Image.network(Produto.buildUrl(url)!, fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(color: Colors.green.shade50,
                          child: Icon(Icons.local_offer_outlined, size: 48, color: Colors.green.shade700)))),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          nome.isEmpty ? (_emIngles ? 'Promotion' : 'Promoção') : nome,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                            color: _textoCardapio,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded, size: 18, color: Colors.green.shade800),
                    ],
                  ),
                ]),
              ),
            ]),
          ),
        );
      },
    ))));
  }

  Widget _vitrineProdutos(List<Produto> itens) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final largura = (constraints.maxWidth - 12) / 2;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final produto in itens)
                  SizedBox(width: largura, child: _cardProdutoVitrine(produto)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _cardProdutoVitrine(Produto produto) {
    final imagem = produto.urlfotoproduto;
    final descricao = _descricaoProduto(produto).trim();
    final cortesia = produto.vrprecoprod <= 0;
    final campanha = _cortesiasPorProduto[produto.produtoId];
    final disponivel = campanha != null
        ? campanha['disponivel_para_cliente'] != false
        : produto.cortesiaDisponivel == true;
    final alterando = produtosEmAlteracao.contains(_chaveItemCardapio(produto));

    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: _formatoCard,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => _abrirDetalhesProduto(produto),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(7, 7, 7, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 1.1,
                  child: ColoredBox(
                    color: _fundoFoto,
                    child: imagem == null || imagem.isEmpty
                        ? const Icon(
                            Icons.fastfood_outlined,
                            size: 36,
                            color: _textoSecundarioCardapio,
                          )
                        : Image.network(
                            imagem,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.image_not_supported_outlined,
                              size: 36,
                              color: _textoSecundarioCardapio,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _nomeProduto(produto),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: _textoCardapio,
                  ),
                ),
                if (descricao.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(descricao, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, height: 1.25, color: _textoSecundarioCardapio)),
                ],
                const SizedBox(height: 8),
                if (cortesia) ...[
                  Text('Cortesia', style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.bold)),
                  if (campanha != null)
                    Text(campanha['permitir_novo_apos_retirada'] == true
                        ? 'Resgate novamente após retirar a cortesia anterior.'
                        : 'Limite de 1 resgate por pessoa.',
                        style: TextStyle(color: Colors.green.shade700, fontSize: 10, fontWeight: FontWeight.w800)),
                  if (!disponivel)
                    Text(campanha?['disponivel_para_cliente'] == false
                        ? (campanha?['cortesia_na_carteira'] == false
                            ? 'Você já resgatou sua cortesia nesta promoção.'
                            : 'Você já resgatou esta cortesia.')
                        : 'Cortesias esgotadas',
                      style: TextStyle(fontSize: 10, color: Colors.red.shade700, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  _acoesDoProduto(
                    produto: produto, campanhaPacote: null,
                    campanhaPercentual: null, quantidadePacote: 0,
                    valorPacote: 0, temPacote: false,
                    temPromocaoPercentual: false, ehCortesia: true,
                    cortesiaDisponivel: disponivel, resgatandoCortesia: alterando,
                    campanhaCortesia: campanha,
                    cortesiaSimplificada: true,
                  ),
                  _rodapeQrCode(campanha, cortesia: true),
                ] else ...[
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const tamanhoPreco = 17.0;
                      final preco = Text(
                        ValueFormatters.moeda(produto.vrprecoprod),
                        style: const TextStyle(
                          fontSize: tamanhoPreco,
                          fontWeight: FontWeight.w800,
                          color: _textoCardapio,
                        ),
                      );
                      final quantidade = _controleQuantidadeProduto(
                        produto,
                        compacto: true,
                        fundo: _fundoFoto,
                      );
                      final escala = MediaQuery.textScalerOf(context);
                      final larguraMinimaEmLinha =
                          150 * escala.scale(tamanhoPreco) / tamanhoPreco;
                      if (constraints.maxWidth < larguraMinimaEmLinha) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [preco, const SizedBox(height: 4), quantidade],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: preco,
                            ),
                          ),
                          const SizedBox(width: 6),
                          quantidade,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 7),
                  SizedBox(
                    width: double.infinity,
                    child: _botaoAdicionarProduto(
                      produto,
                      precoNormal: true,
                      vitrine: true,
                    ),
                  ),
                  _rodapeQrCode(null),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Produto> _produtosDaCampanha(Map<String, dynamic> campanha) {
    final ids = campanha['_grupo'] == true
        ? (campanha['itens'] as List? ?? const []).map((i) => int.tryParse('${i['produto_id']}')).toSet()
        : {int.tryParse('${campanha['produto_id']}')};
    return produtos.where((p) => ids.contains(p.produtoId) &&
        (campanha['_grupo'] != true || _grupoDisponivel(p))).toList();
  }

  Widget _campoPesquisa() {
    return TextField(
      controller: _buscaController,
      onChanged: (texto) {
        setState(() {
          termoBusca = texto;
        });
      },
      decoration: InputDecoration(
        hintText: _emIngles ? 'Search menu' : 'Buscar no cardápio',
        hintStyle: const TextStyle(fontSize: 14, color: _textoSecundarioCardapio),
        prefixIcon: const Icon(Icons.search_rounded, size: 22),
        suffixIcon: termoBusca.trim().isEmpty
            ? null
            : IconButton(
                tooltip: 'Limpar pesquisa',
                onPressed: () {
                  _buscaController.clear();

                  setState(() {
                    termoBusca = '';
                  });

                  FocusScope.of(context).unfocus();
                },
                icon: const Icon(Icons.close_rounded, size: 21),
              ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _bordaCardapio),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.amber, width: 1.6),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  void _selecionarCategoria(Categoria categoria, {bool ofertas = false}) {
    setState(() {
      _campanhaSelecionada = null;
      _categoriaOfertasSelecionada = ofertas;
      if (!ofertas) categoriaSelecionadaId = categoria.id;
      _buscaController.clear();
      termoBusca = '';
    });
    FocusScope.of(context).unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final chave = ofertas ? _chaveOfertas : _chavesCategorias[categoria.id];
      final contexto = chave?.currentContext;
      if (contexto != null) {
        Scrollable.ensureVisible(
          contexto,
          alignment: 0.5,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  Future<void> _abrirCategorias() async {
    FocusScope.of(context).unfocus();
    final temOfertas = produtos.any(_temOfertaDisponivel);
    final opcoes = [
      if (temOfertas) Categoria(id: 0, nome: 'Promoções/Cortesias'),
      ...categorias,
    ];
    final escolha = await showModalBottomSheet<(Categoria, bool)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (contexto) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: 0.75,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Todas as categorias',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Fechar categorias',
                      onPressed: () => Navigator.pop(contexto),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: opcoes.length,
                  itemBuilder: (contexto, indice) {
                    final categoria = opcoes[indice];
                    final ofertas = temOfertas && indice == 0;
                    final selecionada = ofertas
                        ? _categoriaOfertasSelecionada
                        : !_categoriaOfertasSelecionada &&
                              categoriaSelecionadaId == categoria.id;
                    return ListTile(
                      leading: Icon(
                        ofertas
                            ? Icons.card_giftcard
                            : CategoriaIconUtils.porCategoria(
                                categoria.nome,
                                categoria.icone,
                              ),
                        color: ofertas
                            ? Colors.deepOrange
                            : CategoriaIconUtils.corPorNome(categoria.nome),
                      ),
                      title: Text(_nomeCategoria(categoria, ofertas: ofertas)),
                      selected: selecionada,
                      trailing: selecionada
                          ? const Icon(Icons.check, color: Colors.green)
                          : null,
                      onTap: () {
                        Navigator.pop(contexto, (categoria, ofertas));
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && escolha != null) {
      _selecionarCategoria(escolha.$1, ofertas: escolha.$2);
    }
  }

  Widget _chipCategoria(Categoria categoria, {bool ofertas = false}) {
    final selecionada = ofertas
        ? _categoriaOfertasSelecionada
        : !_categoriaOfertasSelecionada &&
              categoriaSelecionadaId == categoria.id;

    final corDestaque = ofertas ? Colors.green.shade800 : _douradoCardapio;
    final texto = ofertas && selecionada ? Colors.white : _textoCardapio;
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: selecionada ? corDestaque : _bordaCardapio),
    );

    return Padding(
      key: ofertas
          ? _chaveOfertas
          : _chavesCategorias.putIfAbsent(categoria.id, GlobalKey.new),
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: selecionada,
        child: Material(
          color: selecionada ? corDestaque : Colors.white,
          shape: forma,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _selecionarCategoria(categoria, ofertas: ofertas),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      ofertas
                          ? Icons.card_giftcard_outlined
                          : CategoriaIconUtils.porCategoria(
                              categoria.nome,
                              categoria.icone,
                            ),
                      color: selecionada
                          ? texto
                          : ofertas
                          ? corDestaque
                          : CategoriaIconUtils.corPorNome(categoria.nome),
                      size: 17,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _nomeCategoria(categoria, ofertas: ofertas),
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: texto,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _estadoVazio() {
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Icon(
            Icons.restaurant_menu_rounded,
            size: 58,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 14),
          const Text(
            'Nenhum produto encontrado',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Não há produtos disponíveis nesta categoria no momento.',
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
            Icon(
              semCardapioPublicado
                  ? Icons.local_drink_outlined
                  : Icons.cloud_off,
              size: 56,
            ),
            const SizedBox(height: 14),
            Text(
              erro ?? 'Erro ao carregar produtos',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            if (!semCardapioPublicado) ...[
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: carregarDados,
                child: const Text('Tentar novamente'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _abrirCarteiraPelaBarra() async {
    final logado = await authStorage.estaLogado();
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (!logado) {
      AppSnackBar.aviso(context, 'Faça login para acessar sua carteira');
      return;
    }
    MainNavigationScreen.retornarComDestino(
      context,
      MainNavigationController.irParaCarteira,
    );
  }

  void _abrirPerfil() {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const PerfilScreen()),
    );
  }

  Widget _rodapeCompra(bool usaBarraPrincipal) {
    return ValueListenableBuilder<int>(
      valueListenable: CartBadgeNotifier.itensDaLojaSelecionada,
      builder: (context, quantidade, _) {
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: const Border(top: BorderSide(color: _bordaCardapio)),
          ),
          child: SafeArea(
            top: false,
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _textoCardapio,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: _fundoFoto,
                  disabledForegroundColor: _textoSecundarioCardapio,
                  minimumSize: const Size.fromHeight(44),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: quantidade <= 0
                    ? null
                    : () async {
                        final compra = CarrinhoScreen(
                          loja: widget.loja,
                          abertaNaNavegacaoPrincipal: usaBarraPrincipal,
                        );
                        if (usaBarraPrincipal) {
                          MainNavigationController.abrirTela(compra);
                        } else {
                          await Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => compra),
                          );
                          if (mounted) await carregarQuantidadeCarrinho();
                        }
                      },
                icon: Icon(
                  Icons.receipt_long_outlined,
                  color: quantidade > 0 ? _douradoCardapio : null,
                ),
                label: Text(
                  quantidade > 0 ? 'Minha compra ($quantidade)' : 'Minha compra',
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final usaBarraPrincipal =
        context.findAncestorWidgetOfExactType<MainNavigationScreen>() != null;
    return ScaffoldMessenger(
      key: _mensagensCardapio,
      child: Scaffold(
      backgroundColor: _fundoCardapio,

      appBar: ClubbarAppBar(
        titulo: widget.loja.nome,
        mostrarVoltar: true,
        usarIconePerfilNoLogin: true,
        larguraMaximaNomeSessao:
            (MediaQuery.sizeOf(context).width * 0.34).clamp(80.0, 160.0),
        onPerfilTap: usaBarraPrincipal ? null : _abrirPerfil,
        acaoCentral: TextButton(
          onPressed: () => setState(() => _emIngles = !_emIngles),
          style: TextButton.styleFrom(
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: const Size(0, 48),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.language, size: 17),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  _emIngles ? 'Português' : 'English',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        onVoltar: () {
          if (_campanhaSelecionada != null && termoBusca.trim().isEmpty && _categoriaOfertasSelecionada) {
            setState(() => _campanhaSelecionada = null);
            return;
          }
          // O cardápio é aberto pela navegação interna do Client. Fechá-la
          // primeiro evita que o navegador intercepte o retorno e mantenha a
          // tela atual visível.
          if (usaBarraPrincipal && MainNavigationController.telaInterna.value != null) {
            MainNavigationController.fecharTelaInterna();
            return;
          }

          if (widget.onVoltar != null) {
            widget.onVoltar!();
            return;
          }

          if (Navigator.canPop(context)) {
            Navigator.pop(context);
            return;
          }

          MainNavigationController.fecharTelaInterna();
        },
      ),

      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _rodapeCompra(usaBarraPrincipal),
          if (!usaBarraPrincipal)
            ClubbarNavigationBar(
              onHome: () => MainNavigationScreen.retornarComDestino(
                context,
                MainNavigationController.irParaHome,
              ),
              onCarteira: _abrirCarteiraPelaBarra,
              onCora: () => MainNavigationScreen.retornarComDestino(context, () {
                MainNavigationController.irParaHome();
                MainNavigationController.abrirTela(const AtendimentoCoraScreen());
              }),
            ),
        ],
      ),

      body: carregando
          ? const Center(child: CircularProgressIndicator())
          : erro != null
          ? Column(children: [Expanded(child: _erroWidget())])
          : Column(
              children: [
                if (_emIngles && produtos.any((p) => p.nmprodutoEn.trim().isEmpty || (p.dsproduto.trim().isNotEmpty && p.dsprodutoEn.trim().isEmpty)))
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: Text('Some items are shown in Portuguese while translations are unavailable.'),
                  ),
                if (!vendasHabilitadas)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.blue.shade100),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.storefront_outlined,
                          color: Colors.blue.shade800,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Este estabelecimento ainda está implantando o seu cardápio. Logo estará disponível para vendas.',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      Expanded(child: _campoPesquisa()),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: 'Ver todas as categorias',
                        onPressed: categorias.isEmpty ? null : _abrirCategorias,
                        icon: const Icon(Icons.grid_view_rounded, size: 20),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: _textoCardapio,
                          minimumSize: const Size(46, 46),
                          side: const BorderSide(color: _bordaCardapio),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                if (termoBusca.trim().isEmpty)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 0, 8, 10),
                    child: Row(
                      children: [
                        if (produtos.any(_temOfertaDisponivel))
                          _chipCategoria(
                            Categoria(id: 0, nome: 'Promoções/Cortesias'),
                            ofertas: true,
                          ),
                        ...categorias.map(_chipCategoria),
                      ],
                    ),
                  ),

                Expanded(
                  child: RefreshIndicator(
                    onRefresh: carregarDados,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                      children: [
                        if (termoBusca.trim().isEmpty && _categoriaOfertasSelecionada && _campanhaSelecionada == null)
                          _vitrineCampanhas()
                        else if (termoBusca.trim().isEmpty && _categoriaOfertasSelecionada && _campanhaSelecionada != null) ...[
                          Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 12), child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                '${_campanhaSelecionada!['nome'] ?? _campanhaSelecionada!['nmcampanha'] ?? 'Promoção'}',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.green.shade700),
                              ),
                              if (_campanhaSelecionada!['tipo'] == 'COMPRE_GANHE') ...[
                                const SizedBox(height: 3),
                                Text(
                                  int.tryParse('${_campanhaSelecionada!['produto_brinde_id']}') == int.tryParse('${_campanhaSelecionada!['produto_id']}')
                                      ? (_emIngles ? 'Buy 1 and get another' : 'Compre 1 e ganhe outro')
                                      : (_emIngles
                                          ? 'Buy 1 and get ${_campanhaSelecionada!['nmproduto_brinde'] ?? 'a gift'}'
                                          : 'Compre 1 e ganhe ${_campanhaSelecionada!['nmproduto_brinde'] ?? 'um brinde'}'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                                ),
                              ],
                            ],
                          )),
                          if (_produtosDaCampanha(_campanhaSelecionada!).isEmpty) _estadoVazio()
                          else Center(child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: LayoutBuilder(builder: (context, constraints) => Wrap(
                              spacing: 12,
                              alignment: WrapAlignment.center,
                              children: [
                                for (final p in _produtosDaCampanha(_campanhaSelecionada!))
                                  SizedBox(
                                    width: _produtosDaCampanha(_campanhaSelecionada!).length == 1
                                        ? (constraints.maxWidth < 340 ? constraints.maxWidth : 340)
                                        : (constraints.maxWidth - 12) / 2,
                                    child: _cardProdutoLista(p, mostrarOfertas: true,
                                      compacto: true,
                                      campanhaProdutoUnico: _produtosDaCampanha(_campanhaSelecionada!).length == 1,
                                      somenteGrupo: _campanhaSelecionada!['_grupo'] == true,
                                      campanhaSelecionada: _campanhaSelecionada),
                                  ),
                              ],
                            )),
                          )),
                        ] else if (produtosFiltrados.isEmpty)
                          _estadoVazio()
                        else if (termoBusca.trim().isEmpty && !_categoriaOfertasSelecionada) ...[
                          _vitrineProdutos(produtosFiltrados),
                          const SizedBox(height: 12),
                          Center(child: ClubbarContactLinks(
                            emailEstabelecimento: widget.loja.emailContato,
                            whatsappEstabelecimento: widget.loja.whatsapp,
                          )),
                        ] else ...[
                          ...produtosFiltrados.expand((produto) {
                            final busca = termoBusca.trim().isNotEmpty;
                            if ((busca || _categoriaOfertasSelecionada) && _grupoDisponivel(produto)) {
                              final possuiOfertaIndividual = _temOfertaIndividual(produto);
                              return [
                                _cardProdutoLista(produto, mostrarOfertas: true, somenteGrupo: !possuiOfertaIndividual),
                                if (busca) _cardProdutoLista(produto, mostrarOfertas: false),
                              ];
                            }
                            if (busca && produto.vrprecoprod > 0 && _temOfertaIndividual(produto)) {
                              return [_cardProdutoLista(produto, mostrarOfertas: true), _cardProdutoLista(produto, mostrarOfertas: false)];
                            }
                            return [_cardProdutoLista(produto)];
                          }),
                          const SizedBox(height: 4),
                          Center(
                            child: ClubbarContactLinks(
                              emailEstabelecimento: widget.loja.emailContato,
                              whatsappEstabelecimento: widget.loja.whatsapp,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
      ),
    );
  }

  Widget _cardProdutoLista(Produto produto, {bool? mostrarOfertas, bool somenteGrupo = false, bool compacto = false, bool campanhaProdutoUnico = false, Map<String, dynamic>? campanhaSelecionada}) {
    final categoriasProduto = categorias.where((categoria) => categoria.id == produto.categoriaId);
    final nomeCategoriaBusca = termoBusca.trim().isNotEmpty && categoriasProduto.isNotEmpty
        ? _nomeCategoria(categoriasProduto.first).trim()
        : '';
    final exibirOfertas = mostrarOfertas ?? _categoriaOfertasSelecionada;
    final grupo = exibirOfertas && _grupoDisponivel(produto)
        ? (campanhaSelecionada?['_grupo'] == true
            ? {...campanhaSelecionada!, 'item_grupo': (campanhaSelecionada['itens'] as List).firstWhere((i) => int.tryParse('${i['produto_id']}') == produto.produtoId)}
            : campanhaSelecionada == null ? _gruposPorProduto[produto.produtoId] : null)
        : null;
    Map<String, dynamic>? ofertaSelecionada(Map<String, dynamic>? oferta, List<String> tipos) =>
        campanhaSelecionada == null ? oferta :
        campanhaSelecionada['_grupo'] == true || campanhaSelecionada['_legado'] == true ? null :
        tipos.contains(campanhaSelecionada['tipo']) ? campanhaSelecionada : null;
    final grupoItem = grupo?['item_grupo'] as Map?;
    final grupoItemId = int.tryParse('${grupoItem?['grupoitem_id']}');
    final precoGrupo = double.tryParse('${grupoItem?['preco_promocional']}');
    final quantidadesCard = mostrarOfertas == true ? _quantidadesPromocaoBusca : quantidadesSelecionadas;
    final ofertaRoleta = ofertaSelecionada(_ofertasRoletaPorProduto[produto.produtoId], ['ROLETA']);
    final campanhaRoletaId = exibirOfertas && !somenteGrupo ? int.tryParse('${ofertaRoleta?['campanha_id']}') : null;
    final temDesconto = exibirOfertas && !somenteGrupo && produto.descontoativo && (campanhaSelecionada == null || campanhaSelecionada['_legado'] == true);

    final precoAtual = somenteGrupo ? (precoGrupo ?? produto.vrprecoprod) : temDesconto ? produto.vrprecofinal : produto.vrprecoprod;
    final campanhaCortesia = !somenteGrupo && (exibirOfertas || precoAtual <= 0)
        ? ofertaSelecionada(_cortesiasPorProduto[produto.produtoId], ['CORTESIA'])
        : null;
    final campanhaPercentual = exibirOfertas && !somenteGrupo
        ? ofertaSelecionada(_promocoesPercentuaisPorProduto[produto.produtoId], ['PERCENTUAL', 'VALOR'])
        : null;
    final percentualPromocao =
        double.tryParse('${campanhaPercentual?['percentual_desconto']}') ?? 0;
    final valorPromocao = double.tryParse('${campanhaPercentual?['valor_desconto']}') ?? 0;
    final promocaoValor = campanhaPercentual?['tipo'] == 'VALOR' && valorPromocao > 0 && valorPromocao < produto.vrprecoprod;
    final temPromocaoPercentual = promocaoValor || (percentualPromocao > 0 && percentualPromocao < 100);
    final precoPromocional =
        promocaoValor ? ((produto.vrprecoprod - valorPromocao) * 100).round() / 100 :
        ((precoAtual * (1 - percentualPromocao / 100)) * 100).round() / 100;
    final campanhaPacote = exibirOfertas && !somenteGrupo ? ofertaSelecionada(_pacotesPorProduto[produto.produtoId], ['PACOTE']) : null;
    final campanhaCompreGanhe = exibirOfertas && !somenteGrupo ? ofertaSelecionada(_compreGanhePorProduto[produto.produtoId], ['COMPRE_GANHE']) : null;
    final quantidadePacote =
        int.tryParse('${campanhaPacote?['qtitenspacote']}') ?? 0;
    final valorPacote = double.tryParse('${campanhaPacote?['vrpacote']}') ?? 0;
    final temPacote = quantidadePacote >= 2 && valorPacote > 0;
    final ehCortesiaLegada = precoAtual <= 0;
    final ehCortesia = campanhaCortesia != null || ehCortesiaLegada;
    final acoesCombinadas = exibirOfertas &&
        temPromocaoPercentual && temPacote && campanhaCortesia != null &&
        campanhaRoletaId != null && produto.cardapioItemId != null && precoAtual > 0;
    final cortesiaBloqueadaParaCliente =
        campanhaCortesia?['disponivel_para_cliente'] == false;
    final cortesiaDisponivel = campanhaCortesia != null
        ? !cortesiaBloqueadaParaCliente
        : produto.cortesiaDisponivel == true;
    final resgatandoCortesia = produtosEmAlteracao.contains(
      _chaveItemCardapio(produto),
    );

    final seloDesconto = produto.tipodesconto.toUpperCase() == 'PERCENTUAL'
        ? '${produto.vrdesconto.toStringAsFixed(0)}% OFF'
        : '${ValueFormatters.moeda(produto.vrdesconto)} OFF';

    final imagem = produto.urlfotoproduto ?? '';
    final imagensCampanhas = <String>{
      if (exibirOfertas && campanhaSelecionada == null)
        for (final campanha in [grupo, campanhaPercentual, campanhaPacote, campanhaCompreGanhe,
          campanhaCortesia, if (!somenteGrupo) _ofertasRoletaPorProduto[produto.produtoId]])
          if (campanha?['urlimagem'] != null && '${campanha!['urlimagem']}'.isNotEmpty)
            '${campanha['urlimagem']}',
    };
    String prazoCampanha(Map<String, dynamic> campanha, {bool incluirRestantes = true, bool promocao = false}) {
      final fim = campanha['mostrar_fim_cardapio'] == true
          ? HorarioBrasil.deTextoBrasil(campanha['dthrfim'])
          : null;
      String dois(int valor) => valor.toString().padLeft(2, '0');
      final restantes = incluirRestantes ? int.tryParse('${campanha['restantes']}') : null;
      final quantidade = restantes == null
          ? null
          : '$restantes ${restantes == 1 ? 'restante' : 'restantes'}';
      if (fim == null) return quantidade ?? '';
      final prazo = '${promocao ? 'Promoção válida' : 'Válida'} até ${dois(fim.day)}/${dois(fim.month)}/${fim.year}, '
          '${dois(fim.hour)}:${dois(fim.minute)}';
      return quantidade == null ? prazo : '$prazo ($quantidade)';
    }

    Widget acaoComPrazo(Map<String, dynamic>? campanha, Widget botao, {bool incluirRestantes = true, bool promocao = false, String? validadeQrCode, String? condicaoUso, bool expandirBotao = false}) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        expandirBotao ? SizedBox(width: double.infinity, child: botao) : botao,
        if (condicaoUso != null && condicaoUso.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(condicaoUso, textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade800, fontWeight: FontWeight.w600)),
        ],
        if (validadeQrCode != null && validadeQrCode.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(validadeQrCode, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10, color: Colors.black)),
        ],
        if (campanha != null && prazoCampanha(campanha, incluirRestantes: incluirRestantes, promocao: promocao).isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            prazoCampanha(campanha, incluirRestantes: incluirRestantes, promocao: promocao),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10, color: Colors.black),
          ),
        ],
      ],
    );

    final condicoes = <String, Set<String>>{};
    final validades = <String, Set<String>>{};
    void incluirCondicao(String nome, Map<String, dynamic>? campanha, {bool cortesia = false, bool exibirValidade = true}) {
      if (exibirValidade) {
        final validade = _validadeFichas(campanha, cortesia: cortesia);
        if (validade.isNotEmpty) validades.putIfAbsent(validade, () => <String>{}).add(nome);
      }
      if (campanha == null) return;
      final texto = condicaoPromocao(campanha, emIngles: _emIngles);
      if (texto.isNotEmpty) condicoes.putIfAbsent(texto, () => <String>{}).add(nome);
    }
    if (grupo != null) incluirCondicao('${grupo['nome']}', grupo, exibirValidade: false);
    if (temPromocaoPercentual || temDesconto) incluirCondicao(_emIngles ? 'Discount' : 'Desconto', campanhaPercentual, exibirValidade: false);
    if (temPacote) incluirCondicao(_emIngles ? 'Bundle' : 'Pacote', campanhaPacote, exibirValidade: false);
    if (ehCortesia) incluirCondicao(_emIngles ? 'Complimentary' : 'Cortesia', campanhaCortesia, cortesia: true, exibirValidade: false);
    if (campanhaCompreGanhe != null) incluirCondicao(_emIngles ? 'Buy and get' : 'Compre e ganhe', campanhaCompreGanhe, exibirValidade: false);
    if (campanhaRoletaId != null && precoAtual > 0 && produto.cardapioItemId != null) {
      incluirCondicao(_emIngles ? 'Wheel' : 'Roleta', ofertaRoleta, exibirValidade: false);
    }

    Widget informacoesCortesia() => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
                                const SizedBox(height: 2),
                                Text(
                                  'Cortesia',
                                  style: TextStyle(
                                    color: Colors.green.shade700,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                if (campanhaCortesia != null) ...[
                                  Text(
                                    campanhaCortesia['permitir_novo_apos_retirada'] == true
                                        ? 'Resgate novamente após retirar a cortesia anterior.'
                                        : 'Limite de 1 resgate por pessoa.',
                                    style: TextStyle(color: Colors.green.shade700, fontSize: 10, fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 2),
                                ],
                                if (cortesiaBloqueadaParaCliente || !cortesiaDisponivel) Text(
                                  cortesiaBloqueadaParaCliente
                                      ? (campanhaCortesia?['cortesia_na_carteira'] == false)
                                            ? 'Você já resgatou sua cortesia nesta promoção.'
                                            : 'Você já resgatou esta cortesia.'
                                      : 'Cortesias esgotadas',
                                  style: TextStyle(
                                    color: cortesiaBloqueadaParaCliente
                                        ? Colors.red.shade700
                                        : Colors.green.shade700,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
      ],
    );

    Widget precoPromocionalEmDuasLinhas(double original, String promocao, {bool mostrarRotulo = true}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${ValueFormatters.moeda(original)} por unidade',
            style: const TextStyle(color: Colors.grey, fontSize: 11, decoration: TextDecoration.lineThrough)),
        Text(mostrarRotulo ? 'Promoção: $promocao' : promocao,
            style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.w900)),
      ],
    );

    Widget preco() => Align(
      alignment: Alignment.centerLeft,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: ehCortesia && precoAtual <= 0
                                        ? const SizedBox.shrink()
                                        : exibirOfertas && ehCortesia &&
                                            !temPacote && !temPromocaoPercentual &&
                                            campanhaCompreGanhe == null && campanhaRoletaId == null
                                        ? Text('${ValueFormatters.moeda(precoAtual)} por unidade',
                                            style: const TextStyle(color: Colors.grey, fontSize: 11, decoration: TextDecoration.lineThrough))
                                        : exibirOfertas && temPacote && !temPromocaoPercentual
                                        ? precoPromocionalEmDuasLinhas(precoAtual, '$quantidadePacote unidades - ${ValueFormatters.moeda(valorPacote)}', mostrarRotulo: false)
                                        : temPromocaoPercentual
                                        ? precoPromocionalEmDuasLinhas(promocaoValor ? produto.vrprecoprod : precoAtual, ValueFormatters.moeda(precoPromocional), mostrarRotulo: false)
                                        : somenteGrupo && precoGrupo != null && precoGrupo < produto.vrprecoprod
                                        ? precoPromocionalEmDuasLinhas(produto.vrprecoprod, ValueFormatters.moeda(precoAtual))
                                        : temDesconto
                                        ? precoPromocionalEmDuasLinhas(produto.vrprecoprod, ValueFormatters.moeda(precoAtual))
                                        : Text(
                                            ValueFormatters.moeda(precoAtual),
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.black,
                                            ),
                                          ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        shape: _formatoCard,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final url in imagensCampanhas)
              Image.network(Produto.buildUrl(url)!, height: 100, fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox.shrink()),
            if (grupo != null && !somenteGrupo) Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Text('${grupo['nome']}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green))),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_nomeProduto(produto),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  if (nomeCategoriaBusca.isNotEmpty)
                    Text(nomeCategoriaBusca,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                  if (_descricaoProduto(produto).trim().isNotEmpty) ...[
                    const SizedBox(height: 3),
                    _DescricaoExpansivel(
                      key: ValueKey('descricao-${produto.produtoId}'),
                      descricao: _descricaoProduto(produto),
                    ),
                  ],
                  if (!somenteGrupo && campanhaSelecionada?['tipo'] != 'PACOTE' && campanhaSelecionada?['tipo'] != 'COMPRE_GANHE' && campanhaSelecionada?['tipo'] != 'CORTESIA') for (final aviso in validades.entries)
                    _avisoValidade(validades.length == 1
                        ? aviso.key
                        : '${aviso.value.join(' / ')} — ${aviso.key}'),
                  const SizedBox(height: 6),
                  if (!acoesCombinadas && precoAtual > 0 && produto.cardapioItemId != null && campanhaRoletaId != null) ...[
                    Align(
                      alignment: Alignment.centerRight,
                      child: acaoComPrazo(
                        ofertaRoleta,
                        OutlinedButton.icon(
                          onPressed: vendasHabilitadas && !resgatandoCortesia
                              ? () => _abrirRoleta(produto, campanhaRoletaId)
                              : null,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: Image.asset(imagemRoleta, width: 20, height: 20,
                              semanticLabel: 'Roleta de descontos'),
                          label: Text(_resultadosRoleta[produto.produtoId] == null
                              ? 'Girar'
                              : _resultadosRoleta[produto.produtoId]!.percentual == 0
                                  ? 'Sem desconto'
                                  : '${_resultadosRoleta[produto.produtoId]!.percentual}% OFF',
                            style: const TextStyle(fontSize: 12)),
                        ), incluirRestantes: false,
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  if (compacto) ...[
                    AspectRatio(
                      aspectRatio: campanhaProdutoUnico ? 1.6 : 1,
                      child: _imagemProdutoCard(
                        imagem: imagem,
                        temDesconto: temDesconto,
                        seloDesconto: seloDesconto,
                        ajustarImagem: campanhaProdutoUnico,
                        onTap: () => _abrirDetalhesProduto(produto),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (compacto && campanhaSelecionada?['tipo'] == 'COMPRE_GANHE' && campanhaCompreGanhe != null)
                      Row(children: [
                        Expanded(child: preco()),
                        _controleQuantidadeProduto(produto, compacto: true, quantidades: _quantidadesCompreGanhe),
                      ])
                    else if ((somenteGrupo && !ehCortesia) ||
                        (temPromocaoPercentual && campanhaSelecionada != null) ||
                        (campanhaSelecionada?['tipo'] == 'ROLETA' && campanhaRoletaId != null))
                      Row(children: [
                        Expanded(child: preco()),
                        _controleQuantidadeProduto(produto, compacto: true, quantidades: quantidadesCard),
                      ])
                    else preco(),
                    if (ehCortesia) informacoesCortesia(),
                    if (!acoesCombinadas && (temPromocaoPercentual ||
                        (!ehCortesia && !(exibirOfertas &&
                            (campanhaCompreGanhe != null || temPacote))))) ...[
                      const SizedBox(height: 6),
                      if (!somenteGrupo && !(temPromocaoPercentual && campanhaSelecionada != null) && campanhaSelecionada?['tipo'] != 'ROLETA') ...[
                        _controleQuantidadeProduto(produto, compacto: true, quantidades: quantidadesCard),
                        const SizedBox(height: 6),
                      ],
                      SizedBox(width: double.infinity, child: acaoComPrazo(
                        temPromocaoPercentual ? campanhaPercentual : somenteGrupo ? grupo : null,
                        _botaoAdicionarProduto(
                          produto,
                          promocao: temPromocaoPercentual || somenteGrupo,
                        compraPromocaoSelecionada: (temPromocaoPercentual || somenteGrupo) && campanhaSelecionada != null,
                          estiloCampanha: campanhaSelecionada?['tipo'] == 'ROLETA',
                          grupoItemId: somenteGrupo ? grupoItemId : null,
                          precoNormal: !exibirOfertas || somenteGrupo,
                          quantidades: quantidadesCard,
                          campanhaId: int.tryParse('${campanhaPercentual?['campanha_id']}'),
                        ),
                        expandirBotao: somenteGrupo || (temPromocaoPercentual && campanhaSelecionada != null) || campanhaSelecionada?['tipo'] == 'ROLETA',
                        incluirRestantes: campanhaSelecionada == null,
                        promocao: campanhaSelecionada != null,
                        condicaoUso: campanhaSelecionada != null && (campanhaPercentual != null || somenteGrupo && grupo != null)
                            ? condicaoPromocao(campanhaPercentual ?? grupo!, emIngles: _emIngles) : null,
                        validadeQrCode: _validadeQrCode(temPromocaoPercentual ? campanhaPercentual : somenteGrupo ? grupo : null),
                      )),
                    ],
                  ] else Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 80,
                        height: 80,
                        child: _imagemProdutoCard(
                          imagem: imagem,
                          temDesconto: temDesconto,
                          seloDesconto: seloDesconto,
                          onTap: () => _abrirDetalhesProduto(produto),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 90),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              preco(),
                              if (ehCortesia) informacoesCortesia(),
                            ],
                          ),
                        ),
                      ),
                      if (!acoesCombinadas && (temPromocaoPercentual ||
                          (!ehCortesia &&
                              !(exibirOfertas &&
                                  (campanhaCompreGanhe != null || temPacote))))) ...[
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 90),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _controleQuantidadeProduto(produto, compacto: true, quantidades: quantidadesCard),
                            const SizedBox(height: 4),
                            SizedBox(
                              width: 112,
                              child: acaoComPrazo(
                                temPromocaoPercentual ? campanhaPercentual : somenteGrupo ? grupo : null,
                                _botaoAdicionarProduto(
                                  produto,
                                  promocao: temPromocaoPercentual || somenteGrupo,
                                  compraPromocaoSelecionada: temPromocaoPercentual || somenteGrupo,
                                  estiloCampanha: campanhaRoletaId != null,
                                  grupoItemId: somenteGrupo ? grupoItemId : null,
                                  precoNormal: !exibirOfertas || somenteGrupo,
                                  quantidades: quantidadesCard,
                                  campanhaId: int.tryParse('${campanhaPercentual?['campanha_id']}'),
                                ),
                                incluirRestantes: false,
                                promocao: temPromocaoPercentual || somenteGrupo,
                                expandirBotao: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ],
                    ],
                  ),
                  if (!compacto && !acoesCombinadas && (temPromocaoPercentual ||
                      (!ehCortesia && !(exibirOfertas &&
                          (campanhaCompreGanhe != null || temPacote))))) ...[
                    const SizedBox(height: 4),
                    Center(
                      child: Text(
                        _validadeQrCode(temPromocaoPercentual ? campanhaPercentual : somenteGrupo ? grupo : null).replaceAll('\n', ' '),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 10, color: Colors.black),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (!somenteGrupo && grupoItemId != null && precoGrupo != null && precoGrupo < produto.vrprecoprod)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: ElevatedButton.icon(
                  onPressed: vendasHabilitadas && !produtosEmAlteracao.contains(_chaveItemCardapio(produto))
                      ? () => adicionarProdutoAoCarrinho(produto, quantidade: 1, grupoItemId: grupoItemId,
                          ignorarBeneficioAutomatico: true, precoNormal: true)
                      : null,
                  icon: const Icon(Icons.add_circle_outline, size: 16),
                  label: Text('Comprar pela campanha: ${ValueFormatters.moeda(precoGrupo)}'),
                  style: _estiloBotaoProduto(fundo: Colors.green.shade700, texto: Colors.white, tamanhoFonte: 12),
                ),
              ),
            if (acoesCombinadas)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    acaoComPrazo(campanhaPercentual, ElevatedButton.icon(
                      onPressed: vendasHabilitadas && !resgatandoCortesia
                          ? () => adicionarProdutoAoCarrinho(produto, quantidade: 1,
                              campanhaId: int.tryParse('${campanhaPercentual?['campanha_id']}'))
                          : null,
                      icon: const Icon(Icons.add_circle_outline, size: 16),
                      label: Text('Comprar 1 por ${ValueFormatters.moeda(precoPromocional)}'),
                      style: _estiloBotaoProduto(fundo: Colors.green.shade700, texto: Colors.white, tamanhoFonte: 12),
                    ), incluirRestantes: false, promocao: true,
                      validadeQrCode: _validadeQrCode(campanhaPercentual)),
                    const SizedBox(height: 6),
                    acaoComPrazo(campanhaCortesia, _acoesDoProduto(
                      produto: produto, campanhaPacote: campanhaPacote,
                      campanhaPercentual: campanhaPercentual, quantidadePacote: quantidadePacote,
                      valorPacote: valorPacote, temPacote: false, temPromocaoPercentual: false,
                      ehCortesia: true, cortesiaDisponivel: cortesiaDisponivel,
                      resgatandoCortesia: resgatandoCortesia, campanhaCortesia: campanhaCortesia,
                      cortesiaSimplificada: true,
                    ), incluirRestantes: false, promocao: true,
                      validadeQrCode: _validadeQrCode(campanhaCortesia, cortesia: true)),
                    const SizedBox(height: 6),
                    acaoComPrazo(campanhaPacote, ElevatedButton.icon(
                      onPressed: vendasHabilitadas && !resgatandoCortesia
                          ? () => adicionarProdutoAoCarrinho(produto, quantidade: 1,
                              campanhaId: int.tryParse('${campanhaPacote?['campanha_id']}'))
                          : null,
                      icon: const Icon(Icons.add_circle_outline, size: 16),
                      label: Text('Comprar $quantidadePacote por ${ValueFormatters.moeda(valorPacote)}'),
                      style: _estiloBotaoProduto(fundo: Colors.green.shade700, texto: Colors.white, tamanhoFonte: 12),
                    ), incluirRestantes: false, promocao: true,
                      validadeQrCode: _validadeQrCode(campanhaPacote)),
                    const SizedBox(height: 6),
                    acaoComPrazo(_ofertasRoletaPorProduto[produto.produtoId], OutlinedButton.icon(
                      onPressed: vendasHabilitadas && !resgatandoCortesia
                          ? () => _abrirRoleta(produto, campanhaRoletaId)
                          : null,
                      icon: Image.asset(imagemRoleta, width: 20, height: 20, semanticLabel: 'Roleta de descontos'),
                      label: Text(_resultadosRoleta[produto.produtoId] == null
                          ? 'Girar roleta'
                          : _resultadosRoleta[produto.produtoId]!.percentual == 0
                              ? 'Roleta: sem desconto'
                              : 'Roleta: ${_resultadosRoleta[produto.produtoId]!.percentual}% OFF'),
                    )),
                  ],
                ),
              ),
            if (!acoesCombinadas && (temPacote || ehCortesia))
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (temPacote)
                      Expanded(
                        child: acaoComPrazo(campanhaPacote, _opcoesDeCompra(
                          produto: produto,
                          campanhaPacote: campanhaPacote,
                          campanhaPercentual: campanhaPercentual,
                          quantidadePacote: quantidadePacote,
                          valorPacote: valorPacote,
                          temPacote: temPacote,
                          temPromocaoPercentual: temPromocaoPercentual,
                        ),
                          incluirRestantes: false,
                          promocao: true,
                          validadeQrCode: campanhaPacote != null ? _validadeQrCode(campanhaPacote) : null),
                      ),
                    if (temPacote && ehCortesia) const SizedBox(width: 8),
                    if (ehCortesia)
                      Expanded(
                        child: acaoComPrazo(campanhaCortesia, _acoesDoProduto(
                          produto: produto,
                          campanhaPacote: campanhaPacote,
                          campanhaPercentual: campanhaPercentual,
                          quantidadePacote: quantidadePacote,
                          valorPacote: valorPacote,
                          temPacote: false,
                          temPromocaoPercentual: false,
                          ehCortesia: ehCortesia,
                          cortesiaDisponivel: cortesiaDisponivel,
                          resgatandoCortesia: resgatandoCortesia,
                          campanhaCortesia: campanhaCortesia,
                          cortesiaSimplificada: true,
                        ),
                          incluirRestantes: false,
                          promocao: true,
                          validadeQrCode: _validadeQrCode(campanhaCortesia, cortesia: true)),
                      ),
                  ],
                ),
              ),
            if (campanhaCompreGanhe != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (campanhaSelecionada?['tipo'] != 'COMPRE_GANHE') Text(
                      'Compre 1 e ganhe ${int.tryParse('${campanhaCompreGanhe['produto_brinde_id']}') == produto.produtoId ? 'outro' : campanhaCompreGanhe['nmproduto_brinde'] ?? 'um brinde'}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    if (campanhaSelecionada?['tipo'] != 'COMPRE_GANHE') const SizedBox(height: 6),
                    if (!(compacto && campanhaSelecionada?['tipo'] == 'COMPRE_GANHE'))
                      Align(
                        alignment: Alignment.centerRight,
                        child: _controleQuantidadeProduto(produto, compacto: true, quantidades: _quantidadesCompreGanhe),
                      ),
                    const SizedBox(height: 6),
                    acaoComPrazo(
                  campanhaCompreGanhe,
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: vendasHabilitadas && !resgatandoCortesia
                          ? () => adicionarProdutoAoCarrinho(
                              produto,
                              quantidade: _quantidadesCompreGanhe[_chaveItemCardapio(produto)] ?? 1,
                              campanhaId: int.tryParse('${campanhaCompreGanhe['campanha_id']}'),
                              quantidadesParaResetar: _quantidadesCompreGanhe,
                            )
                          : null,
                      child: int.tryParse('${campanhaCompreGanhe['produto_brinde_id']}') == produto.produtoId
                          ? const Text('Comprar promoção', textAlign: TextAlign.center)
                          : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.card_giftcard_rounded, size: 18),
                          const SizedBox(width: 8),
                          const Flexible(child: Text('Comprar promoção', textAlign: TextAlign.center)),
                        ],
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  promocao: true,
                  incluirRestantes: false,
                  validadeQrCode: _validadeQrCode(campanhaCompreGanhe),
                    ),
                  ],
                ),
              ),
            if (condicoes.isNotEmpty && !((temPromocaoPercentual || somenteGrupo) && campanhaSelecionada != null))
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: condicoes.entries.map((entry) => Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      condicoes.length == 1 ? entry.key : '${entry.value.join(' / ')} — ${entry.key}',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade800, fontWeight: FontWeight.w600),
                    ),
                  )).toList(),
                ),
              ),
            if (_validadeEvento != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Text(
                  _emIngles
                      ? 'Unused event vouchers expire when the event ends on $_validadeEvento. Other offer conditions also apply.'
                      : 'Fichas não utilizadas expiram ao término do evento, em $_validadeEvento. As demais condições da oferta também se aplicam.',
                  style: const TextStyle(fontSize: 12, color: Colors.black, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _opcoesDeCompra({
    required Produto produto,
    required Map<String, dynamic>? campanhaPacote,
    required Map<String, dynamic>? campanhaPercentual,
    required int quantidadePacote,
    required double valorPacote,
    required bool temPacote,
    required bool temPromocaoPercentual,
  }) {
    final chave = _chaveItemCardapio(produto);
    final podeComprar = vendasHabilitadas && !produtosEmAlteracao.contains(chave);
    final pacoteId = int.tryParse('${campanhaPacote?['campanha_id']}');

    Widget adicionar(VoidCallback? acao, Color cor, {String texto = 'Comprar'}) => TextButton(
      onPressed: acao,
      child: Text(texto, maxLines: 1, softWrap: false),
      style: TextButton.styleFrom(
        foregroundColor: cor,
        disabledForegroundColor: cor.withValues(alpha: 0.5),
        padding: const EdgeInsets.symmetric(horizontal: 3),
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );

    Widget faixa({required Color fundo, required Widget conteudo}) => SizedBox(
      height: 40,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(fit: BoxFit.scaleDown, child: conteudo),
        ),
      ),
    );

    Widget pacote() => faixa(
      fundo: Colors.green.shade700,
      conteudo: adicionar(
        !podeComprar || pacoteId == null ? null : () => adicionarProdutoAoCarrinho(
          produto, quantidade: 1, campanhaId: pacoteId),
        Colors.white,
        texto: 'Comprar promoção',
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        pacote(),
      ],
    );
  }

  ButtonStyle _estiloBotaoProduto({
    required Color fundo,
    required Color texto,
    required double tamanhoFonte,
    Color? fundoDesabilitado,
    Color? textoDesabilitado,
  }) {
    return ElevatedButton.styleFrom(
      backgroundColor: fundo,
      foregroundColor: texto,
      disabledBackgroundColor: fundoDesabilitado ?? Colors.grey.shade300,
      disabledForegroundColor: textoDesabilitado ?? Colors.grey.shade600,
      elevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      textStyle: TextStyle(fontSize: tamanhoFonte, fontWeight: FontWeight.w800),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  Widget _botaoAdicionarProduto(
    Produto produto, {
    bool promocao = false,
    bool precoNormal = false,
    bool compraPromocaoSelecionada = false,
    bool estiloCampanha = false,
    bool vitrine = false,
    Map<int, int>? quantidades,
    int? campanhaId,
    int? grupoItemId,
  }) {
    final chave = _chaveItemCardapio(produto);
    final podeComprar =
        vendasHabilitadas &&
        !produtosEmAlteracao.contains(chave) &&
        (!promocao || campanhaId != null || grupoItemId != null);
    final VoidCallback? comprar = !podeComprar
            ? null
            : () => adicionarProdutoAoCarrinho(
                produto,
                quantidade: (quantidades ?? quantidadesSelecionadas)[chave] ?? 1,
                campanhaId: campanhaId,
                grupoItemId: grupoItemId,
                ignorarBeneficioAutomatico: precoNormal,
                precoNormal: precoNormal,
                quantidadesParaResetar: quantidades,
              );
    final estilo = _estiloBotaoProduto(
      fundo: promocao || estiloCampanha
          ? Colors.green.shade700
          : (vitrine ? _douradoCardapio : const Color(0xFFFFD166)),
      texto: promocao || estiloCampanha ? Colors.white : Colors.black,
      tamanhoFonte: vitrine ? 13 : 11,
    );
    return ConstrainedBox(
      constraints: vitrine
          ? const BoxConstraints(minHeight: 44)
          : const BoxConstraints.tightFor(height: 34),
      child: compraPromocaoSelecionada || estiloCampanha ? ElevatedButton(
        onPressed: comprar,
        style: estilo,
        child: Text(compraPromocaoSelecionada ? 'Comprar promoção' : 'Comprar'),
      ) : ElevatedButton.icon(
        onPressed: comprar,
        icon: const Icon(Icons.add_circle_outline, size: 16),
        label: const Text('Comprar'),
        style: estilo,
      ),
    );
  }

  Widget _acoesDoProduto({
    required Produto produto,
    required Map<String, dynamic>? campanhaPacote,
    required Map<String, dynamic>? campanhaPercentual,
    required int quantidadePacote,
    required double valorPacote,
    required bool temPacote,
    required bool temPromocaoPercentual,
    required bool ehCortesia,
    required bool cortesiaDisponivel,
    required bool resgatandoCortesia,
    required Map<String, dynamic>? campanhaCortesia,
    bool cortesiaSimplificada = false,
  }) {
    final emAlteracao = produtosEmAlteracao.contains(
      _chaveItemCardapio(produto),
    );
    final podeComprar = vendasHabilitadas && !emAlteracao;

    final restantesCortesia = int.tryParse('${campanhaCortesia?['restantes']}');
    final textoRestantes = restantesCortesia == null
        ? ''
        : '\n($restantesCortesia ${restantesCortesia == 1 ? 'restante' : 'restantes'})';
    final botaoCortesia = cortesiaSimplificada ? ElevatedButton(
      onPressed: !vendasHabilitadas || resgatandoCortesia || !cortesiaDisponivel
          ? null : () => resgatarCortesiaProduto(produto, campanhaCortesia),
      style: _estiloBotaoProduto(fundo: Colors.green.shade700, texto: Colors.white, tamanhoFonte: 12),
      child: const Text('Resgatar cortesia', textAlign: TextAlign.center),
    ) : ElevatedButton.icon(
      onPressed: !vendasHabilitadas || resgatandoCortesia || !cortesiaDisponivel
          ? null
          : () => resgatarCortesiaProduto(produto, campanhaCortesia),
      icon: resgatandoCortesia
          ? const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(Icons.redeem_rounded, size: 16),
      label: Text('Resgatar cortesia$textoRestantes', textAlign: TextAlign.center),
      style: _estiloBotaoProduto(
        fundo: Colors.green.shade700,
        texto: Colors.white,
        tamanhoFonte: 12,
      ).copyWith(padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      )),
    );

    final botaoPacote = ElevatedButton.icon(
      onPressed: !podeComprar
          ? null
          : () => adicionarProdutoAoCarrinho(
              produto,
              quantidade: 1,
              campanhaId: int.tryParse('${campanhaPacote!['campanha_id']}'),
            ),
      icon: const Icon(Icons.local_offer_rounded, size: 16),
      label: const Text('Comprar promoção'),
      style: _estiloBotaoProduto(
        fundo: Colors.green.shade700,
        texto: Colors.white,
        tamanhoFonte: 11,
      ),
    );

    final botaoPromocaoPercentual = ElevatedButton.icon(
      onPressed: !podeComprar
          ? null
          : () => adicionarProdutoAoCarrinho(
              produto,
              quantidade:
                  quantidadesSelecionadas[_chaveItemCardapio(produto)] ?? 1,
              campanhaId: int.tryParse('${campanhaPercentual!['campanha_id']}'),
            ),
      icon: const Icon(Icons.percent_rounded, size: 17),
      label: const Text('Comprar promoção'),
      style: _estiloBotaoProduto(
        fundo: Colors.green.shade700,
        texto: Colors.white,
        tamanhoFonte: 11,
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (temPacote) ...[
          SizedBox(width: double.infinity, height: 38, child: botaoPacote),
          const SizedBox(height: 6),
        ],
        if (temPromocaoPercentual) ...[
          SizedBox(
            width: double.infinity,
            height: 38,
            child: botaoPromocaoPercentual,
          ),
          const SizedBox(height: 6),
        ],
        if (ehCortesia) ...[
          SizedBox(width: double.infinity, child: botaoCortesia),
        ],
      ],
    );
  }

  Future<void> _abrirDetalhesProduto(Produto produto) async {
    final quantidade = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => ProdutoCompartilhadoScreen(
          produtoId: produto.produtoId,
          lojaId: widget.loja.id,
          abertoDoCardapio: true,
        ),
      ),
    );
    if (!mounted || quantidade == null) return;
    await carregarQuantidadeCarrinho();
    if (!mounted) return;
    _confirmarCompra(
      quantidade == 1
          ? 'Produto incluído na compra.'
          : '$quantidade produtos incluídos na compra.',
    );
  }

  Widget _imagemProdutoCard({
    required String imagem,
    required bool temDesconto,
    required String seloDesconto,
    required VoidCallback onTap,
    bool ajustarImagem = false,
  }) {
    final borda = BorderRadius.circular(10);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: borda,
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: ClipRRect(
        borderRadius: borda,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              imagem.isEmpty
                  ? ColoredBox(
                      color: Colors.grey.shade100,
                      child: const Icon(Icons.fastfood_outlined, size: 34),
                    )
                  : ColoredBox(
                      color: Colors.white,
                      child: Image.network(
                        imagem,
                        fit: ajustarImagem ? BoxFit.contain : BoxFit.cover,
                        filterQuality: FilterQuality.medium,
                        errorBuilder: (_, _, _) => ColoredBox(
                          color: Colors.grey.shade100,
                          child: const Icon(
                            Icons.image_not_supported_outlined,
                            size: 30,
                          ),
                        ),
                      ),
                    ),
              if (temDesconto)
                Positioned(
                  left: 7,
                  top: 7,
                  child: _seloProduto(seloDesconto, Colors.red),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _seloProduto(String texto, Color cor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: cor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        texto,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _controleQuantidadeProduto(Produto produto, {Color? fundo, Color? cor, bool compacto = false, Map<int, int>? quantidades}) {
    final chaveItem = _chaveItemCardapio(produto);
    final selecao = quantidades ?? quantidadesSelecionadas;
    final quantidade = selecao[chaveItem] ?? 1;
    final alterando = produtosEmAlteracao.contains(chaveItem);

    return Container(
      decoration: BoxDecoration(
        color: fundo ?? Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Diminuir quantidade',
            constraints: compacto ? const BoxConstraints(minWidth: 32, minHeight: 36) : null,
            padding: compacto ? EdgeInsets.zero : null,
            color: cor,
            disabledColor: cor?.withValues(alpha: 0.5),
            onPressed: vendasHabilitadas && !alterando && quantidade > 1
                ? () => setState(
                    () => selecao[chaveItem] = quantidade - 1,
                  )
                : null,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_rounded, size: 19),
          ),
          SizedBox(
            width: 22,
            child: Center(
              child: alterando
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      '$quantidade',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: cor,
                      ),
                    ),
            ),
          ),
          IconButton(
            tooltip: 'Aumentar quantidade',
            constraints: compacto ? const BoxConstraints(minWidth: 32, minHeight: 36) : null,
            padding: compacto ? EdgeInsets.zero : null,
            color: cor,
            disabledColor: cor?.withValues(alpha: 0.5),
            onPressed: vendasHabilitadas && !alterando
                ? () => setState(
                    () => selecao[chaveItem] = quantidade + 1,
                  )
                : null,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_rounded, size: 19),
          ),
        ],
      ),
    );
  }
}

