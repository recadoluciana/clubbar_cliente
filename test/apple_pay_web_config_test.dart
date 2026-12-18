import 'package:clubbar_cliente/config/app_config.dart';
import 'package:clubbar_cliente/screens/pagamento/apple_pay_orders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const api = 'https://api.clubbar.com.br';
  const devApi = 'https://apiclubbar-desenvolvimento.up.railway.app';
  const merchant = 'merchant.br.com.clubbar';
  const devMerchant = '$merchant.desenvolvimento';
  final prod = Uri.parse('https://app.clubbar.com.br');
  final dev = Uri.parse('https://dev-app.clubbar.com.br');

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

  test('produção funciona pelo link normal e mantém os links antigos', () {
    expect(disponivel(prod, api, merchant), isTrue);
    final antigo = prod.replace(queryParameters: {'applePay': '1'});
    expect(disponivel(antigo, api, merchant), isTrue);
    expect(disponivel(antigo, api, merchant, ''), isFalse);
    expect(
      disponivel(
        prod,
        'https://apiclubbar-production.up.railway.app',
        merchant,
      ),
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
      expect(disponivel(prod, devApi, devMerchant), isFalse);
      expect(disponivel(dev, api, merchant), isFalse);
      expect(disponivel(prod, api, devMerchant), isFalse);
      expect(disponivel(dev, devApi, merchant), isFalse);
    },
  );

  bool permitido(
    double valor, {
    String servidor = api,
    bool ingresso = false,
    bool habilitado = true,
  }) => AppConfig.applePayWebPermitido(
    valor: valor,
    api: servidor,
    ingresso: ingresso,
    produtosHabilitados: habilitado,
  );

  test('Apple Pay aceita totais em reais e centavos', () {
    for (final valor in [5.0, 9.99, 10.0, 10.01, 125.80]) {
      expect(permitido(valor), isTrue);
    }
    for (final valor in [-1.0, 0.0, 0.001, double.nan, double.infinity]) {
      expect(permitido(valor), isFalse);
    }
  });

  test('produção exige produtos habilitados e sempre usa Orders', () {
    const railway = 'https://apiclubbar-production.up.railway.app';
    for (final servidor in [api, railway]) {
      expect(AppConfig.usarOrdersApplePay(api: servidor), isTrue);
      expect(permitido(5, servidor: servidor), isTrue);
      expect(permitido(10, servidor: servidor, habilitado: false), isFalse);
      expect(permitido(10, servidor: servidor, ingresso: true), isFalse);
    }
    expect(permitido(10, servidor: 'https://outra.com.br'), isFalse);
    expect(AppConfig.usarOrdersApplePay(api: devApi), isFalse);
    expect(permitido(10, servidor: devApi), isTrue);
  });

  test('recusa explícita e aprovação não fazem consultas extras', () async {
    Future<Map<String, dynamic>> inesperada(String _) =>
        throw StateError('GET');
    expect(
      await confirmarOrderApplePay({'status': 'APPROVED'}, inesperada),
      isTrue,
    );
    await expectLater(
      confirmarOrderApplePay({'status': 'REJECTED'}, inesperada),
      throwsA(isA<ApplePayRecusado>()),
    );
  });

  test('pendência é conciliada pela referência sem nova cobrança', () async {
    final resposta = <String, dynamic>{
      'status': 'PENDING',
      'external_reference': 'ref',
    };
    final pago = await confirmarOrderApplePay(resposta, (ref) async {
      expect(ref, 'ref');
      return {'status': 'PAGO', 'pagamento_id': 'ORD123'};
    });
    expect(pago, isTrue);
    expect(resposta['pagamento_id'], 'ORD123');
  });
}
