import 'package:intl/intl.dart';

import '../../models/evento_lote.dart';
import '../../utils/horario_brasil.dart';

const indicacaoIngressoGratuito = 'Ingresso gratuito';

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

  final todosEsgotados = lotes.isNotEmpty && lotes.every((lote) {
    final status = lote.status.trim().toUpperCase();
    final inicio = HorarioBrasil.deTextoBrasil(lote.dataInicioVenda);
    final fim = HorarioBrasil.deTextoBrasil(lote.dataFimVenda);
    final noPeriodo = (inicio == null || !agora.isBefore(inicio)) &&
        (fim == null || !agora.isAfter(fim));
    return noPeriodo &&
        (status == 'ESGOTADO' ||
            (status == 'ATIVO' && lote.qtDisponivelParaCompra <= 0));
  });
  return todosEsgotados ? 'Ingressos esgotados' : 'Ingressos indisponíveis';
}
