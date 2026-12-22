import 'package:clubbar_cliente/utils/consumo_promocao.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('validade própria prevalece, inclusive com expiração da loja desativada', () {
    const campanha = {'validade_ticket_dias': 1};
    expect(validadeFichasPromocao(campanha, diasPadrao: 0),
        'Você terá 1 dia após a compra para consumir.');
    expect(validadeFichasPromocao(campanha, diasPadrao: 30, resumo: true),
        'Fichas por 1 dia');
    expect(validadeFichasPromocao(campanha, diasPadrao: null, emIngles: true),
        'Use your vouchers within 1 day of purchase.');
  });

  test('usa o padrão da loja e diferencia resposta antiga de fichas sem vencimento', () {
    expect(validadeFichasPromocao({'validade_ticket_dias': null}, diasPadrao: 90),
        'Você terá 90 dias após a compra para consumir.');
    expect(validadeFichasPromocao({'tipo': 'CORTESIA'}, diasPadrao: 7),
        'Você terá 7 dias após o resgate para consumir.');
    expect(validadeFichasPromocao({}, diasPadrao: 0), 'Fichas sem prazo de validade.');
    expect(validadeFichasPromocao({}, diasPadrao: null), isEmpty);
  });

  test('respeita o primeiro vencimento entre ficha e fim do evento', () {
    for (final dias in [0, 2, 7]) {
      expect(validadeFichasPromocao({}, diasPadrao: dias, diasAteFimEvento: 2),
          'Use as fichas até o fim do evento.');
    }
    expect(validadeFichasPromocao({'validade_ticket_dias': 1},
        diasPadrao: 90, diasAteFimEvento: 2, resumo: true), 'Fichas por 1 dia');
  });

  test('descreve dias, horários e períodos que cruzam a meia-noite', () {
    expect(condicaoConsumo({'consumo_dias': [4], 'consumo_inicio': '17:00', 'consumo_fim': '20:00'}),
        'Consumo: quinta-feira, 17:00 às 20:00');
    expect(condicaoConsumo({'consumo_dias': [4]}), 'Consumo: quinta-feira');
    expect(condicaoConsumo({'consumo_dias': [4], 'consumo_inicio': '22:00', 'consumo_fim': '02:00'}),
        'Consumo: quinta-feira, 22:00 às 02:00 (dia seguinte)');
    expect(condicaoConsumo({'consumo_inicio': '17:00', 'consumo_fim': '20:00'}),
        'Consumo diário: 17:00 às 20:00');
    expect(condicaoConsumo({}), isEmpty);
    expect(condicaoPromocao({'consumo_dias': [4], 'consumo_inicio': '17:00', 'consumo_fim': '20:00'}),
        'Retirada apenas às quintas-feiras, das 17:00 às 20:00');
    expect(condicaoPromocao({'consumo_dias': [6]}),
        'Retirada apenas aos sábados');
    expect(condicaoPromocao({'consumo_dias': [4], 'consumo_inicio': '22:00', 'consumo_fim': '02:00'}),
        'Retirada apenas às quintas-feiras, das 22:00 às 02:00 do dia seguinte');
    expect(condicaoPromocao({'consumo_inicio': '17:00', 'consumo_fim': '20:00'}, emIngles: true),
        'Pickup only every day, from 17:00 to 20:00');
  });

  test('descreve horários de retirada na ficha', () {
    expect(
      condicaoConsumo({
        'consumo_dias': [4, 6], 'consumo_inicio': '22:00', 'consumo_fim': '02:00',
      }, paraRetirada: true),
      'Retirar na quinta-feira e no sábado, de 22:00 às 02:00 do dia seguinte',
    );
    expect(
      condicaoConsumo({'consumo_dias': [4]}, paraRetirada: true),
      'Retirar na quinta-feira',
    );
    expect(
      condicaoConsumo({'consumo_inicio': '17:00', 'consumo_fim': '20:00'}, paraRetirada: true),
      'Retirar todos os dias, de 17:00 às 20:00',
    );
    expect(condicaoConsumo({}, paraRetirada: true), isEmpty);
  });
}
