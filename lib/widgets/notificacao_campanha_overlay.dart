import 'package:material_ui/material_ui.dart';

import '../services/conteudo_notificacao.dart';

class NotificacaoCampanhaOverlay extends StatelessWidget {
  const NotificacaoCampanhaOverlay({
    super.key,
    required this.fila,
    required this.child,
  });
  final FilaNotificacoes fila;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<ConteudoNotificacao?>(
        valueListenable: fila.atual,
        builder: (context, conteudo, _) => Stack(
          children: [
            child,
            if (conteudo != null) ...[
              const Positioned.fill(
                child: ModalBarrier(color: Colors.black54, dismissible: false),
              ),
              Center(
                child: AlertDialog(
                  title: Text(conteudo.titulo),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (conteudo.urlBanner != null &&
                            conteudo.urlBanner!.isNotEmpty) ...[
                          Image.network(
                            conteudo.urlBanner!,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                          const SizedBox(height: 12),
                        ],
                        Text(conteudo.mensagem),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: fila.fechar,
                      child: const Text('Fechar'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
}
