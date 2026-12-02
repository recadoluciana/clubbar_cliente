import 'package:material_ui/material_ui.dart';

import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../../services/main_navigation_controller.dart';
import '../../services/carteira_badge_notifier.dart';
import 'carteira_fichas_loja_screen.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../perfil/perfil_screen.dart';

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
    Widget placeholder() {
      return Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.14),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.amber.shade200, width: 2),
        ),
        child: Icon(
          Icons.storefront_rounded,
          color: Colors.amber.shade800,
          size: 20,
        ),
      );
    }

    if (url.trim().isEmpty) {
      return placeholder();
    }

    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.grey.shade200, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipOval(
        child: Image.network(
          url,
          width: 40,
          height: 40,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => placeholder(),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        elevation: 2,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Row(
              children: [
                _logoLoja(logo),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nome,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Produtos: $produtos · Ingressos: $ingressos',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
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
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
        children: [
          if (nomeCliente.trim().isNotEmpty &&
              nomeCliente != 'não identificado') ...[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    MainNavigationController.abrirTela(const PerfilScreen()),
                icon: const Icon(Icons.person_outline_rounded, size: 18),
                label: Text(
                  'Carteira de ${nomeCliente.trim()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.grey.shade700,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  alignment: Alignment.centerLeft,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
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
      backgroundColor: const Color(0xFFF6F6F6),
      appBar: ClubbarAppBar(
        titulo: 'Minha Carteira',
        iconeTitulo: Icons.account_balance_wallet_rounded,
        corIconeTitulo: Colors.amber,
        mostrarVoltar: true,
        mostrarLogo: false,
        mostrarSessao: false,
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
          : _listaCarteira(),
    );
  }
}
