import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../utils/horario_brasil.dart';
import 'clubbar_app_bar.dart';

class PagamentoCheckoutAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String nomeLoja;
  final ValueListenable<Duration>? tempoReserva;
  final bool mostrarVoltar;

  const PagamentoCheckoutAppBar({
    super.key,
    this.nomeLoja = '',
    this.tempoReserva,
    this.mostrarVoltar = true,
  });

  @override
  Size get preferredSize => const Size.fromHeight(58);

  @override
  Widget build(BuildContext context) => ClubbarAppBar(
    titulo: nomeLoja.trim().isEmpty ? 'Pagamento com cartão' : 'Pagamento - ${nomeLoja.trim()}',
    mostrarVoltar: mostrarVoltar,
    mostrarSessao: false,
    actions: [
      if (tempoReserva != null)
        ValueListenableBuilder<Duration>(
          valueListenable: tempoReserva!,
          builder: (context, tempo, _) {
            final segundos = HorarioBrasil.segundosRestantes(tempo);
            final relogio = '${(segundos ~/ 60).toString().padLeft(2, '0')}:${(segundos % 60).toString().padLeft(2, '0')}';
            return Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.timer_outlined, color: Colors.red, size: 18),
                const SizedBox(width: 4),
                Text(relogio, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w800, fontSize: 16)),
              ]),
            );
          },
        ),
    ],
  );
}
