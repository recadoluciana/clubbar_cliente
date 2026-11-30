import 'package:clubbar_cliente/utils/horario_brasil.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('datas do banco mantêm dia e hora de Brasília', () {
    expect(HorarioBrasil.deTextoBrasil('2026-11-29T20:32:05-03:00'),
        DateTime(2026, 11, 29, 20, 32, 5));
    expect(HorarioBrasil.deTextoBrasil('2026-11-30T00:05:00'),
        DateTime(2026, 11, 30, 0, 5));
  });
}
