import 'package:intl/intl.dart';

import '../../models/evento_lote.dart';
import '../../utils/horario_brasil.dart';

const indicacaoIngressoGratuito = 'Ingresso gratuito';

bool eventoTemCortesiaIngresso(List<EventoLote> lotes, DateTime agora) =>
    lotes.any(
      (lote) =>
          lote.podeComprarEm(agora) &&
          (lote.tipoIngresso.trim().toUpperCase() == 'CORTESIA' ||
              lote.preco <= 0),
    );

/// Considera somente produtos ativos que o cliente pode encontrar no cardápio.
bool cardapioTemCortesiaProduto(
  Map<String, dynamic> cardapio,
  List<Map<String, dynamic>> ofertas,
) {
  if (cardapio['vendas_habilitadas'] == false) return false;
  final itens = (cardapio['categorias'] as List? ?? const [])
      .whereType<Map>()
      .expand(
        (categoria) =>
            (categoria['itens'] as List? ?? const []).whereType<Map>(),
      )
      .where((item) => '${item['sitproduto'] ?? ''}'.toUpperCase() == 'ATIVO')
      .toList();
  final ids = itens.map((item) => '${item['produto_id']}').toSet();
  if (itens.any(
    (item) =>
        (double.tryParse('${item['vrprecoprod']}') ?? 1) <= 0 &&
        item['cortesia_disponivel'] == true,
  )) {
    return true;
  }
  return ofertas.any((oferta) {
    final restantes = int.tryParse('${oferta['restantes']}');
    return '${oferta['tipo']}'.toUpperCase() == 'CORTESIA' &&
        ids.contains('${oferta['produto_id']}') &&
        (restantes == null || restantes > 0);
  });
}

/// Informa apenas modalidades que podem ser adquiridas neste momento.
String indicacaoIngressosEvento(List<EventoLote> lotes, DateTime agora) {
  final disponiveis = lotes.where((lote) => lote.podeComprarEm(agora));
  var temGratis = false;
  double? menorPreco;
  for (final lote in disponiveis) {
    final cortesia =
        lote.tipoIngresso.trim().toUpperCase() == 'CORTESIA' || lote.preco <= 0;
    if (cortesia) {
      temGratis = true;
    } else if (menorPreco == null || lote.preco < menorPreco) {
      menorPreco = lote.preco;
    }
  }
  if (menorPreco != null) {
    final preco = NumberFormat.currency(
      locale: 'pt_BR',
      symbol: 'R\$',
      decimalDigits: 2,
    ).format(menorPreco).replaceAll('\u00a0', ' ');
    return 'Ingressos a partir de $preco';
  }
  if (temGratis) return indicacaoIngressoGratuito;

  final todosEsgotados =
      lotes.isNotEmpty &&
      lotes.every((lote) {
        final status = lote.status.trim().toUpperCase();
        final inicio = HorarioBrasil.deTextoBrasil(lote.dataInicioVenda);
        final fim = HorarioBrasil.deTextoBrasil(lote.dataFimVenda);
        final noPeriodo =
            (inicio == null || !agora.isBefore(inicio)) &&
            (fim == null || !agora.isAfter(fim));
        return noPeriodo &&
            (status == 'ESGOTADO' ||
                (status == 'ATIVO' && lote.qtDisponivelParaCompra <= 0));
      });
  return todosEsgotados ? 'Ingressos esgotados' : 'Ingressos indisponíveis';
}
