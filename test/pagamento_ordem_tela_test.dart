import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/escolha_pagamento_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('correção no diálogo de entrega atualiza cadastro antes do pedido', (tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'cliente_id': 1});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final perfil = <String, dynamic>{
      'endcliente': 'Rua das Flores', 'nrendcliente': '123', 'complcliente': '',
      'bairrocliente': 'Centro', 'cidadecliente': 'São Paulo', 'ufcliente': 'SP', 'cepcliente': '01001000',
    };
    Map<String, dynamic>? enderecoSalvo;
    Map<String, dynamic>? pedido;
    final cliente = MockClient((request) async {
      if (request.url.path == '/clientes/me/endereco-cobranca') {
        enderecoSalvo = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
        perfil.addAll(enderecoSalvo!);
      }
      if (request.url.path == '/pagamentos/pedido-entrega') {
        pedido = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
      }
      final resposta = request.url.path == '/clientes/me' ? perfil
          : request.url.path.endsWith('/provedor') ? {'provedor_pagamento': 'MERCADO_PAGO'}
          : request.url.path.endsWith('/qtde_itens_geral') ? {'qt_total': 0} : <String, dynamic>{};
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: EscolhaPagamentoScreen(
        loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste', 'permiteentrega': true}),
        totalProdutos: 20,
      )));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Pagar na entrega'));
      await tester.tap(find.text('Pagar na entrega'));
      await tester.pumpAndSettle();
      final numero = find.widgetWithText(TextFormField, 'Número');
      await tester.ensureVisible(numero);
      await tester.enterText(numero, '456');
      await tester.tap(find.text('Enviar pedido'));
      await tester.pumpAndSettle();
      expect(enderecoSalvo?['nrendcliente'], '456');
      expect(pedido?['numero'], '456');
      expect(tester.takeException(), isNull);
    }, () => cliente);
  });

  testWidgets('editar endereço salva no cadastro e atualiza o checkout', (tester) async {
    tester.view.physicalSize = const Size(400, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'cliente_id': 1});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final perfil = <String, dynamic>{
      'nmcliente': 'Cliente Teste', 'emailcliente': 'cliente@example.com', 'nrcpfcliente': '52998224725',
      'endcliente': 'Rua das Flores', 'nrendcliente': '123', 'complcliente': 'Apto 4',
      'bairrocliente': 'Centro', 'cidadecliente': 'São Paulo', 'ufcliente': 'SP', 'cepcliente': '01001000',
    };
    final cliente = MockClient((request) async {
      if (request.url.path == '/clientes/me' && request.method == 'PUT') {
        perfil.addAll(Map<String, dynamic>.from(jsonDecode(request.body) as Map));
        return http.Response('{}', 200);
      }
      final resposta = request.url.path == '/clientes/me' ? perfil
          : request.url.path.endsWith('/provedor') ? {'provedor_pagamento': 'MERCADO_PAGO'} : <String, dynamic>{};
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: EscolhaPagamentoScreen(
        loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste', 'permiteentrega': true}),
        totalProdutos: 20,
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar endereço cadastrado'));
      await tester.pumpAndSettle();
      final numero = find.widgetWithText(TextFormField, 'Número');
      await tester.ensureVisible(numero);
      await tester.enterText(numero, '456');
      final salvar = find.text('Salvar alterações');
      await tester.ensureVisible(salvar);
      await tester.tap(salvar);
      await tester.pumpAndSettle();
      expect(perfil['nrendcliente'], '456');
      expect(find.text('Rua das Flores, 456 • Apto 4'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => cliente);
  });

  testWidgets('delivery é padrão e mostra endereço cadastrado; retirada é opcional', (tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'cliente_id': 1});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final cliente = MockClient((request) async {
      final resposta = request.url.path == '/clientes/me'
          ? {'endcliente': 'Rua das Flores', 'nrendcliente': '123', 'complcliente': 'Apto 4',
              'bairrocliente': 'Centro', 'cidadecliente': 'São Paulo', 'ufcliente': 'SP', 'cepcliente': '01001000'}
          : request.url.path.endsWith('/provedor') ? {'provedor_pagamento': 'MERCADO_PAGO'}
          : <String, dynamic>{};
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: EscolhaPagamentoScreen(
        loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste', 'permiteentrega': true}),
        totalProdutos: 20,
      )));
      await tester.pumpAndSettle();
      expect(find.text('Endereço de entrega'), findsOneWidget);
      expect(find.text('Rua das Flores, 123 • Apto 4'), findsOneWidget);
      expect(find.text('Bairro: Centro'), findsOneWidget);
      expect(find.text('São Paulo - SP'), findsOneWidget);
      expect(find.text('CEP: 01001000'), findsOneWidget);
      expect(find.text('Editar endereço cadastrado'), findsOneWidget);
      expect(find.text('Pagar na entrega'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Pagar na entrega')).onPressed, isNotNull);
      final opcao = find.widgetWithText(SwitchListTile, 'Retirar no estabelecimento');
      expect(tester.widget<SwitchListTile>(opcao).value, isFalse);
      await tester.tap(opcao);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(opcao).value, isTrue);
      expect(find.text('Endereço de entrega'), findsNothing);
      expect(find.text('Pagar na entrega'), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => cliente);
  });

  testWidgets('oculta cashback quando a loja não utiliza o benefício', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 1});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final cliente = MockClient((request) async {
      final resposta = request.url.path.endsWith('/provedor')
          ? {'provedor_pagamento': 'MERCADO_PAGO'}
          : request.url.path.endsWith('/cashback/disponivel')
          ? {'ativo': false, 'saldo_disponivel': 5, 'valor_utilizavel': 0}
          : <String, dynamic>{};
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: EscolhaPagamentoScreen(
        loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste'}),
        totalProdutos: 8.70,
      )));
      await tester.pumpAndSettle();
      expect(find.text('Usar saldo cashback'), findsNothing);
      expect(find.text('Cashback'), findsNothing);
      expect(find.text('Total a pagar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => cliente);
  });
  for (final provedor in ['MERCADO_PAGO', 'ASAAS']) {
    testWidgets('ordem e provedor corretos para $provedor', (tester) async {
      tester.view.physicalSize = const Size(500, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'cliente_id': 1});
      const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
      final cliente = MockClient((request) async {
        final resposta = request.url.path.endsWith('/provedor')
            ? {'provedor_pagamento': provedor}
            : request.url.path.endsWith('/cashback/disponivel')
            ? {'ativo': true, 'saldo_disponivel': 5, 'valor_utilizavel': 3}
            : <String, dynamic>{};
        return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          home: EscolhaPagamentoScreen(
            loja: Loja.fromJson({'loja_id': 2, 'organizacao_id': 1, 'nmloja': 'Teste', 'emailcontato': 'teste@example.com', 'whatsapp': '11999999999'}),
            totalProdutos: 8.70,
          ),
        ));
        await tester.pumpAndSettle();
        final frase = provedor == 'MERCADO_PAGO'
            ? 'Os pagamentos são processados com segurança pelo Mercado Pago.'
            : 'Os pagamentos são processados com segurança pelo Asaas.';
        final logoMercadoPago = find.byWidgetPredicate((widget) {
          if (widget is! Image) return false;
          final imagem = widget.image;
          return imagem is AssetImage &&
              imagem.assetName == 'assets/images/mercado_pago.png';
        });
        if (provedor == 'MERCADO_PAGO') {
          expect(logoMercadoPago, findsOneWidget);
          expect(tester.getBottomLeft(logoMercadoPago).dy,
              lessThan(tester.getTopLeft(find.text(frase)).dy));
        } else {
          expect(logoMercadoPago, findsNothing);
        }
        final textos = ['Resumo da compra', 'Meios de pagamento', 'Pix', 'Cartão de crédito', frase, 'Política de compra de produto'];
        for (final texto in textos) {
          expect(find.text(texto), findsOneWidget);
        }
        for (var i = 0; i < textos.length - 1; i++) {
          expect(tester.getTopLeft(find.text(textos[i])).dy, lessThan(tester.getTopLeft(find.text(textos[i + 1])).dy));
        }
        expect(find.text('Precisa de ajuda com seu pedido? Fale com o estabelecimento.'), findsNothing);
        expect(find.text('E-mail'), findsNothing);
        expect(find.text('WhatsApp'), findsNothing);
        final cashback = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
        expect(find.text('Usar saldo cashback'), findsOneWidget);
        expect(cashback.value, isFalse);
        expect(cashback.onChanged, isNotNull);
        expect(find.textContaining('Uso nesta compra: R\$ 3,00'), findsOneWidget);
        await tester.tap(find.byType(SwitchListTile));
        await tester.pumpAndSettle();
        expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
        expect(find.text('- R\$ 3,00'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, () => cliente);
    });
  }
}
