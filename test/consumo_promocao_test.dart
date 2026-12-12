import 'package:clubbar_cliente/utils/consumo_promocao.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('descreve dias, horários e períodos que cruzam a meia-noite', () {
    expect(condicaoConsumo({'consumo_dias': [4], 'consumo_inicio': '17:00', 'consumo_fim': '20:00'}),
        'Consumo: quinta-feira, 17:00 às 20:00');
    expect(condicaoConsumo({'consumo_dias': [4]}), 'Consumo: quinta-feira');
    expect(condicaoConsumo({'consumo_dias': [4], 'consumo_inicio': '22:00', 'consumo_fim': '02:00'}),
        'Consumo: quinta-feira, 22:00 às 02:00 (dia seguinte)');
    expect(condicaoConsumo({'consumo_inicio': '17:00', 'consumo_fim': '20:00'}),
        'Consumo diário: 17:00 às 20:00');
    expect(condicaoConsumo({}), isEmpty);
  });
}
