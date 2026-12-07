import 'package:material_ui/material_ui.dart';

class CartaoSalvoDialog extends StatelessWidget {
  const CartaoSalvoDialog({super.key, required this.cartoes, this.global = false});

  final List<Map<String, String>> cartoes;
  final bool global;

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    elevation: 12,
    shadowColor: Colors.black54,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    title: const Text('Meus cartões', style: TextStyle(fontWeight: FontWeight.bold)),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(cartoes.length == 1
              ? (global ? 'Deseja usar este cartão salvo no Clubbar?' : 'Deseja usar este cartão salvo neste estabelecimento?')
              : 'Escolha um dos cartões salvos na próxima tela:'),
          const SizedBox(height: 16),
          for (final cartao in cartoes)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE6E9EE)),
                boxShadow: const [BoxShadow(color: Color(0x18000000), blurRadius: 8, offset: Offset(0, 3))],
              ),
              child: Row(children: [
                _BandeiraCartao(bandeira: cartao['bandeira'] ?? ''),
                const SizedBox(width: 12),
                Expanded(child: Text(
                  '${(cartao['bandeira'] ?? '').toUpperCase()} •••• ${(cartao['final'] ?? '').isEmpty ? 'final indisponível' : cartao['final']}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                )),
              ]),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        style: TextButton.styleFrom(foregroundColor: const Color(0xFF1565C0)),
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Outro cartão'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFFFFC107),
          foregroundColor: const Color(0xFF211900),
          elevation: 3,
        ),
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Usar cartão salvo'),
      ),
    ],
  );
}

class _BandeiraCartao extends StatelessWidget {
  const _BandeiraCartao({required this.bandeira});
  final String bandeira;

  @override
  Widget build(BuildContext context) {
    final nome = bandeira.toLowerCase();
    final cor = switch (nome) {
      'visa' => const Color(0xFF1A237E),
      'master' || 'mastercard' => const Color(0xFF202124),
      'amex' || 'american_express' => const Color(0xFF1976D2),
      'elo' => const Color(0xFF242424),
      'hipercard' => const Color(0xFFC62828),
      _ => const Color(0xFF455A64),
    };
    final texto = switch (nome) {
      'visa' => 'VISA',
      'master' || 'mastercard' => 'mastercard',
      'amex' || 'american_express' => 'AMEX',
      'elo' => 'elo',
      'hipercard' => 'Hiper',
      _ => '',
    };
    return Container(
      width: 56,
      height: 38,
      decoration: BoxDecoration(
        color: cor,
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 2))],
      ),
      alignment: Alignment.center,
      child: nome == 'master' || nome == 'mastercard'
          ? Stack(alignment: Alignment.center, children: [
              Positioned(left: 13, top: 6, child: _circulo(const Color(0xFFEB001B))),
              Positioned(left: 25, top: 6, child: _circulo(const Color(0xFFF79E1B))),
              const Positioned(bottom: 3, child: Text('mastercard',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 7))),
            ])
          : texto.isEmpty
          ? const Icon(Icons.credit_card, color: Colors.white, size: 24)
          : Text(texto, textAlign: TextAlign.center, maxLines: 1,
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold,
                  fontSize: texto.length > 7 ? 8 : 13)),
    );
  }

  Widget _circulo(Color cor) => Container(
    width: 18, height: 18,
    decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
  );
}
