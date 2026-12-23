import '../../models/loja.dart';
import '../../models/produto.dart';
import '../../utils/value_formatters.dart';

typedef OfertaHome = ({
  Loja loja,
  Produto produto,
  String destaque,
  ({String tipo, int id}) selecao,
});

({List<OfertaHome> ofertas, List<Loja> lojasComCortesias}) lerOfertasHome(
  Map<String, dynamic> dados,
  List<Loja> lojas,
) {
  final lojasPorId = {for (final loja in lojas) loja.id: loja};
  final ofertas = <OfertaHome>[];
  for (final item in dados['ofertas'] as List? ?? const []) {
    final loja = lojasPorId[item['loja_id']];
    final selecao = item['selecao'];
    final destaque = _destaqueDaOferta(item);
    if (loja == null || destaque == null) continue;
    ofertas.add((
      loja: loja,
      produto: Produto.fromJson(Map<String, dynamic>.from(item['produto'])),
      destaque: destaque,
      selecao: (tipo: selecao['tipo'] as String, id: selecao['id'] as int),
    ));
  }
  final lojasComCortesias = [
    for (final id in dados['lojas_com_cortesias'] as List? ?? const [])
      if (lojasPorId[id] case final Loja loja) loja,
  ];
  return (ofertas: ofertas, lojasComCortesias: lojasComCortesias);
}

String? _destaqueDaOferta(Map<dynamic, dynamic> oferta) {
  switch (oferta['tipo']) {
    case 'CORTESIA':
      return 'Cortesia';
    case 'PERCENTUAL':
      final percentual = oferta['percentual_desconto'] as num;
      final numero = percentual % 1 == 0
          ? percentual.toInt().toString()
          : percentual.toString().replaceAll('.', ',');
      return '$numero% de desconto';
    case 'VALOR':
      return '${ValueFormatters.moeda((oferta['valor_desconto'] as num).toDouble())} de desconto';
    case 'PACOTE':
      final valor = (oferta['vrpacote'] as num).toDouble();
      return '${oferta['qtitenspacote']} por ${ValueFormatters.moeda(valor)}';
    case 'COMPRE_GANHE':
      return 'Compre e ganhe';
    case 'PRECO':
      return ValueFormatters.moeda((oferta['preco'] as num).toDouble());
  }
  return null;
}
