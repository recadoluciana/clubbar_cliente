import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/escolha_pagamento_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/mercado_pago_primeiro_cartao_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final provedor in ['MERCADO_PAGO', 'ASAAS']) {
    for (final pix in [true, false]) {
      testWidgets('CPF ausente: $provedor, ${pix ? 'Pix' : 'cartão'}', (tester) async {
        tester.view.physicalSize = const Size(500, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({'cliente_id': 2});
        const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, (_) async => 'token');
        addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, null));
        var iniciouPagamento = false;
        var perfil = <String, dynamic>{
          'nmcliente': 'Cliente Teste', 'emailcliente': 'teste@example.com',
          'nrcpfcliente': '', 'nrtelcliente': null,
          'endcliente': 'Rua Teste', 'nrendcliente': '42',
          'bairrocliente': 'Centro', 'cepcliente': '12345678',
          'cidadecliente': 'Cidade', 'ufcliente': 'SP', 'idcidadeibge': 3550308,
        };
        final cliente = MockClient((request) async {
          final path = request.url.path;
          Object resposta = <String, dynamic>{};
          if (path.endsWith('/provedor')) {
            resposta = {'provedor_pagamento': provedor, 'mercado_pago_public_key': 'TEST-chave'};
          } else if (path.endsWith('/clientes/me/cpf')) {
            expect(request.method, 'PUT');
            final dados = jsonDecode(request.body) as Map<String, dynamic>;
            expect(dados, {'nrcpfcliente': '52998224725'});
            perfil = {...perfil, ...dados};
            resposta = dados;
          } else if (path.endsWith('/clientes/me')) {
            if (request.method == 'PUT') {
              perfil = {...perfil, ...jsonDecode(request.body) as Map<String, dynamic>};
            }
            resposta = perfil;
          } else if (path.endsWith('/cashback/disponivel')) {
            resposta = {'ativo': false, 'saldo_disponivel': 0, 'valor_utilizavel': 0};
          } else if (path.contains('cartoes-globais')) {
            resposta = {'cards': [], 'public_key': 'TEST-chave-central'};
          } else if (path.endsWith('/pagamentos/pagar-asaas')) {
            expect(perfil['nrcpfcliente'], '52998224725');
            iniciouPagamento = true;
            return http.Response('{"detail":"Pagamento Asaas simulado."}', 409);
          } else if (path.contains('pagar-mercado-pago') || path.endsWith('/pagamentos/pix')) {
            expect(perfil['nrcpfcliente'], '52998224725');
            iniciouPagamento = true;
            resposta = {'pagamento_id': 'pix-teste', 'status': 'PENDENTE',
              'pix_copia_cola': 'codigo-teste', 'valor_total': 10};
          }
          return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
        });
        await http.runWithClient(() async {
          await tester.pumpWidget(MaterialApp(home: EscolhaPagamentoScreen(
            loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Loja teste'}),
            totalProdutos: 10,
          )));
          await tester.pumpAndSettle();
          final meioPagamento = find.text(pix ? 'Pix' : 'Cartão de crédito');
          final campoCpf = find.widgetWithText(TextFormField, 'CPF');
          final telefone = find.widgetWithText(TextFormField, 'Telefone com DDD');
          expect(campoCpf, findsNothing);

          await tester.tap(meioPagamento);
          await tester.pumpAndSettle();
          expect(find.byType(EscolhaPagamentoScreen), findsOneWidget);
          expect(find.byType(BottomSheet), findsOneWidget);
          expect(campoCpf, findsOneWidget);
          expect(telefone, pix ? findsNothing : findsOneWidget);
          expect(find.widgetWithText(TextFormField, 'CEP'), findsNothing);
          expect(find.byType(MercadoPagoPrimeiroCartaoScreen), findsNothing);
          expect(iniciouPagamento, isFalse);

          await tester.tap(find.text('Agora não'));
          await tester.pumpAndSettle();
          expect(campoCpf, findsNothing);
          expect(iniciouPagamento, isFalse);
          await tester.tap(meioPagamento);
          await tester.pumpAndSettle();

          final salvar = find.text('Salvar e continuar');
          await tester.enterText(campoCpf, '123');
          await tester.tap(salvar);
          await tester.pumpAndSettle();
          expect(find.text('Informe um CPF válido'), findsOneWidget);
          expect(perfil['nrcpfcliente'], isEmpty);
          expect(iniciouPagamento, isFalse);

          await tester.enterText(campoCpf, '52998224725');
          if (!pix) {
            expect(find.text('Informe um telefone válido com DDD'), findsOneWidget);
            await tester.enterText(telefone, '11999999999');
          }
          await tester.pump();
          expect(find.text('Informe um CPF válido'), findsNothing);
          expect(perfil['nrcpfcliente'], isEmpty);
          expect(iniciouPagamento, isFalse);
          await tester.tap(salvar);
          await tester.pump();
          if (pix) {
            await tester.pump(const Duration(seconds: 1));
            await tester.pump(const Duration(seconds: 1));
          } else {
            await tester.pumpAndSettle();
          }
          expect(campoCpf, findsNothing);
          expect(perfil['nrcpfcliente'], '52998224725');
          expect(perfil['endcliente'], 'Rua Teste');
          expect(perfil['nrtelcliente'], pix ? null : '11999999999');
          expect(perfil['idcidadeibge'], 3550308);

          if (provedor == 'MERCADO_PAGO' && !pix) {
            final formulario = find.byType(MercadoPagoPrimeiroCartaoScreen);
            expect(formulario, findsOneWidget);
            expect(
              tester.widget<MercadoPagoPrimeiroCartaoScreen>(formulario).documento,
              '52998224725',
            );
            expect(iniciouPagamento, isFalse);
          }
          if (pix) {
            expect(iniciouPagamento, isTrue);
            expect(find.text('Copiar código PIX'), findsOneWidget);
          }
          if (provedor == 'ASAAS' && !pix) expect(iniciouPagamento, isTrue);
          await tester.pumpWidget(const SizedBox.shrink());
        }, () => cliente);
      });
    }
  }
}
