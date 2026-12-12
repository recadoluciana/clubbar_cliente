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
