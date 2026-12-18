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
      AppConfig.iniciarApplePayWeb(piloto);
      expect(disponivel(prod, devApi, devMerchant), isFalse);
      expect(disponivel(dev, api, merchant), isFalse);
      expect(disponivel(prod, api, devMerchant), isFalse);
      expect(disponivel(dev, devApi, merchant), isFalse);
    },
  );

  test('piloto web limita o total a dez reais', () {
    expect(AppConfig.valorApplePayPermitido(10, api: api), isTrue);
    for (final valor in [0.0, 5.0, 9.99, 10.01, double.nan, double.infinity]) {
      expect(AppConfig.valorApplePayPermitido(valor, api: api), isFalse);
    }
    expect(AppConfig.valorApplePayPermitido(10, api: devApi), isTrue);
  });

  test(
    'Orders só no link de produção para produtos de R\$ 10 do Forró do X',
    () {
      bool orders(
        String servidor,
        int loja,
        double total, {
        bool ingresso = false,
      }) => AppConfig.usarOrdersApplePay(
        api: servidor,
        lojaId: loja,
        valor: total,
        ingresso: ingresso,
      );
      expect(orders(api, 2, 10), isFalse);
      AppConfig.iniciarApplePayWeb(piloto);
      expect(orders(api, 2, 10), isTrue);
      expect(
        orders('https://apiclubbar-production.up.railway.app', 2, 10),
        isTrue,
      );
      expect(orders(devApi, 2, 10), isFalse);
      expect(orders(api, 1, 10), isFalse);
      expect(orders(api, 2, 10, ingresso: true), isFalse);
      expect(orders(api, 2, 5), isFalse);
      expect(orders(api, 2, 10.01), isFalse);
    },
  );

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
