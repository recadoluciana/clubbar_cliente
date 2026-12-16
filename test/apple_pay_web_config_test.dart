import 'package:clubbar_cliente/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const api = 'https://api.clubbar.com.br';
  const devApi = 'https://apiclubbar-desenvolvimento.up.railway.app';
  const merchant = 'merchant.br.com.clubbar';
  const devMerchant = '$merchant.desenvolvimento';
  final prod = Uri.parse('https://app.clubbar.com.br');
  final dev = Uri.parse('https://dev-app.clubbar.com.br');
  final piloto = prod.replace(queryParameters: {'applePay': '1'});

  bool disponivel(
    Uri pagina,
    String servidor,
    String id, [
    String cert = 'hash',
  ]) => AppConfig.applePayWebDisponivel(
    pagina,
    api: servidor,
    merchant: id,
    certificado: cert,
  );

  setUp(() => AppConfig.iniciarApplePayWeb(prod));

  test('produção exige link de teste e certificado configurado', () {
    expect(disponivel(prod, api, merchant), isFalse);
    AppConfig.iniciarApplePayWeb(piloto);
    expect(disponivel(prod, api, merchant), isTrue);
    expect(
      disponivel(prod, 'https://apiclubbar-production.up.railway.app', merchant),
      isTrue,
    );
    expect(disponivel(prod, 'https://outra.up.railway.app', merchant), isFalse);
    expect(disponivel(prod, api, merchant, '  '), isFalse);
    expect(disponivel(prod.replace(scheme: 'http'), api, merchant), isFalse);
    expect(disponivel(prod.replace(port: 8443), api, merchant), isFalse);
    expect(
      disponivel(prod.replace(host: 'outro.com.br'), api, merchant),
      isFalse,
    );
  });

  test(
    'não mistura domínio, API e identificador Apple de ambientes distintos',
    () {
      expect(disponivel(dev, devApi, devMerchant), isTrue);
      AppConfig.iniciarApplePayWeb(piloto);
      expect(disponivel(prod, devApi, devMerchant), isFalse);
      expect(disponivel(dev, api, merchant), isFalse);
      expect(disponivel(prod, api, devMerchant), isFalse);
      expect(disponivel(dev, devApi, merchant), isFalse);
    },
  );

  test('piloto web limita o total a cinco reais', () {
    expect(AppConfig.valorApplePayPermitido(5, api: api), isTrue);
    for (final valor in [0.0, 4.99, 5.01, 10.0, double.nan, double.infinity]) {
      expect(AppConfig.valorApplePayPermitido(valor, api: api), isFalse);
    }
    expect(AppConfig.valorApplePayPermitido(10, api: devApi), isTrue);
  });
}
