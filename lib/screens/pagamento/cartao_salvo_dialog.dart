import 'package:material_ui/material_ui.dart';

typedef EscolhaCartaoSalvo = ({Map<String, String>? cartao});

class CartaoSalvoDialog extends StatelessWidget {
  const CartaoSalvoDialog({super.key, required this.cartoes});

  final List<Map<String, String>> cartoes;

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    elevation: 12,
    shadowColor: Colors.black54,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    title: Row(
      children: [
        const Expanded(
          child: Text(
            'Meus cartões',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        IconButton(
          tooltip: 'Fechar',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ],
    ),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Selecione o cartão desejado.'),
          const SizedBox(height: 16),
          for (final cartao in cartoes)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: Colors.white,
                elevation: 2,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: Color(0xFFE6E9EE)),
                ),
                child: InkWell(
                  onTap: () => Navigator.pop<EscolhaCartaoSalvo>(
                    context,
                    (cartao: cartao),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        _BandeiraCartao(bandeira: cartao['bandeira'] ?? ''),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '${(cartao['bandeira'] ?? '').toUpperCase()} •••• ${(cartao['final'] ?? '').isEmpty ? 'final indisponível' : cartao['final']}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
    actions: [
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.green.shade800,
          foregroundColor: Colors.white,
        ),
        onPressed: () => Navigator.pop<EscolhaCartaoSalvo>(
          context,
          (cartao: null),
        ),
        child: const Text('Usar outro cartão'),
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
