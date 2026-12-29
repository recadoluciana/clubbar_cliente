import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../../services/main_navigation_controller.dart';
import '../../services/carteira_badge_notifier.dart';
import 'carteira_fichas_loja_screen.dart';
import '../../widgets/clubbar_app_bar.dart';

import 'package:clubbar_cliente/config/app_config.dart';

class CarteiraScreen extends StatefulWidget {
  final int? lojaSelecionadaId;
  final String? nomeLojaSelecionada;

  /// Quando a carteira é aberta a partir do detalhe de uma loja, abre a
  /// lista de itens daquela loja sem passar pelo resumo geral.
  final bool abrirItensDaLojaDiretamente;
  final VoidCallback? onVoltarDaLoja;

  const CarteiraScreen({
    super.key,
    this.lojaSelecionadaId,
    this.nomeLojaSelecionada,
    this.abrirItensDaLojaDiretamente = false,
    this.onVoltarDaLoja,
  });

  @override
  State<CarteiraScreen> createState() => _CarteiraScreenState();
}

class _CarteiraScreenState extends State<CarteiraScreen> {
  final apiService = ApiService();
  final authStorage = AuthStorage();

  static final String baseUrl = AppConfig.apiBaseUrl;

  bool carregando = true;
  String? erro;
  int? clienteId;
  String nomeCliente = '';

  List<Map<String, dynamic>> itensPendentes = [];
  List<Map<String, dynamic>> lojasResumo = [];
  bool _itensDaLojaAbertos = false;

  @override
  void initState() {
    super.initState();
    carregarTela();
  }

