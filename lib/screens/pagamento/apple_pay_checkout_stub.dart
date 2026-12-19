import 'package:flutter/material.dart';

bool applePayDisponivelNoDispositivo() => false;
Future<bool> verificarApplePayDisponivelNoDispositivo() async => false;

/// Apple Pay is available only on supported web browsers.
class ApplePayCheckoutScreen extends StatelessWidget {
  const ApplePayCheckoutScreen({
    super.key,
    required this.publicKey,
    required this.amount,
    required this.merchantId,
    required this.certificateId,
    required this.domainName,
    required this.onToken,
    this.aoReiniciar,
    this.prepararPagamento,
    this.desabilitado = false,
  });

  final String publicKey;
  final double amount;
  final String merchantId;

  /// Mercado Pago's public certificate hash.
  final String certificateId;
  final String domainName;
  final ValueChanged<String>? aoReiniciar;
  final Future<bool>? Function()? prepararPagamento;
  final bool desabilitado;

  /// Return true only when the backend has confirmed approval.
  final Future<bool> Function(String token, String paymentMethodId, String? deviceId) onToken;

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(child: Text('Apple Pay indisponível nesta plataforma.')),
  );
}
