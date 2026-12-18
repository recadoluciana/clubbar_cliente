import 'dart:convert';

import 'package:clubbar_cliente/services/api_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  setUp(() {
    SharedPreferences.setMockInitialValues({'access_token': 'teste'});
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      storage,
      (_) async => 'teste',
    );
  });
  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, null);
  });

  for (final global in [true, false]) {
    for (final ingresso in [true, false]) {
      test(
        'envia o Device ID uma vez (cartão global $global, ingresso $ingresso)',
        () async {
          final api = ApiService();
          var envios = 0;
          final client = MockClient((req) async {
            envios++;
            expect(
              req.url.path,
              ingresso
                  ? '/reservas-ingressos/12/mercado-pago'
                  : '/pagamentos/pagar-mercado-pago',
            );
            final dados = jsonDecode(req.body) as Map<String, dynamic>;
            expect(dados['device_id'], 'sessao-teste');
            expect(dados['usar_cartao_global'] == true, global);
            expect(dados['usar_cartao_salvo'] == true, !global);
            expect(dados['card_token'], 'token-simulado');
            return http.Response('{"status":"REJECTED"}', 200);
          });
          await http.runWithClient(() async {
            if (ingresso) {
              await api.criarCheckoutReservaMercadoPago(
                reservaId: 12,
                clienteId: 10,
                metodo: 'CREDIT_CARD',
                cardToken: 'token-simulado',
                deviceId: 'sessao-teste',
                usarCartaoGlobal: global,
                usarCartaoSalvo: !global,
              );
            } else {
              await api.pagarMercadoPago(
                clienteId: 10,
                organizacaoId: 1,
                lojaId: 5,
                metodo: 'CREDIT_CARD',
                percentualTaxaIngresso: 0,
                percentualTaxaProduto: 2,
                cardToken: 'token-simulado',
                deviceId: 'sessao-teste',
                usarCartaoGlobal: global,
                usarCartaoSalvo: !global,
              );
            }
          }, () => client);
          expect(envios, 1);
        },
      );
    }
  }
}
