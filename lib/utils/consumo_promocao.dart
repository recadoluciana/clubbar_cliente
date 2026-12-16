/// Zero é o padrão sem vencimento. Se a API antiga omitir o padrão, não
/// prometemos que uma ficha sem prazo próprio terá validade ilimitada.
String validadeFichasPromocao(
  Map<String, dynamic>? campanha, {
  required int? diasPadrao,
  int? diasAteFimEvento,
  bool cortesia = false,
  bool resumo = false,
  bool emIngles = false,
}) {
  final proprio = int.tryParse('${campanha?['validade_ticket_dias']}') ?? 0;
  final dias = proprio > 0 ? proprio : diasPadrao;
  if (dias == null) return '';
  if (diasAteFimEvento != null && (dias == 0 || dias >= diasAteFimEvento)) {
    if (resumo) return emIngles ? 'Until the event ends' : 'Até o fim do evento';
    return emIngles
        ? 'Use your vouchers before the event ends.'
        : 'Use as fichas até o fim do evento.';
  }
  if (dias == 0) {
    if (resumo) return emIngles ? 'No expiry' : 'Fichas sem prazo';
    return emIngles ? 'Vouchers never expire.' : 'Fichas sem prazo de validade.';
  }
  final gratuita = cortesia || campanha?['tipo'] == 'CORTESIA';
  if (emIngles) {
    final prazo = '$dias ${dias == 1 ? 'day' : 'days'}';
    if (resumo) return 'Valid for $prazo';
    return 'Use your vouchers within $prazo of ${gratuita ? 'claiming them' : 'purchase'}.';
  }
  final prazo = '$dias ${dias == 1 ? 'dia' : 'dias'}';
  if (resumo) return 'Fichas por $prazo';
  return 'Você terá $prazo após ${gratuita ? 'o resgate' : 'a compra'} para consumir.';
}

/// Descreve a condição registrada na oferta ou na ficha individual.
String condicaoConsumo(Map<String, dynamic> dados, {bool emIngles = false}) {
  final valores = dados['consumo_dias'];
  final dias = valores is List
      ? (valores.map((v) => int.tryParse('$v')).whereType<int>()
            .where((d) => d >= 1 && d <= 7).toSet().toList()..sort())
      : <int>[];
  final inicio = dados['consumo_inicio']?.toString();
  final fim = dados['consumo_fim']?.toString();
  final temHorario = inicio != null && fim != null && inicio.length >= 5 && fim.length >= 5;
  if (dias.isEmpty && !temHorario) return '';
  final nomes = emIngles
      ? const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday']
      : const ['segunda-feira', 'terça-feira', 'quarta-feira', 'quinta-feira', 'sexta-feira', 'sábado', 'domingo'];
  final todos = dias.isEmpty || dias.length == 7;
  final textoDias = todos ? (emIngles ? 'daily' : 'diário') : dias.map((d) => nomes[d - 1]).join(', ');
  final prefixo = emIngles ? 'Use $textoDias' : (todos ? 'Consumo diário' : 'Consumo: $textoDias');
  if (!temHorario) return prefixo;
  final de = inicio.substring(0, 5);
  final ate = fim.substring(0, 5);
  final seguinte = de.compareTo(ate) > 0;
  if (emIngles) return '$prefixo: $de to $ate${seguinte ? ' (next day)' : ''}';
  return '$prefixo: $de às $ate${seguinte ? ' (dia seguinte)' : ''}'.replaceFirst('Consumo: $textoDias:', 'Consumo: $textoDias,');
}

/// Texto completo para apresentar a restrição no card da oferta.
String condicaoPromocao(Map<String, dynamic> dados, {bool emIngles = false}) {
  final valores = dados['consumo_dias'];
  final dias = valores is List
      ? (valores.map((v) => int.tryParse('$v')).whereType<int>()
          .where((d) => d >= 1 && d <= 7).toSet().toList()..sort())
      : <int>[];
  final inicio = dados['consumo_inicio']?.toString();
  final fim = dados['consumo_fim']?.toString();
  final horario = inicio != null && fim != null && inicio.length >= 5 && fim.length >= 5;
  if (dias.isEmpty && !horario) return '';
  final todos = dias.isEmpty || dias.length == 7;
  final nomes = emIngles
      ? const ['Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays', 'Sundays']
      : const ['às segundas-feiras', 'às terças-feiras', 'às quartas-feiras', 'às quintas-feiras', 'às sextas-feiras', 'aos sábados', 'aos domingos'];
  final textoDias = todos ? (emIngles ? 'every day' : 'todos os dias') : dias.map((d) => nomes[d - 1]).join(', ');
  if (emIngles) {
    final tempo = horario ? ', from ${inicio.substring(0, 5)} to ${fim.substring(0, 5)}${inicio.substring(0, 5).compareTo(fim.substring(0, 5)) > 0 ? ' the next day' : ''}' : '';
    return 'Offer valid for pickup/consumption only ${todos ? textoDias : 'on $textoDias'}$tempo';
  }
  final tempo = horario ? ', das ${inicio.substring(0, 5)} às ${fim.substring(0, 5)}${inicio.substring(0, 5).compareTo(fim.substring(0, 5)) > 0 ? ' do dia seguinte' : ''}' : '';
  return 'Promoção válida para retirada/consumo apenas $textoDias$tempo';
}
