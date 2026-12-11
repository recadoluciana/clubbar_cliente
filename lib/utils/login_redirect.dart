import 'package:material_ui/material_ui.dart';

import '../screens/login/login_screen.dart';
import 'app_snackbar.dart';

Future<bool> direcionarParaLogin(
  BuildContext context, {
  String mensagem = 'Faça login para continuar.',
  bool retornarAoConcluir = false,
}) async {
  AppSnackBar.info(context, mensagem);
  return await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => LoginScreen(retornarAoConcluir: retornarAoConcluir),
        ),
      ) ??
      false;
}
