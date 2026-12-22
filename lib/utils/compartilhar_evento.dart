import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_config.dart';
import 'app_snackbar.dart';

Future<void> compartilharConviteEvento({
  required BuildContext context,
  required BuildContext botaoContext,
  required int eventoId,
  required String titulo,
  required String data,
  required String local,
  String endereco = '',
}) async {
  final enderecoCompleto = [
    if (local.isNotEmpty) '📍 $local',
    if (endereco.isNotEmpty) endereco,
  ].join('\n');
  final url = '${AppConfig.appWebUrl}/compartilhar/evento/$eventoId';
  final convite = [
    '🎟️ $titulo',
    if (data.isNotEmpty) '\n📅 $data',
    if (enderecoCompleto.isNotEmpty) '\n$enderecoCompleto',
    '\nGaranta seu ingresso e o que vai consumir acessando o app Clubbar.',
    '\n👉 Acesse:\n$url${kIsWeb ? '?v=2' : ''}',
  ].join('\n');

  if (kIsWeb) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            const Expanded(child: Text('Compartilhar evento')),
            IconButton(
              tooltip: 'Fechar',
              onPressed: () => Navigator.pop(dialogContext),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        content: const Text('Escolha como deseja enviar o convite.'),
        actions: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextButton.icon(
                onPressed: () async {
                  try {
                    await Clipboard.setData(ClipboardData(text: convite));
                    if (!dialogContext.mounted || !context.mounted) return;
                    Navigator.pop(dialogContext);
                    AppSnackBar.sucesso(
                      context,
                      'Convite copiado. Agora é só colar onde desejar.',
                    );
                  } catch (_) {
                    if (context.mounted) {
                      AppSnackBar.erro(
                        context,
                        'Não foi possível copiar o convite.',
                      );
                    }
                  }
                },
                icon: const Icon(Icons.copy),
                label: const Text(
                  'Copiar convite',
                  style: TextStyle(fontSize: 14),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () async {
                  try {
                    await Share.share(convite, subject: titulo);
                    if (!dialogContext.mounted || !context.mounted) return;
                    Navigator.pop(dialogContext);
                  } catch (_) {
                    if (context.mounted) {
                      AppSnackBar.erro(
                        context,
                        'Não foi possível compartilhar. Você pode copiar o convite.',
                      );
                    }
                  }
                },
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text(
                  'Compartilhar',
                  style: TextStyle(fontSize: 14),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    return;
  }
  try {
    final caixa = botaoContext.findRenderObject();
    final origem = caixa is RenderBox && caixa.hasSize
        ? caixa.localToGlobal(Offset.zero) & caixa.size
        : null;
    await Share.share(convite, subject: titulo, sharePositionOrigin: origem);
  } catch (_) {
    if (context.mounted) {
      AppSnackBar.erro(
        context,
        'Não foi possível compartilhar o evento. Tente novamente.',
      );
    }
  }
}
