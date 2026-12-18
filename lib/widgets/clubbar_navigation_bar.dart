import 'package:material_ui/material_ui.dart';

import '../services/carteira_badge_notifier.dart';
import 'api_status_indicator.dart';

class ClubbarNavigationBar extends StatelessWidget {
  final int? abaSelecionada;
  final bool mostrarQuantidadeDaLoja;
  final VoidCallback onHome;
  final VoidCallback onCarteira;
  final VoidCallback onCora;

  const ClubbarNavigationBar({
    super.key,
    this.abaSelecionada,
    this.mostrarQuantidadeDaLoja = false,
    required this.onHome,
    required this.onCarteira,
    required this.onCora,
  });

  Widget _item({
    required IconData icone,
    required String texto,
    required bool selecionado,
    required VoidCallback onTap,
    Widget Function(Widget)? comBadge,
  }) {
    final desenho = Icon(
      icone,
      color: selecionado ? Colors.amber.shade700 : Colors.black87,
      size: selecionado ? 21 : 20,
    );
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 46,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  height: 23,
                  child: Center(child: comBadge?.call(desenho) ?? desenho),
                ),
                const SizedBox(height: 1),
                Text(
                  texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.black87,
                    fontSize: 12,
                    height: 1,
                    fontWeight: selecionado ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _badgeCarteira(Widget icone) => ValueListenableBuilder<int>(
    valueListenable: mostrarQuantidadeDaLoja
        ? CarteiraBadgeNotifier.itensDaLojaSelecionada
        : CarteiraBadgeNotifier.quantidadeTotal,
    child: icone,
    builder: (context, total, child) {
      if (total <= 0) return child!;
      return Badge(
        backgroundColor: Colors.amber,
        label: Text(
          total > 99 ? '99+' : '$total',
          style: const TextStyle(
            color: Colors.black,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
        child: child,
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final homeSelecionada = abaSelecionada == 0;
    final carteiraSelecionada = abaSelecionada == 2;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              _item(
                icone: homeSelecionada
                    ? Icons.home_rounded
                    : Icons.home_outlined,
                texto: 'Home',
                selecionado: homeSelecionada,
                onTap: onHome,
              ),
              _item(
                icone: carteiraSelecionada
                    ? Icons.account_balance_wallet
                    : Icons.account_balance_wallet_outlined,
                texto: 'Carteira',
                selecionado: carteiraSelecionada,
                onTap: onCarteira,
                comBadge: _badgeCarteira,
              ),
              Expanded(
                child: ApiStatusIndicator(
                  selecionado: abaSelecionada == 3,
                  onTap: onCora,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
