String chaveLojaCompra(Map<String, dynamic> compra) {
  final id = '${compra['loja_id'] ?? ''}'.trim();
  if (id.isNotEmpty && id != '0') return 'id:$id';
  final nome = '${compra['nmloja'] ?? ''}'.trim();
  return 'nome:${nome.isEmpty ? 'Loja não identificada' : nome}';
}

bool mostrarPrecoCompra(Object? valor) =>
    (num.tryParse('${valor ?? ''}') ?? 0) > 0;

bool exibirItemComprado(Map<String, dynamic> item) {
  if ('${item['idtipoproduto'] ?? ''}'.trim().toUpperCase() == 'I') {
    return true;
  }
  if (item['eh_cortesia'] == true) return false;
  final valor = num.tryParse('${item['vrunititvenda'] ?? ''}');
  return valor == null || valor != 0;
}

bool compraPossuiItemUtilizado(Map<String, dynamic> compra) {
  final itens = (compra['itens_todos'] ?? compra['itens']) as List? ?? const [];
  return itens.whereType<Map>().any(
    (item) =>
        '${item['sititvenda'] ?? 'ATIVO'}'.toUpperCase() == 'ATIVO' &&
        '${item['identregaitvenda'] ?? ''}'.toUpperCase() == 'SIM',
  );
}

List<({Map<String, dynamic> compra, Map<String, dynamic> item})>
itensIndividuais(Iterable<Map<String, dynamic>> compras) => [
  for (final compra in compras)
    for (final item in (compra['itens'] as List? ?? []).whereType<Map>())
      (compra: compra, item: Map<String, dynamic>.from(item)),
];

List<Map<String, dynamic>> comprasDaLoja(
  Iterable<Map<String, dynamic>> compras,
  String chave,
) => compras.where((compra) => chaveLojaCompra(compra) == chave).toList();

int contarIngressosComprados(
  Iterable<Map<String, dynamic>> compras,
  String loja,
) {
  return itensIndividuais(comprasDaLoja(compras, loja)).where((registro) {
    final item = registro.item;
    return '${item['idtipoproduto'] ?? ''}'.trim().toUpperCase() == 'I' &&
        exibirItemComprado(item);
  }).length;
}

Map<String, List<Map<String, dynamic>>> agruparComprasPorLoja(
  Iterable<Map<String, dynamic>> compras,
) {
  final grupos = <String, List<Map<String, dynamic>>>{};
  for (final compra in compras) {
    grupos.putIfAbsent(chaveLojaCompra(compra), () => []).add(compra);
  }
  return grupos;
}
