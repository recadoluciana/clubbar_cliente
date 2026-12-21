import 'package:material_ui/material_ui.dart';

class CardHistoricoItem extends StatelessWidget {
  const CardHistoricoItem({
    super.key,
    required this.imagem,
    required this.titulo,
    required this.resumo,
    required this.detalhes,
    this.acao,
  });

  final Widget imagem;
  final String titulo;
  final List<Widget> resumo;
  final List<Widget> detalhes;
  final Widget? acao;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox.square(dimension: 62, child: imagem),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      ...resumo,
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: LayoutBuilder(
                          builder: (context, constraints) => Row(
                            children: List.generate(
                              (constraints.maxWidth / 7).floor(),
                              (_) => Container(
                                width: 4,
                                height: 1,
                                margin: const EdgeInsets.only(right: 3),
                                color: Colors.grey.shade400,
                              ),
                            ),
                          ),
                        ),
                      ),
                      ...detalhes,
                    ],
                  ),
                ),
              ],
            ),
            if (acao case final Widget botao)
              Align(alignment: Alignment.centerRight, child: botao),
          ],
        ),
      ),
    );
  }
}
