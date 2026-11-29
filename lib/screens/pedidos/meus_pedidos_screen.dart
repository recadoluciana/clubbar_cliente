import 'package:material_ui/material_ui.dart';

import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../../services/main_navigation_controller.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../widgets/clubbar_page_header.dart';
import '../../utils/value_formatters.dart';

import 'package:clubbar_cliente/config/app_config.dart';

import '../perfil/cancelar_transacao_screen.dart';
import 'compras_produtos_por_loja.dart';

class MeusPedidosScreen extends StatelessWidget {
  const MeusPedidosScreen({
    super.key,
    this.lojaChave,
    this.lojaNome,
    this.lojaImagem,
  });

  final String? lojaChave;
  final String? lojaNome;
  final String? lojaImagem;

  @override
  Widget build(BuildContext context) {
    if (lojaChave == null) return const PedidosPorTipoScreen(tipo: 'L');
    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      appBar: const ClubbarAppBar(
        titulo: 'Minhas compras',
        iconeTitulo: Icons.receipt_long_rounded,
        tituloAlinhadoEsquerda: true,
        corIconeTitulo: Colors.orange,
        mostrarVoltar: true,
        mostrarSessao: false,
      ),
      body: Column(
        children: [
          ClubbarPageHeader(
            titulo: lojaNome ?? 'Estabelecimento',
            subtitulo: 'Escolha uma categoria para ver suas compras.',
            imagemAvatarUrl: (lojaImagem ?? '').isEmpty
                ? null
                : (lojaImagem!.startsWith('http')
                      ? lojaImagem
                      : '${AppConfig.apiBaseUrl}$lojaImagem'),
            mostrarAvatar: true,
            maxLinhasTitulo: 2,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              children: [
                _OpcaoCompras(
                  titulo: 'Produtos',
                  descricao: 'Produtos, status de uso e cancelamentos.',
                  icone: Icons.local_drink_rounded,
                  cor: Colors.amber.shade800,
                  onTap: () => MainNavigationController.abrirTela(
                    PedidosPorTipoScreen(
                      tipo: 'P',
                      lojaChave: lojaChave,
                      lojaNome: lojaNome,
                      lojaImagem: lojaImagem,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _OpcaoCompras(
                  titulo: 'Ingressos',
                  descricao: 'Ingressos, participantes e cancelamentos.',
                  icone: Icons.confirmation_number_outlined,
                  cor: Colors.blue,
                  onTap: () => MainNavigationController.abrirTela(
                    PedidosPorTipoScreen(
                      tipo: 'I',
                      lojaChave: lojaChave,
                      lojaNome: lojaNome,
                      lojaImagem: lojaImagem,
                    ),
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

class _OpcaoCompras extends StatelessWidget {
  final String titulo;
  final String descricao;
  final IconData icone;
  final Color cor;
  final VoidCallback onTap;

  const _OpcaoCompras({
    required this.titulo,
    required this.descricao,
    required this.icone,
    required this.cor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icone, color: cor, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      descricao,
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: cor, size: 30),
            ],
          ),
        ),
      ),
    );
  }
}

class PedidosPorTipoScreen extends StatefulWidget {
  final String tipo;
  final String? lojaChave;
  final String? lojaNome;
  final String? lojaImagem;

  const PedidosPorTipoScreen({
    super.key,
    required this.tipo,
    this.lojaChave,
    this.lojaNome,
    this.lojaImagem,
  });

  @override
  State<PedidosPorTipoScreen> createState() => _PedidosPorTipoScreenState();
}

class _PedidosPorTipoScreenState extends State<PedidosPorTipoScreen> {
  final apiService = ApiService();
  final authStorage = AuthStorage();

  static final String baseUrl = AppConfig.apiBaseUrl;

  bool carregando = true;
  String? erro;
  int? clienteId;
  String _nomeCabecalho = 'Cliente Clubbar';
  String _emailCabecalho = '';
  bool _cabecalhoPronto = false;

  final TextEditingController _buscaController = TextEditingController();
  String termoBusca = '';
  late String tipoSelecionado;
  String statusSelecionado = 'TODOS';
  final Set<int> _vendasExpandidas = <int>{};

  List<Map<String, dynamic>> pedidos = [];

  String _buildImageUrl(String path) {
    if (path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    return '$baseUrl$path';
  }

  @override
  void initState() {
    super.initState();
    tipoSelecionado = widget.tipo;
    _carregarCabecalho();
    carregarPedidos();
  }

  Future<void> _carregarCabecalho() async {
    final nomeSalvo = (await authStorage.obterNmcliente())?.trim() ?? '';

    try {
      final perfil = await apiService.buscarMeuPerfil();
      final nome = (perfil['nmcliente'] ?? '').toString().trim();
      final email = (perfil['emailcliente'] ?? '').toString().trim();
      if (!mounted) return;
      setState(() {
        _nomeCabecalho = nome.isEmpty
            ? (nomeSalvo.isEmpty ? 'Cliente Clubbar' : nomeSalvo)
            : nome;
        _emailCabecalho = email;
        _cabecalhoPronto = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _nomeCabecalho = nomeSalvo.isEmpty ? 'Cliente Clubbar' : nomeSalvo;
        _cabecalhoPronto = true;
      });
    }
  }

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  Future<void> carregarPedidos() async {
    setState(() {
      carregando = true;
      erro = null;
    });

    try {
      final id = await authStorage.obterClienteId();

      if (id == null || id == 0) {
        throw Exception('Cliente não identificado. Faça login novamente.');
      }

      clienteId = id;

      final data = await apiService.buscarCompras(clienteId: id);

      final lojasSemLogo = <int>{};
      for (final compra in data) {
        final lojaId = int.tryParse('${compra['loja_id'] ?? ''}');
        if (lojaId != null &&
            (compra['urllogoloja'] ?? '').toString().trim().isEmpty) {
          lojasSemLogo.add(lojaId);
        }
      }
      final logos = <int, String>{};
      await Future.wait(
        lojasSemLogo.map((lojaId) async {
          try {
            final loja = await apiService.buscarDadosLoja(lojaId);
            logos[lojaId] = loja.imagemUrl;
          } catch (_) {
            // A compra continua disponível mesmo se a imagem não puder ser consultada.
          }
        }),
      );
      for (final compra in data) {
        final lojaId = int.tryParse('${compra['loja_id'] ?? ''}');
        if ((compra['urllogoloja'] ?? '').toString().trim().isEmpty &&
            logos[lojaId]?.isNotEmpty == true) {
          compra['urllogoloja'] = logos[lojaId];
        }
      }

      if (!mounted) return;

      setState(() {
        pedidos = data;
        carregando = false;
      });
    } catch (e) {
      setState(() {
        erro = apiService.mensagemErroAmigavel(e);
        pedidos = [];
        carregando = false;
      });
    }
  }

  Future<void> _abrirCancelamento(Map<String, dynamic> pedido) async {
    final vendaId = int.tryParse('${pedido['venda_id'] ?? ''}');
    if (vendaId == null || vendaId <= 0) {
      return;
    }

    final cancelada = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CancelarTransacaoScreen(vendaId: vendaId),
      ),
    );
    if (cancelada == true && mounted) {
      await carregarPedidos();
    }
  }

  List<Map<String, dynamic>> get pedidosFiltrados {
    final pesquisa = _normalizar(termoBusca);

    final resultado = <Map<String, dynamic>>[];

    final compras = widget.lojaChave != null
        ? comprasDaLoja(pedidos, widget.lojaChave!)
        : pedidos;
    for (final pedido in compras) {
      final itensOriginais = (pedido['itens'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      final itensFiltrados = itensOriginais.where((item) {
        if (!exibirItemComprado(item)) return false;
        final tipo = (item['idtipoproduto'] ?? '')
            .toString()
            .trim()
            .toUpperCase();

        if (tipoSelecionado != 'L' && tipo != tipoSelecionado) {
          return false;
        }
        if (tipoSelecionado == 'L' && tipo != 'P' && tipo != 'I') return false;

        final usado = (item['identregaitvenda'] ?? '')
            .toString()
            .trim()
            .toUpperCase();

        final situacao = (item['sititvenda'] ?? 'ATIVO')
            .toString()
            .trim()
            .toUpperCase();

        switch (statusSelecionado) {
          case 'NAO':
            if (situacao != 'ATIVO' || usado != 'NAO') return false;
            break;
          case 'SIM':
            if (situacao != 'ATIVO' || usado != 'SIM') return false;
            break;
          case 'CANCELADO':
            if (situacao != 'CANCELADO') return false;
            break;
          case 'CANCELAMENTO_SOLICITADO':
            if (situacao != 'CANCELAMENTO_SOLICITADO') return false;
            break;
        }

        if (pesquisa.isEmpty) {
          return true;
        }

        final nomeProduto = _normalizar((item['nmproduto'] ?? '').toString());

        final descricao = _normalizar((item['dsproduto'] ?? '').toString());

        final observacao = _normalizar((item['dsobsitvenda'] ?? '').toString());

        final participante = _normalizar(
          (item['nmparticipante'] ?? '').toString(),
        );

        final cpfParticipante = _normalizar(
          (item['cpfparticipante'] ?? '').toString(),
        );

        final nomeLoja = _normalizar((pedido['nmloja'] ?? '').toString());

        return nomeProduto.contains(pesquisa) ||
            descricao.contains(pesquisa) ||
            observacao.contains(pesquisa) ||
            participante.contains(pesquisa) ||
            cpfParticipante.contains(pesquisa) ||
            nomeLoja.contains(pesquisa);
      }).toList();

      if (itensFiltrados.isNotEmpty) {
        resultado.add({
          ...pedido,
          'itens_todos': itensOriginais,
          'itens': itensFiltrados,
        });
      }
    }

    return resultado;
  }

  String _normalizar(String texto) {
    return texto
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[áàâãä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[íìîï]'), 'i')
        .replaceAll(RegExp(r'[óòôõö]'), 'o')
        .replaceAll(RegExp(r'[úùûü]'), 'u')
        .replaceAll('ç', 'c');
  }

  Widget _campoPesquisa() {
    return TextField(
      controller: _buscaController,
      onChanged: (valor) {
        setState(() {
          termoBusca = valor;
        });
      },
      decoration: InputDecoration(
        hintText: tipoSelecionado == 'I'
            ? 'ingresso, participante, CPF, bar'
            : 'produto, descrição, observação, bar',
        hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade500),
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: termoBusca.isEmpty
            ? null
            : IconButton(
                onPressed: () {
                  _buscaController.clear();

                  setState(() {
                    termoBusca = '';
                  });
                },
                icon: const Icon(Icons.close_rounded),
              ),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.amber, width: 1.6),
        ),
      ),
    );
  }

  bool _isIngresso(Map<String, dynamic> item) {
    return (item['idtipoproduto'] ?? '').toString().toUpperCase() == 'I';
  }

  Widget _badgeTipo(Map<String, dynamic> item) {
    final ingresso = _isIngresso(item);
    final cor = ingresso ? Colors.blue : Colors.amber.shade800;
    final fundo = ingresso
        ? Colors.blue.withValues(alpha: 0.10)
        : Colors.amber.withValues(alpha: 0.15);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        ingresso ? 'Ingresso' : 'Produto',
        style: TextStyle(color: cor, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _badgeEntrega(Map<String, dynamic> item) {
    final entregue =
        (item['identregaitvenda'] ?? '').toString().toUpperCase() == 'SIM';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: entregue
            ? Colors.green.withValues(alpha: 0.10)
            : Colors.red.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        entregue ? 'Utilizado' : 'Não utilizado',
        style: TextStyle(
          color: entregue ? Colors.green : Colors.red,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget? _badgeSituacaoItem(Map<String, dynamic> item) {
    final situacao = (item['sititvenda'] ?? 'ATIVO').toString().toUpperCase();
    final dados = switch (situacao) {
      'CANCELAMENTO_SOLICITADO' => (
        'Cancelamento solicitado',
        Colors.orange.shade800,
        Colors.orange.withValues(alpha: 0.12),
      ),
      'CANCELADO' => (
        'Cancelado',
        Colors.red,
        Colors.red.withValues(alpha: 0.10),
      ),
      _ => null,
    };
    if (dados == null) return null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: dados.$3,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        dados.$1,
        style: TextStyle(
          color: dados.$2,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _chipInfo(String texto) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        texto,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
      ),
    );
  }

  Widget _fotoProduto(Map<String, dynamic> item, {double tamanho = 52}) {
    final url = _buildImageUrl((item['urlfotoproduto'] ?? '').toString());
    final ingresso = _isIngresso(item);
    if (url.isEmpty) {
      return Container(
        width: tamanho,
        height: tamanho,
        decoration: BoxDecoration(
          color: (ingresso ? Colors.blue : Colors.amber).withValues(
            alpha: 0.15,
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(
          ingresso
              ? Icons.confirmation_number_outlined
              : Icons.shopping_bag_outlined,
          color: ingresso ? Colors.blue : Colors.amber.shade800,
          size: tamanho * 0.48,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.network(
        url,
        width: tamanho,
        height: tamanho,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) {
          return Container(
            width: tamanho,
            height: tamanho,
            decoration: BoxDecoration(
              color: (ingresso ? Colors.blue : Colors.amber).withValues(
                alpha: 0.15,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              ingresso
                  ? Icons.confirmation_number_outlined
                  : Icons.shopping_bag_outlined,
              color: ingresso ? Colors.blue : Colors.amber.shade800,
            ),
          );
        },
      ),
    );
  }

  Widget _fotoEstabelecimento(String url, {double tamanho = 50}) {
    if (url.isEmpty) {
      return Container(
        width: tamanho,
        height: tamanho,
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(
          Icons.storefront_outlined,
          color: Colors.amber.shade800,
          size: tamanho * 0.48,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.network(
        url,
        width: tamanho,
        height: tamanho,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: tamanho,
          height: tamanho,
          decoration: BoxDecoration(
            color: Colors.amber.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            Icons.storefront_outlined,
            color: Colors.amber.shade800,
            size: tamanho * 0.48,
          ),
        ),
      ),
    );
  }

  Widget _fotoEvento(Map<String, dynamic> item, {double tamanho = 50}) {
    final url = _buildImageUrl((item['urlbannerevento'] ?? '').toString());
    if (url.isEmpty) {
      return Container(
        width: tamanho,
        height: tamanho,
        decoration: BoxDecoration(
          color: Colors.blue.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(
          Icons.event_outlined,
          color: Colors.blue.shade700,
          size: tamanho * 0.48,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.network(
        url,
        width: tamanho,
        height: tamanho,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: tamanho,
          height: tamanho,
          decoration: BoxDecoration(
            color: Colors.blue.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            Icons.event_outlined,
            color: Colors.blue.shade700,
            size: tamanho * 0.48,
          ),
        ),
      ),
    );
  }

  Widget _itemPedido(
    Map<String, dynamic> item, {
    bool ocultarEvento = false,
    Map<String, dynamic>? compraProduto,
  }) {
    final obs = (item['dsobsitvenda'] ?? '').toString();
    final entreguePor =
        (item['nmuserentregaitvenda'] ?? item['userentregaitvenda'] ?? '')
            .toString();
    final dataEntrega = (item['dtentregaitvenda'] ?? '').toString();
    final ingresso = _isIngresso(item);
    final dataEvento = (item['dtinicioevento'] ?? '').toString().trim();
    final tipoIngresso = (item['tipo_ingresso'] ?? '').toString().trim();
    final lote = (item['lote'] ?? '').toString().trim();
    final participante = (item['nmparticipante'] ?? '').toString().trim();
    final cpfParticipante = (item['cpfparticipante'] ?? '').toString().trim();
    final dataCancelamento = (item['dtcancelamento'] ?? '').toString().trim();
    final idReembolso = (item['idreembolso'] ?? '').toString().trim();
    final reembolso = item['vrreembolso'];
    final taxa = item['vrtaxaitvenda'] ?? 0;
    final badgeSituacao = _badgeSituacaoItem(item);
    final historico = (item['historico_participantes'] as List? ?? [])
        .map((valor) => Map<String, dynamic>.from(valor as Map))
        .toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: compraProduto == null ? Colors.grey.shade50 : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!(ingresso && ocultarEvento)) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ingresso
                    ? _fotoEvento(item, tamanho: 46)
                    : _fotoProduto(item, tamanho: 46),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (item['nmproduto'] ?? '').toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (ingresso && dataEvento.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Evento: $dataEvento',
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (compraProduto == null) ...[
                  const SizedBox(width: 6),
                  _badgeTipo(item),
                ],
              ],
            ),
            const SizedBox(height: 6),
          ],
          if (ingresso) ...[
            Wrap(
              spacing: 14,
              runSpacing: 3,
              children: [
                if (tipoIngresso.isNotEmpty)
                  Text(
                    'Tipo: $tipoIngresso',
                    style: const TextStyle(fontSize: 12),
                  ),
                if (lote.isNotEmpty)
                  Text('Lote: $lote', style: const TextStyle(fontSize: 12)),
              ],
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                Text(
                  'Taxa: ${ValueFormatters.moeda(taxa)}',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(width: 8),
                _badgeEntrega(item),
                const Spacer(),
                if (mostrarPrecoCompra(item['vrunititvenda']))
                  Text(
                    'Valor: ${ValueFormatters.moeda(item['vrunititvenda'])}',
                    style: const TextStyle(fontSize: 12),
                  ),
              ],
            ),
            if (badgeSituacao case final Widget situacao) ...[
              const SizedBox(height: 5),
              situacao,
            ],
          ] else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _chipInfo('Quantidade: ${item['qtitvenda'] ?? 0}'),
                if (compraProduto == null &&
                    mostrarPrecoCompra(item['vrunititvenda']))
                  _chipInfo(
                    'Valor: ${ValueFormatters.moeda(item['vrunititvenda'])}',
                  ),
                if (badgeSituacao == null) _badgeEntrega(item),
                if (badgeSituacao case final Widget situacao) situacao,
              ],
            ),
          if (obs.isNotEmpty && compraProduto == null) ...[
            const SizedBox(height: 8),
            Text(
              'Observação: $obs',
              style: TextStyle(
                color: Colors.grey.shade700,
                fontSize: 12,
                height: 1.25,
              ),
            ),
          ],
          if (ingresso && participante.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Participante: $participante',
              style: TextStyle(color: Colors.blue.shade900, fontSize: 12),
            ),
            if (cpfParticipante.isNotEmpty)
              Text(
                'CPF: $cpfParticipante',
                style: TextStyle(color: Colors.blue.shade900, fontSize: 12),
              ),
          ],
          if (ingresso && historico.isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(
              'Participantes anteriores',
              style: TextStyle(
                color: Colors.grey.shade800,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            ...historico.map((registro) {
              final nome = (registro['nmparticipanteanterior'] ?? '')
                  .toString()
                  .trim();
              final cpf = (registro['cpfparticipanteanterior'] ?? '')
                  .toString()
                  .trim();
              return Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '• ${nome.isEmpty ? 'Não informado' : nome}${cpf.isEmpty ? '' : ' • CPF: $cpf'}',
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 11),
                ),
              );
            }),
          ],
          if (dataCancelamento.isNotEmpty ||
              reembolso != null ||
              idReembolso.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.withValues(alpha: 0.18)),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 3,
                children: [
                  if (dataCancelamento.isNotEmpty)
                    Text('Cancelado em: $dataCancelamento'),
                  if (reembolso != null)
                    Text('Reembolso: ${ValueFormatters.moeda(reembolso)}'),
                  if (idReembolso.isNotEmpty && compraProduto == null)
                    Text('Código: $idReembolso'),
                ],
              ),
            ),
          ],
          if (compraProduto == null &&
              (entreguePor.isNotEmpty || dataEntrega.isNotEmpty)) ...[
            const SizedBox(height: 7),
            Text(
              '${entreguePor.isEmpty ? '' : 'Entregue por: $entreguePor'}${entreguePor.isNotEmpty && dataEntrega.isNotEmpty ? ' • ' : ''}${dataEntrega.isEmpty ? '' : 'Data: $dataEntrega'}',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 11),
            ),
          ],
          if (compraProduto != null) ...[
            const SizedBox(height: 8),
            Text(
              'Compra #${compraProduto['venda_id'] ?? ''} • ${(compraProduto['dtcriacao'] ?? '').toString()}',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 11),
            ),
            if ((compraProduto['sitvenda'] ?? '').toString().toUpperCase() ==
                'PAGA')
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: compraPossuiItemUtilizado(compraProduto)
                      ? null
                      : () => _abrirCancelamento(compraProduto),
                  icon: const Icon(Icons.cancel_outlined, size: 17),
                  label: Text('Cancelar compra #${compraProduto['venda_id']}'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                  ),
                ),
              ),
            if (compraPossuiItemUtilizado(compraProduto))
              Text(
                'Compra não pode ser cancelada: possui item já utilizado.',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 11),
              ),
          ],
        ],
      ),
    );
  }

  Widget _cardPedido(Map<String, dynamic> pedido) {
    final itens = (pedido['itens'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final vendaId = int.tryParse('${pedido['venda_id'] ?? ''}') ?? 0;
    final expandida = _vendasExpandidas.contains(vendaId);
    final podeCancelar =
        (pedido['sitvenda'] ?? '').toString().toUpperCase() == 'PAGA' &&
        !compraPossuiItemUtilizado(pedido);
    final ingressos = itens.isNotEmpty && itens.every(_isIngresso);
    final primeiroIngresso = ingressos ? itens.first : null;
    final nomeEvento =
        (primeiroIngresso?['nmevento'] ??
                primeiroIngresso?['nmproduto'] ??
                'Evento')
            .toString();
    final dataEvento = (primeiroIngresso?['dtinicioevento'] ?? '')
        .toString()
        .trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        elevation: 2,
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => setState(() {
                if (expandida) {
                  _vendasExpandidas.remove(vendaId);
                } else {
                  _vendasExpandidas.add(vendaId);
                }
              }),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    ingressos
                        ? _fotoEvento(primeiroIngresso!, tamanho: 50)
                        : Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '#$vendaId',
                                    style: TextStyle(
                                      color: Colors.amber.shade800,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ingressos ? nomeEvento : 'Venda',
                            maxLines: ingressos ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          if (ingressos && dataEvento.isNotEmpty)
                            Text(
                              'Evento: $dataEvento',
                              style: TextStyle(
                                color: Colors.grey.shade700,
                                fontSize: 11,
                              ),
                            ),
                          Text(
                            ingressos
                                ? 'Compra: #$vendaId realizada em ${(pedido['dtcriacao'] ?? '').toString()}'
                                : 'Compra: ${(pedido['dtcriacao'] ?? '').toString()}',
                            style: TextStyle(
                              color: Colors.grey.shade700,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${itens.length} ${itens.length == 1 ? 'item' : 'itens'}',
                            style: TextStyle(
                              color: Colors.blue.shade700,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (mostrarPrecoCompra(pedido['totalvenda']))
                          Text(
                            ValueFormatters.moeda(pedido['totalvenda']),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              expandida ? 'Ocultar' : 'Ver itens',
                              style: TextStyle(
                                color: Colors.blue.shade700,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Icon(
                              expandida
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              color: Colors.blue.shade700,
                              size: 18,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (expandida) ...[
              Divider(height: 1, color: Colors.grey.shade200),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  children: [
                    ...itens.map(
                      (item) => _itemPedido(item, ocultarEvento: ingressos),
                    ),
                    if (podeCancelar)
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _abrirCancelamento(pedido),
                          icon: const Icon(Icons.cancel_outlined),
                          label: const Text('Cancelar compra'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            side: const BorderSide(color: Colors.red),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _vendasAgrupadasPorLoja() {
    final grupos = <String, List<Map<String, dynamic>>>{};
    for (final pedido in pedidosFiltrados) {
      final lojaId = (pedido['loja_id'] ?? '').toString();
      final nomeLoja = (pedido['nmloja'] ?? 'Loja').toString();
      final chave = lojaId.isEmpty ? nomeLoja : lojaId;
      grupos.putIfAbsent(chave, () => []).add(pedido);
    }
    return grupos.values.map(_cardLoja).toList();
  }

  Widget _selecionarLoja() {
    final grupos = agruparComprasPorLoja(pedidosFiltrados);
    if (grupos.isEmpty) return _estadoVazioPesquisa();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text(
            'Escolha o estabelecimento',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        for (final entrada in grupos.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Material(
              color: Colors.white,
              elevation: 2,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => MainNavigationController.abrirTela(
                  MeusPedidosScreen(
                    lojaChave: entrada.key,
                    lojaNome: '${entrada.value.first['nmloja'] ?? 'Loja'}',
                    lojaImagem: '${entrada.value.first['urllogoloja'] ?? ''}',
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      _fotoEstabelecimento(
                        _buildImageUrl(
                          '${entrada.value.first['urllogoloja'] ?? ''}',
                        ),
                        tamanho: 52,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${entrada.value.first['nmloja'] ?? 'Loja'}',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${entrada.value.length} ${entrada.value.length == 1 ? 'compra' : 'compras'}',
                              style: TextStyle(
                                color: Colors.grey.shade700,
                                fontSize: 12,
                              ),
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
          ),
      ],
    );
  }

  List<Widget> _produtosDaLoja() => [
    for (final compra in pedidosFiltrados)
      for (final item in (compra['itens'] as List? ?? []).whereType<Map>())
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            elevation: 2,
            child: _itemPedido(
              Map<String, dynamic>.from(item),
              compraProduto: compra,
            ),
          ),
        ),
  ];

  Widget _cardLoja(List<Map<String, dynamic>> vendasDaLoja) {
    final loja = vendasDaLoja.first;
    final nomeLoja = (loja['nmloja'] ?? 'Loja').toString();
    final logo = _buildImageUrl((loja['urllogoloja'] ?? '').toString());

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _fotoEstabelecimento(logo, tamanho: 52),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nomeLoja,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${vendasDaLoja.length} ${vendasDaLoja.length == 1 ? 'venda' : 'vendas'}',
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: Colors.grey.shade200),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
            child: Column(children: vendasDaLoja.map(_cardPedido).toList()),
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
              erro ?? 'Erro ao carregar compras',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: carregarPedidos,
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      appBar: ClubbarAppBar(
        titulo: tipoSelecionado == 'I'
            ? 'Minhas compras - Ingressos'
            : tipoSelecionado == 'L'
            ? 'Minhas compras'
            : 'Minhas compras - Produtos',
        iconeTitulo: Icons.receipt_long_rounded,
        corIconeTitulo: Colors.orange,
        tituloAlinhadoEsquerda: true,
        mostrarVoltar: true,
        mostrarSessao: false,
      ),
      body: carregando
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _cabecalhoPronto
                    ? ClubbarPageHeader(
                        titulo: widget.lojaChave != null
                            ? (widget.lojaNome ?? 'Estabelecimento')
                            : _nomeCabecalho,
                        subtitulo: widget.lojaChave != null
                            ? (tipoSelecionado == 'I'
                                  ? 'Ingressos comprados'
                                  : 'Produtos comprados')
                            : _emailCabecalho,
                        imagemAvatarUrl: widget.lojaChave != null
                            ? _buildImageUrl(widget.lojaImagem ?? '')
                            : null,
                        mostrarAvatar: widget.lojaChave != null,
                        corTitulo: Colors.blue,
                      )
                    : const SizedBox(height: 70),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: carregarPedidos,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        if (tipoSelecionado == 'L') ...[
                          if (erro != null)
                            _erroWidget()
                          else
                            _selecionarLoja(),
                        ] else ...[
                          _filtrosStatus(),

                          const SizedBox(height: 10),

                          _campoPesquisa(),

                          const SizedBox(height: 16),

                          if (erro != null)
                            _erroWidget()
                          else if (pedidosFiltrados.isEmpty)
                            _estadoVazioPesquisa()
                          else if (tipoSelecionado == 'P')
                            ..._produtosDaLoja()
                          else
                            ..._vendasAgrupadasPorLoja(),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _estadoVazioPesquisa() {
    final ingresso = tipoSelecionado == 'I';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Icon(
            ingresso
                ? Icons.confirmation_number_outlined
                : Icons.shopping_bag_outlined,
            size: 60,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 14),
          Text(
            termoBusca.trim().isNotEmpty
                ? 'Nenhum resultado encontrado'
                : tipoSelecionado == 'L'
                ? 'Nenhuma compra encontrada'
                : ingresso
                ? 'Nenhum ingresso encontrado'
                : 'Nenhum produto encontrado',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          if (termoBusca.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Tente pesquisar usando outro nome ou termo.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700),
            ),
          ],
        ],
      ),
    );
  }

  Widget _filtrosStatus() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _botaoStatus(
            titulo: 'Todos',
            status: 'TODOS',
            icone: Icons.all_inbox_rounded,
          ),
          const SizedBox(width: 8),
          _botaoStatus(
            titulo: 'Não utilizados',
            status: 'NAO',
            icone: Icons.hourglass_bottom_rounded,
          ),
          const SizedBox(width: 8),
          _botaoStatus(
            titulo: 'Utilizados',
            status: 'SIM',
            icone: Icons.check_circle_outline_rounded,
          ),
          const SizedBox(width: 8),
          _botaoStatus(
            titulo: 'Cancelados',
            status: 'CANCELADO',
            icone: Icons.cancel_outlined,
          ),
          const SizedBox(width: 8),
          _botaoStatus(
            titulo: 'Cancelamento solicitado',
            status: 'CANCELAMENTO_SOLICITADO',
            icone: Icons.pending_actions_rounded,
          ),
        ],
      ),
    );
  }

  Widget _botaoStatus({
    required String titulo,
    required String status,
    required IconData icone,
  }) {
    final selecionado = statusSelecionado == status;

    return SizedBox(
      height: 38,
      child: OutlinedButton.icon(
        onPressed: () {
          setState(() {
            statusSelecionado = status;
          });
        },
        icon: Icon(icone, size: 17),
        label: Text(
          titulo,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: selecionado ? Colors.amber : Colors.white,
          foregroundColor: Colors.black,
          side: BorderSide(
            color: selecionado ? Colors.amber.shade700 : Colors.grey.shade300,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
    );
  }
}
