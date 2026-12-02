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
  });
  final String publicKey;
  final double amount;
  final String payerEmail;
  final String payerDocument;
  final bool permiteParcelamento;
  final ValueListenable<Duration>? tempoReserva;
  final String nomeLoja;
  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(child: Text('Pagamento indisponível nesta plataforma.')),
  );
}
