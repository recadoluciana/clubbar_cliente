// lib/utils/date_formatters.dart

import 'package:intl/intl.dart';

import 'horario_brasil.dart';

class DateFormatters {
  static String terminoEvento(String inicio, String fim) {
    final dataInicio = HorarioBrasil.deTextoBrasil(inicio);
    final dataFim = HorarioBrasil.deTextoBrasil(fim);
    if (dataInicio != null &&
        dataFim != null &&
        dataInicio.year == dataFim.year &&
        dataInicio.month == dataFim.month &&
        dataInicio.day == dataFim.day) {
      return "até ${DateFormat("HH'h'mm").format(dataFim)}";
    }
    return 'até ${dataCompleta(fim)}';
  }

  static String dataCompleta(String valor) {
    if (valor.trim().isEmpty) return 'Data não informada';

    try {
      final data = HorarioBrasil.deTextoBrasil(valor);
      if (data == null) return valor;

      final diaSemana = DateFormat('EEEE', 'pt_BR').format(data);
      final dataFormatada = DateFormat('dd/MM/yyyy').format(data);
      final hora = DateFormat('HH\'h\'mm').format(data);

      final diaSemanaFormatado =
          diaSemana[0].toLowerCase() + diaSemana.substring(1);

      return '$diaSemanaFormatado, $dataFormatada, ${data.hour == 1 ? "à" : "às"} $hora';
    } catch (_) {
      return valor;
    }
  }

  static String dataHoraSimples(String valor) {
    if (valor.trim().isEmpty) return 'Não informado';

    try {
      final data = HorarioBrasil.deTextoBrasil(valor);
      if (data == null) return valor;

      return DateFormat('dd/MM/yyyy \'às\' HH\'h\'mm', 'pt_BR').format(data);
    } catch (_) {
      return valor;
    }
  }

  static String periodo(String inicio, String fim) {
    final ini = dataCompleta(inicio);
    final fimFmt = dataCompleta(fim);

    if (inicio.trim().isEmpty && fim.trim().isEmpty) {
      return 'Período não informado';
    }

    if (inicio.trim().isEmpty) {
      return 'Até $fimFmt';
    }

    if (fim.trim().isEmpty) {
      return 'A partir de $ini';
    }

    return '$ini, até $fimFmt';
  }
}
