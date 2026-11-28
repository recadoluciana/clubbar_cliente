import 'package:clubbar_cliente/screens/pedidos/compras_produtos_por_loja.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('separa compras por ID da loja, mesmo com nomes iguais', () {
    final compras = <Map<String, dynamic>>[
      {'loja_id': 1, 'nmloja': 'Bar', 'venda_id': 10},
      {'loja_id': 2, 'nmloja': 'Bar', 'venda_id': 20},
      {'loja_id': 1, 'nmloja': 'Bar', 'venda_id': 11},
    ];
    final grupos = agruparComprasPorLoja(compras);
    expect(grupos.length, 2);
    expect(comprasDaLoja(compras, 'id:1').map((c) => c['venda_id']), [10, 11]);
    expect(comprasDaLoja(compras, 'id:2').map((c) => c['venda_id']), [20]);
  });
}