  Future<void> carregarTela() async {
    setState(() {
      carregando = true;
      erro = null;
    });

    try {
      final idCliente = await authStorage.obterClienteId();

      if (idCliente == null || idCliente == 0) {
        throw Exception('Cliente não identificado. Faça login novamente.');
      }

      clienteId = idCliente;
      nomeCliente = await authStorage.obterNmcliente() ?? 'não identificado';

      final itens = await apiService.buscarPendentes(
        clienteId: idCliente,
        lojaId: widget.lojaSelecionadaId ?? 0,
      );
      if (!mounted) return;

      final resumo = _agruparPorLoja(itens);

      setState(() {
        itensPendentes = itens;
        lojasResumo = resumo;
        carregando = false;
      });

      CarteiraBadgeNotifier.atualizar();
      _atualizarBadgeDaLojaSelecionada(resumo);
      _abrirItensDaLojaSeNecessario(resumo);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        erro = apiService.mensagemErroAmigavel(e);
        itensPendentes = [];
        lojasResumo = [];
        carregando = false;
      });
      if (widget.lojaSelecionadaId != null) {
        CarteiraBadgeNotifier.atualizarItensDaLojaSelecionada(0);
      }
    }
  }

  void _abrirItensDaLojaSeNecessario(List<Map<String, dynamic>> resumo) {
    if (!widget.abrirItensDaLojaDiretamente || _itensDaLojaAbertos) return;

    final lojaId = widget.lojaSelecionadaId;
    if (lojaId == null) return;

    final loja = resumo.cast<Map<String, dynamic>?>().firstWhere(
      (item) => item?['loja_id'] == lojaId,
      orElse: () => null,
    );
    if (loja == null) return;

    final itens = List<Map<String, dynamic>>.from(loja['itens'] as List);
    _itensDaLojaAbertos = true;
    final nomeLoja = (loja['nmloja'] ?? widget.nomeLojaSelecionada ?? 'Loja')
        .toString();
    final logoLoja = _buildImageUrl((loja['urllogoloja'] ?? '').toString());
    final onVoltar =
        widget.onVoltarDaLoja ?? MainNavigationController.fecharTelaInterna;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      MainNavigationController.abrirTela(
        CarteiraFichasLojaScreen(
          nomeLoja: nomeLoja,
          logoLoja: logoLoja,
          nomeCliente: nomeCliente,
          itens: itens,
          onAtualizar: () => recarregarItensDaLoja(lojaId),
          onVoltar: onVoltar,
        ),
      );
    });
  }

  Future<List<Map<String, dynamic>>> recarregarItensDaLoja(
    int lojaId, {
    String? tipo,
  }) async {
    if (clienteId == null) return [];

    final itens = await apiService.buscarPendentes(
      clienteId: clienteId!,
      lojaId: widget.lojaSelecionadaId ?? 0,
    );

    final resumo = _agruparPorLoja(itens);

    if (mounted) {
      setState(() {
        itensPendentes = itens;
        lojasResumo = resumo;
      });
    }

    CarteiraBadgeNotifier.atualizar();
    _atualizarBadgeDaLojaSelecionada(resumo);

    final lojaAtualizada = resumo.where((l) => l['loja_id'] == lojaId).toList();

    if (lojaAtualizada.isEmpty) {
      return [];
    }

    final itensLoja = List<Map<String, dynamic>>.from(
      lojaAtualizada.first['itens'],
    );

    if (tipo == 'I') {
      return itensLoja.where((item) {
        return (item['idtipoproduto'] ?? '').toString().toUpperCase() == 'I';
      }).toList();
    }

    if (tipo == 'P') {
      return itensLoja.where((item) {
        return (item['idtipoproduto'] ?? '').toString().toUpperCase() != 'I';
      }).toList();
    }

    return itensLoja;
  }

  void _atualizarBadgeDaLojaSelecionada(List<Map<String, dynamic>> resumo) {
    final lojaId = widget.lojaSelecionadaId;
    if (lojaId == null) return;

    final loja = resumo.cast<Map<String, dynamic>?>().firstWhere(
      (item) => item?['loja_id'] == lojaId,
      orElse: () => null,
    );
    final quantidade = int.tryParse('${loja?['total_itens'] ?? 0}') ?? 0;
    CarteiraBadgeNotifier.atualizarItensDaLojaSelecionada(quantidade);
  }

  List<Map<String, dynamic>> _agruparPorLoja(List<Map<String, dynamic>> itens) {
    final Map<int, Map<String, dynamic>> agrupado = {};

    for (final item in itens) {
      final lojaId = int.tryParse('${item['loja_id'] ?? 0}') ?? 0;
      final nomeLoja = (item['nmloja'] ?? 'Loja').toString();
      final logoLoja = (item['urllogoloja'] ?? '').toString();
      final qtd = int.tryParse('${item['qtitvenda'] ?? 0}') ?? 0;

      if (!agrupado.containsKey(lojaId)) {
        agrupado[lojaId] = {
          'loja_id': lojaId,
          'nmloja': nomeLoja,
          'urllogoloja': logoLoja,
          'total_itens': 0,
          'itens': <Map<String, dynamic>>[],
          'total_produtos': 0,
          'total_ingressos': 0,
        };
      }

      agrupado[lojaId]!['total_itens'] =
          (agrupado[lojaId]!['total_itens'] as int) + qtd;

      final tipo = (item['idtipoproduto'] ?? '').toString().trim().toUpperCase();

      if (tipo == 'I') {
        agrupado[lojaId]!['total_ingressos'] =
            (agrupado[lojaId]!['total_ingressos'] as int) + qtd;
      } else {
        agrupado[lojaId]!['total_produtos'] =
            (agrupado[lojaId]!['total_produtos'] as int) + qtd;
      }

      (agrupado[lojaId]!['itens'] as List<Map<String, dynamic>>).add(item);
    }

    return agrupado.values.toList();
  }

  String _buildImageUrl(String path) {
    if (path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    return '$baseUrl$path';
  }

  Widget _logoLoja(String url) {
    const placeholder = ColoredBox(
      color: AppColors.cremeCard,
      child: Icon(Icons.storefront_rounded, color: AppColors.marromEscuro),
    );
    return ClipOval(
      child: SizedBox.square(
        dimension: 48,
        child: url.trim().isEmpty
            ? placeholder
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }

  Widget _cardLoja(Map<String, dynamic> loja) {
    final nome = (loja['nmloja'] ?? 'Loja').toString();
    final logo = _buildImageUrl((loja['urllogoloja'] ?? '').toString());
    final lojaId = int.tryParse('${loja['loja_id'] ?? 0}') ?? 0;
    final produtos = int.tryParse('${loja['total_produtos'] ?? 0}') ?? 0;
    final ingressos = int.tryParse('${loja['total_ingressos'] ?? 0}') ?? 0;
    final resumo = [
      if (produtos > 0) produtos == 1 ? '1 produto' : '$produtos produtos',
      if (ingressos > 0) ingressos == 1 ? '1 ingresso' : '$ingressos ingressos',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.branco,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          side: BorderSide(color: Color(0xFFE8DFD5)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => MainNavigationController.abrirTela(
            CarteiraFichasLojaScreen(
              nomeLoja: nome,
              logoLoja: logo,
              nomeCliente: nomeCliente,
              itens: List<Map<String, dynamic>>.from(loja['itens'] as List),
              onAtualizar: () => recarregarItensDaLoja(lojaId),
              onVoltar: MainNavigationController.fecharTelaInterna,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                _logoLoja(logo),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nome,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.pretoBase,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (resumo.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          resumo,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.marromEscuro,
                ),
              ],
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
            Icons.account_balance_wallet_outlined,
            size: 60,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 14),
          Text(
            widget.nomeLojaSelecionada == null
                ? 'Sua carteira está vazia'
                : 'Não há itens disponíveis em ${widget.nomeLojaSelecionada}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _erroWidget() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          const Icon(Icons.cloud_off, size: 56),
          const SizedBox(height: 14),
          Text(
            erro ?? 'Erro ao carregar carteira',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: carregarTela,
            child: const Text('Tentar novamente'),
          ),
        ],
      ),
    );
  }

  Widget _listaCarteira() {
    return RefreshIndicator(
      onRefresh: carregarTela,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        children: [
          if (erro != null)
            _erroWidget()
          else if (lojasResumo.isEmpty)
            _estadoVazio()
          else
            ...lojasResumo.map(_cardLoja),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cremeFundo,
      appBar: ClubbarAppBar(
        titulo: 'Minha Carteira',
        iconeTitulo: Icons.account_balance_wallet_rounded,
        corIconeTitulo: Colors.amber,
        mostrarVoltar: true,
        mostrarLogo: false,
        tituloAlinhadoEsquerda: true,
        onVoltar: widget.lojaSelecionadaId == null
            ? MainNavigationController.irParaHome
            : MainNavigationController.fecharTelaInterna,
        actions: [
          IconButton(
            tooltip: 'Atualizar carteira',
            onPressed: carregando ? null : carregarTela,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: carregando
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: _listaCarteira(),
              ),
            ),
    );
  }
}
