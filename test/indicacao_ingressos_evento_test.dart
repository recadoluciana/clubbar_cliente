import 'package:clubbar_cliente/models/evento_lote.dart';
import 'package:clubbar_cliente/screens/home/indicacao_ingressos_evento.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final agora = DateTime(2026, 12, 9, 12);
  EventoLote lote({
    double preco = 0,
    String tipo = 'INTEIRA',
    int total = 10,
    String status = 'ATIVO',
    String inicio = '',
    String fim = '',
  }) => EventoLote(
    loteId: 1,
    eventoId: 1,
    nome: 'Lote',
    preco: preco,
    tipoIngresso: tipo,
    qtTotal: total,
    qtVendida: 0,
    status: status,
    dataInicioVenda: inicio,
    dataFimVenda: fim,
  );

  test('prioriza venda paga quando há opções pagas e gratuitas', () {
    expect(
      indicacaoIngressosEvento([lote(), lote(preco: 12)], agora),
      'Ingressos a partir de R\$ 12,00',
    );
  });
  test('mostra o menor preço disponível formatado em reais', () {
    expect(
      indicacaoIngressosEvento([
        lote(preco: 1500),
        lote(preco: 5, total: 0),
        lote(preco: 1234.5),
        lote(preco: 10, inicio: '2099-01-01T00:00:00'),
      ], agora),
      'Ingressos a partir de R\$ 1.234,50',
    );
  });
  test('mostra gratuito para preço zero ou modalidade cortesia', () {
    expect(indicacaoIngressosEvento([lote()], agora), 'Ingresso gratuito');
    expect(
      indicacaoIngressosEvento([lote(preco: 10, tipo: 'CORTESIA')], agora),
      'Ingresso gratuito',
    );
  });
  test('ignora ingressos esgotados ou fora do período de venda', () {
    expect(
      indicacaoIngressosEvento([lote(preco: 10, total: 0), lote()], agora),
      'Ingresso gratuito',
    );
    expect(
      indicacaoIngressosEvento([
        lote(status: 'INATIVO'),
        lote(preco: 10, inicio: '2099-01-01T00:00:00'),
      ], agora),
      'Ingressos indisponíveis',
    );
    expect(indicacaoIngressosEvento([], agora), 'Ingressos indisponíveis');
  });
  test('indica esgotamento de ingressos pagos e de cortesias', () {
    expect(
      indicacaoIngressosEvento([lote(preco: 15, total: 0)], agora),
      'Ingressos esgotados',
    );
    expect(
      indicacaoIngressosEvento([lote(tipo: 'CORTESIA', total: 0)], agora),
      'Ingressos esgotados',
    );
    expect(
      indicacaoIngressosEvento([lote(status: 'ESGOTADO')], agora),
      'Ingressos esgotados',
    );
    expect(
      indicacaoIngressosEvento([
        lote(total: 0),
        lote(preco: 15, inicio: '2099-01-01T00:00:00'),
      ], agora),
      'Ingressos indisponíveis',
    );
  });
}
