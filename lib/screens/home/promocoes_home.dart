import '../../models/loja.dart';
import '../../models/produto.dart';
import '../../services/api_service.dart';
import '../../utils/value_formatters.dart';

typedef PromocaoHome = ({
  Loja loja,
  Produto produto,
  String destaque,
  ({String tipo, int id}) selecao,
});

Future<List<PromocaoHome>> buscarPromocoesDaLoja(
  ApiService api,
  Loja loja,
) async {
  final cardapio = await api.buscarCardapioPublicado(loja.id);
  if (cardapio['vendas_habilitadas'] == false) return [];

  final produtos = <int, Produto>{};
  for (final categoria in cardapio['categorias'] as List? ?? const []) {
    for (final item in categoria['itens'] as List? ?? const []) {
      final produto = Produto.fromJson(Map<String, dynamic>.from(item as Map));
      if (produto.sitproduto.toUpperCase() == 'ATIVO' &&
          produto.vrprecoprod > 0) {
        produtos[produto.produtoId] = produto;
      }
    }
  }
  if (produtos.isEmpty) return [];

  final cardapioId = int.tryParse('${cardapio['cardapio_id']}');
  final (ofertas, grupos) = await (
    api.beneficiosProdutosAtivos(lojaId: loja.id, cardapioId: cardapioId),
    api.gruposPromocionaisAtivos(lojaId: loja.id, cardapioId: cardapioId),
  ).wait;
  final promocoes = <int, PromocaoHome>{};

  for (final oferta in ofertas) {
    final campanhaId = int.tryParse('${oferta['campanha_id']}');
    final produto = produtos[int.tryParse('${oferta['produto_id']}')];
    if (campanhaId == null || produto == null) continue;
    final restantes = int.tryParse('${oferta['restantes']}');
    if (restantes != null && restantes <= 0) continue;

    final destaque = _destaqueDaOferta(oferta, produto);
    if (destaque == null) continue;
    promocoes.putIfAbsent(
      produto.produtoId,
      () => (
        loja: loja,
        produto: produto,
        destaque: destaque,
        selecao: (tipo: 'campanha', id: campanhaId),
      ),
    );
  }

  for (final grupo in grupos) {
    final grupoId = int.tryParse('${grupo['grupo_id']}');
    if (grupoId == null) continue;
    for (final item in grupo['itens'] as List? ?? const []) {
      final produto = produtos[int.tryParse('${item['produto_id']}')];
      final preco = double.tryParse('${item['preco_promocional']}');
      if (produto == null ||
          preco == null ||
          preco <= 0 ||
          preco >= produto.vrprecoprod) {
        continue;
      }
      promocoes.putIfAbsent(
        produto.produtoId,
        () => (
          loja: loja,
          produto: produto,
          destaque: ValueFormatters.moeda(preco),
          selecao: (tipo: 'grupo', id: grupoId),
        ),
      );
    }
  }

  for (final produto in produtos.values) {
    if (!produto.descontoativo ||
        produto.vrprecofinal <= 0 ||
        produto.vrprecofinal >= produto.vrprecoprod) {
      continue;
    }
    promocoes.putIfAbsent(
      produto.produtoId,
      () => (
        loja: loja,
        produto: produto,
        destaque: ValueFormatters.moeda(produto.vrprecofinal),
        selecao: (tipo: 'produto', id: produto.produtoId),
      ),
    );
  }
  return promocoes.values.toList();
}

String? _destaqueDaOferta(Map<String, dynamic> oferta, Produto produto) {
  switch (oferta['tipo']) {
    case 'PERCENTUAL':
      final percentual = double.tryParse('${oferta['percentual_desconto']}');
      if (percentual != null && percentual > 0 && percentual < 100) {
        final numero = percentual % 1 == 0
            ? percentual.toInt().toString()
            : percentual.toString().replaceAll('.', ',');
        return '$numero% de desconto';
      }
    case 'VALOR':
      final valor = double.tryParse('${oferta['valor_desconto']}');
      if (valor != null && valor > 0 && valor < produto.vrprecoprod) {
        return '${ValueFormatters.moeda(valor)} de desconto';
      }
    case 'PACOTE':
      final quantidade = int.tryParse('${oferta['qtitenspacote']}');
      final valor = double.tryParse('${oferta['vrpacote']}');
      if (quantidade != null && quantidade >= 2 && valor != null && valor > 0) {
        return '$quantidade por ${ValueFormatters.moeda(valor)}';
      }
    case 'COMPRE_GANHE':
      return 'Compre e ganhe';
  }
  return null;
}
