import 'package:flutter/widgets.dart';

void retomarApplePayStripe() {}

class StripeApplePayEmbutido extends StatelessWidget {
  const StripeApplePayEmbutido({
    super.key,
    required Future<({Uri url, String? referencia})?> Function() preparar,
    required this.alternativo,
    required bool bloqueado,
    required ValueChanged<bool> aoProcessar,
  });

  final Widget alternativo;

  @override
  Widget build(BuildContext context) => alternativo;
}
