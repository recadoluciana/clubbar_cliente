import 'package:material_ui/material_ui.dart';
// O campo seguro do SDK ainda usa tipos Material legados.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as material_legado;
import 'package:mercadopago_sdk_flutter/mercadopago_sdk_flutter.dart';

import 'mercado_pago_card_screen.dart';

class MercadoPagoCartaoSalvoScreen extends StatefulWidget {
  const MercadoPagoCartaoSalvoScreen({super.key, required this.publicKey, required this.cards});
  final String publicKey;
  final List<Map<String, String>> cards;

  @override
  State<MercadoPagoCartaoSalvoScreen> createState() => _MercadoPagoCartaoSalvoScreenState();
}

class _MercadoPagoCartaoSalvoScreenState extends State<MercadoPagoCartaoSalvoScreen> {
  final _cvv = PciFieldState();
  late Map<String, String> _card;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _card = widget.cards.first;
    try {
      final sdk = MercadoPagoSDK.shared;
      if (sdk.isInitialized) {
        sdk.setNewConfiguration(publicKey: widget.publicKey, countryCode: Country.brazil.code, locale: 'pt-BR');
      } else {
        sdk.initialize(publicKey: widget.publicKey, countryCode: Country.brazil.code, locale: 'pt-BR');
      }
    } catch (_) {
      _error = 'Não foi possível iniciar o pagamento.';
    }
  }

  @override
  void dispose() {
    _cvv.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    setState(() { _loading = true; _error = null; });
    try {
      final result = await MercadoPagoSDK.shared.coreMethods.createTokenForSavedCard(
        cardId: _card['id']!, securityCode: _cvv,
      );
      if (!mounted) return;
      if (result case Success(:final data)) {
        Navigator.pop(context, MercadoPagoCardData(
          token: data.token, paymentMethodId: _card['bandeira']!,
          issuerId: _card['issuer_id'], installments: 1, payerDocument: '',
          cartaoSalvoId: _card['id'],
        ));
      } else {
        setState(() => _error = 'Não foi possível validar o código de segurança.');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível validar o cartão.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Cartão salvo')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      DropdownButtonFormField<String>(
        initialValue: _card['id'],
        items: widget.cards.map((card) => DropdownMenuItem(
          value: card['id'], child: Text('${card['bandeira']} •••• ${card['final']}'),
        )).toList(),
        onChanged: _loading ? null : (value) => setState(() {
          _card = widget.cards.firstWhere((card) => card['id'] == value);
          _cvv.clear(); _error = null;
        }),
      ),
      const SizedBox(height: 20),
      // ignore: deprecated_member_use
      MaterialUiCompatibilityBridge(child: material_legado.Material(
        type: material_legado.MaterialType.transparency,
        child: SecurityCodeField(controller: _cvv, label: 'Código de segurança (CVV/CVC)', enabled: !_loading,
          decoration: const material_legado.InputDecoration(border: material_legado.OutlineInputBorder())),
      )),
      if (_error != null) Text(_error!),
      const SizedBox(height: 20),
      FilledButton(onPressed: _loading ? null : _submit, child: const Text('Pagar')),
    ]),
  );
}
