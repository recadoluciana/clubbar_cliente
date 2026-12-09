import 'package:flutter_test/flutter_test.dart';
import 'package:clubbar_cliente/screens/home/altura_banner_evento.dart';

void main() {
  test('amplia banners quadrados', () {
    expect(alturaBannerEvento(largura: 360, alturaTela: 800, proporcao: 1), 360);
  });
  test('banner horizontal mantém a altura anterior', () {
    expect(
      alturaBannerEvento(largura: 360, alturaTela: 800, proporcao: 1.8),
      210,
    );
  });

  test('cartaz vertical cresce sem ultrapassar a área da tela', () {
    final altura = alturaBannerEvento(
      largura: 360,
      alturaTela: 800,
      proporcao: 0.8,
    );
    expect(altura, greaterThan(210));
    expect(altura, 450);
    expect(
      alturaBannerEvento(largura: 360, alturaTela: 800, proporcao: 0.4),
      520,
    );
  });

  test('imagem ausente ou inválida mantém altura segura', () {
    expect(alturaBannerEvento(largura: 360, alturaTela: 800), 210);
    expect(
      alturaBannerEvento(largura: 360, alturaTela: 800, proporcao: 0),
      210,
    );
  });
}
