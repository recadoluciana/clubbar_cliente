import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';

class MercadoPagoBrickScreen extends StatelessWidget {
  const MercadoPagoBrickScreen({
    super.key,
    required this.publicKey,
    required this.amount,
    this.payerEmail = '',
    this.payerDocument = '',
    this.permiteParcelamento = false,
    this.tempoReserva,
    this.nomeLoja = '',
    this.customerId,
    this.cardIds = const [],
    this.cardDetails = const [],
    this.gerarDoisTokens = false,
  });
  final String publicKey;
  final double amount;
  final String payerEmail;
  final String payerDocument;
  final bool permiteParcelamento;
  final ValueListenable<Duration>? tempoReserva;
  final String nomeLoja;
  final String? customerId;
  final List<String> cardIds;
  final List<Map<String, String>> cardDetails;
  final bool gerarDoisTokens;
  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(child: Text('Pagamento indisponível nesta plataforma.')),
  );
}
