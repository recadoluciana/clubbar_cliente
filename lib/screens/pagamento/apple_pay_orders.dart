class ApplePayRecusado implements Exception {
  const ApplePayRecusado();
}

class ApplePayNaoEnviado implements Exception {
  const ApplePayNaoEnviado(this.mensagem);

  final String mensagem;
}

/// Enquanto o resultado for incerto, só consulta. Nunca reenvia o token.
Future<bool> confirmarOrderApplePay(
  Map<String, dynamic> resposta,
  Future<Map<String, dynamic>> Function(String referencia) consultar,
) async {
  final status = resposta['status'];
  if (status == 'APPROVED') return true;
  if (status == 'REJECTED' || status == 'CANCELLED') {
    throw const ApplePayRecusado();
  }
  final referencia = resposta['external_reference']?.toString() ?? '';
  if (referencia.isEmpty) return false;
  for (var tentativa = 0; tentativa < 3; tentativa++) {
    if (tentativa > 0) await Future<void>.delayed(const Duration(seconds: 2));
    final resultado = await consultar(referencia);
    if (resultado['status'] == 'CANCELADO') throw const ApplePayRecusado();
    if (resultado['status'] == 'PAGO') {
      resposta['pagamento_id'] = resultado['pagamento_id'];
      resposta['status'] = 'APPROVED';
      return true;
    }
  }
  return false;
}
