import '../../models/evento_lote.dart';

/// Informa apenas modalidades que podem ser adquiridas neste momento.
String indicacaoIngressosEvento(List<EventoLote> lotes, DateTime agora) {
  final disponiveis = lotes.where((lote) => lote.podeComprarEm(agora));
  var temGratis = false;
  for (final lote in disponiveis) {
    final cortesia =
        lote.tipoIngresso.trim().toUpperCase() == 'CORTESIA' || lote.preco <= 0;
    if (!cortesia) return 'Comprar ingresso';
    temGratis = true;
  }
  return temGratis ? 'Ingresso gratuito' : 'Ingressos indisponíveis';
}
