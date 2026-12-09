import 'dart:math' as math;

/// Mantém os banners horizontais na altura original e amplia os quadrados e verticais,
/// limitando a altura para que o restante da página continue acessível.
double alturaBannerEvento({
  required double largura,
  required double alturaTela,
  double? proporcao,
}) {
  const alturaPadrao = 210.0;
  if (proporcao == null ||
      !proporcao.isFinite ||
      proporcao <= 0 ||
      proporcao > 1) {
    return alturaPadrao;
  }
  final limite = math.max(alturaPadrao, alturaTela * 0.65);
  return (largura / proporcao).clamp(alturaPadrao, limite).toDouble();
}
