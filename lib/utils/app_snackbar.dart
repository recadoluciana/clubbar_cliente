import 'package:material_ui/material_ui.dart';

class AppSnackBar {
  static void sucesso(BuildContext context, String mensagem) {
    sucessoNoMessenger(ScaffoldMessenger.of(context), mensagem);
  }

  static void sucessoNoMessenger(
    ScaffoldMessengerState messenger,
    String mensagem, {
    Duration duracao = const Duration(seconds: 4),
  }) {
    _mostrarNoMessenger(
      messenger,
      mensagem,
      Colors.green.shade700,
      Colors.white,
      Icons.check_circle_rounded,
      duracao: duracao,
    );
  }

  static void erro(BuildContext context, String mensagem) {
    _mostrar(
      context,
      mensagemSegura(mensagem),
      Colors.red.shade700,
      Colors.white,
      Icons.error_rounded,
    );
  }

  /// Não mostra detalhes internos de rede ou infraestrutura ao cliente.
  /// Mensagens de regra de negócio, escritas de forma clara pela API, são
  /// preservadas.
  static String mensagemSegura(String mensagem) {
    final texto = mensagem.trim();
    final textoLower = texto.toLowerCase();
    if (textoLower.contains('timeout')) {
      return 'O servidor demorou para responder. Tente novamente.';
    }
    if (textoLower.contains('socketexception') ||
        textoLower.contains('failed host lookup') ||
        textoLower.contains('connection refused')) {
      return 'Sem conexão com a internet ou servidor indisponível.';
    }
    final contemDetalheTecnico =
        texto.isEmpty ||
        texto.startsWith('{') ||
        texto.startsWith('[') ||
        texto.length > 350 ||
        textoLower.contains('traceback') ||
        textoLower.contains('stack trace') ||
        textoLower.contains('sqlalchemy') ||
        textoLower.contains('pymysql') ||
        textoLower.contains('mysql') ||
        textoLower.contains('socketexception') ||
        textoLower.contains('formatexception') ||
        textoLower.contains('internal server error') ||
        textoLower.contains('<html');

    if (contemDetalheTecnico) {
      return 'Não foi possível concluir a operação agora. Tente novamente em instantes.';
    }
    return texto;
  }

  static void aviso(BuildContext context, String mensagem) {
    _mostrar(
      context,
      mensagem,
      Colors.amber.shade700,
      Colors.black,
      Icons.warning_amber_rounded,
    );
  }

  static void info(BuildContext context, String mensagem) {
    _mostrar(
      context,
      mensagem,
      Colors.blue.shade700,
      Colors.white,
      Icons.info_rounded,
    );
  }

  static void _mostrar(
    BuildContext context,
    String mensagem,
    Color backgroundColor,
    Color foregroundColor,
    IconData icon,
  ) {
    _mostrarNoMessenger(
      ScaffoldMessenger.of(context),
      mensagem,
      backgroundColor,
      foregroundColor,
      icon,
    );
  }

  static void _mostrarNoMessenger(
    ScaffoldMessengerState messenger,
    String mensagem,
    Color backgroundColor,
    Color foregroundColor,
    IconData icon, {
    Duration duracao = const Duration(seconds: 4),
  }) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.fixed,
        elevation: 6,
        duration: duracao,
        backgroundColor: backgroundColor,
        content: Row(
          children: [
            Icon(icon, color: foregroundColor, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                mensagem,
                style: TextStyle(
                  color: foregroundColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
