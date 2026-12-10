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
      'Comprar ingresso',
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
}
