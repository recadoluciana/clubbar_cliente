import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'config/app_config.dart';
import 'services/auth_storage.dart';
import 'services/notificacoes_promocionais.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) AppConfig.iniciarApplePayWeb(Uri.base);
  await initializeDateFormatting('pt_BR', null);
  runApp(const ClubbarApp());
  unawaited(_restaurarNotificacoes());
}

Future<void> _restaurarNotificacoes() async {
  try {
    await NotificacoesPromocionais.instance.inicializar();
    final token = await AuthStorage().obterToken();
    if (token != null && token.isNotEmpty) {
      await NotificacoesPromocionais.instance.ativar(token);
    }
  } catch (_) {
    // O aplicativo pode ser usado normalmente se as notificações falharem.
  }
}
