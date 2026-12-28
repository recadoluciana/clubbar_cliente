import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/escolha_pagamento_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/mercado_pago_primeiro_cartao_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mercadopago_sdk_flutter/mercadopago_sdk_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Pix de ingresso usa o CPF salvo na cortina de pagamento', (tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'cliente_id': 2});
    const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, null));
    var perfil = <String, dynamic>{'nmcliente': 'Cliente Teste', 'emailcliente': 'teste@example.com', 'nrcpfcliente': ''};
    var gerouPix = false;
    final client = MockClient((request) async {
      final path = request.url.path;
      Object dados = <String, dynamic>{};
      if (path.endsWith('/provedor')) {
        dados = {'provedor_pagamento': 'MERCADO_PAGO', 'mercado_pago_public_key': 'TEST-chave'};
      } else if (path == '/clientes/me/cpf') {
        expect(request.method, 'PUT');
        final cpf = jsonDecode(request.body) as Map<String, dynamic>;
        perfil = {...perfil, ...cpf};
        dados = cpf;
      } else if (path == '/clientes/me') {
        dados = perfil;
      } else if (path.contains('cotacao-mercado-pago')) {
        dados = {'ingressos': 10, 'conveniencia': 0, 'processamento': 0, 'total': 10, 'percentual_conveniencia': 0};
      } else if (path.endsWith('/mercado-pago')) {
        gerouPix = true;
        dados = {'pagamento_id': 'pix-teste', 'status': 'PENDENTE', 'pix_copia_cola': 'codigo-teste', 'valor_total': 10};
      } else if (path.endsWith('/status')) {
        dados = {'status_pagamento': 'PENDENTE', 'status': 'AGUARDANDO_PAGAMENTO'};
      }
      return http.Response(jsonEncode(dados), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: EscolhaPagamentoScreen(
        loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Loja teste'}),
        totalProdutos: 0, totalIngressos: 10, reservaIngressoId: 123,
      )));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, 'CPF'), findsNothing);
      await tester.tap(find.text('Pix'));
      await tester.pumpAndSettle();
      expect(gerouPix, isFalse);
      final campoCpf = find.widgetWithText(TextFormField, 'CPF');
      await tester.enterText(campoCpf, '52998224725');
      expect(perfil['nrcpfcliente'], isEmpty);
      expect(gerouPix, isFalse);
      await tester.tap(find.text('Salvar e continuar'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(perfil['nrcpfcliente'], '52998224725');
      expect(campoCpf, findsNothing);
      expect(gerouPix, isTrue);
      expect(find.text('Copiar código PIX'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
  for (final ingresso in [false, true]) {
    testWidgets('cartão novo sem pergunta para ${ingresso ? 'ingresso' : 'produto'}', (tester) async {
      tester.view.physicalSize = const Size(500, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'cliente_id': 2});
      const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, (_) async => 'token');
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, null);
        MercadoPagoSDK.shared.dispose();
      });
      final client = MockClient((request) async {
        final path = request.url.path;
        Object dados = <String, dynamic>{};
        if (path.endsWith('/provedor')) {
          dados = {'provedor_pagamento': 'MERCADO_PAGO', 'mercado_pago_public_key': 'TEST-chave'};
        } else if (path == '/clientes/me') {
          dados = {
            'nmcliente': 'Cliente Teste',
            'emailcliente': 'teste@example.com',
            'nrcpfcliente': '52998224725',
            'nrtelcliente': '11999990000',
            'endcliente': 'Rua Teste',
            'nrendcliente': '42',
            'bairrocliente': 'Centro',
            'cepcliente': '12345678',
            'cidadecliente': 'São Paulo',
            'ufcliente': 'SP',
          };
        } else if (path.contains('cartoes-globais')) {
          dados = {'cards': [], 'public_key': 'TEST-chave-central'};
        } else if (path.contains('cotacao-mercado-pago')) {
          dados = {'ingressos': 10, 'conveniencia': 0, 'processamento': 0, 'total': 10, 'percentual_conveniencia': 0};
        }
        return http.Response(jsonEncode(dados), 200, headers: {'content-type': 'application/json'});
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(home: EscolhaPagamentoScreen(
          loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Loja teste'}),
          totalProdutos: ingresso ? 0 : 10,
          totalIngressos: ingresso ? 10 : 0,
          reservaIngressoId: ingresso ? 123 : null,
        )));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cartão de crédito'));
        await tester.pumpAndSettle();
        expect(find.text('Salvar cartão'), findsNothing);
        expect(find.textContaining('Para prosseguir com cartão, informe um CPF válido'), findsNothing);
        expect(find.byType(MercadoPagoPrimeiroCartaoScreen), findsOneWidget);
        expect(find.textContaining('O cartão será salvo com segurança'), findsNothing);
        expect(tester.widget<MercadoPagoPrimeiroCartaoScreen>(find.byType(MercadoPagoPrimeiroCartaoScreen)).publicKey, 'TEST-chave-central');
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }
}
