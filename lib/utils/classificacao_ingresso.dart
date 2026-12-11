double? _valorMonetario(Object? valor) =>
    double.tryParse('${valor ?? ''}'.trim().replaceAll(',', '.'));

/// Ingresso sem cobrança, independentemente do nome da modalidade.
bool ingressoGratuito(Map<String, dynamic> item) {
  if ('${item['idtipoproduto'] ?? ''}'.trim().toUpperCase() != 'I') {
    return false;
  }
  final valor = _valorMonetario(item['vrunititvenda']);
  final taxa = _valorMonetario(item['vrtaxaitvenda']) ?? 0;
  return valor != null && valor == 0 && taxa == 0;
}
