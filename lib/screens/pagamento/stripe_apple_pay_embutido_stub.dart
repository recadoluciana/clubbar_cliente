import 'package:flutter/widgets.dart';

void retomarApplePayStripe() {}

Widget botaoApplePayStripe({
  required Widget alternativo,
  VoidCallback? onPressed,
  String rotulo = 'Apple Pay',
}) => alternativo;

class StripeApplePayEmbutido extends StatelessWidget {
  const StripeApplePayEmbutido({
    super.key,
    required Future<({Uri url, String? referencia})?> Function() preparar,
    required Widget preparando,
    required this.alternativo,
    required bool bloqueado,
    required ValueChanged<bool> aoProcessar,
    bool direto = false,
  });

  final Widget alternativo;

  @override
  Widget build(BuildContext context) => alternativo;
}
