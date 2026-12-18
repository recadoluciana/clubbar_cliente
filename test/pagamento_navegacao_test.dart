import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/atendimento_cora/atendimento_cora_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/escolha_pagamento_screen.dart';
import 'package:clubbar_cliente/screens/perfil/perfil_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/widgets/clubbar_app_bar.dart';
import 'package:clubbar_cliente/widgets/clubbar_navigation_bar.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final destino in ['Home', 'Carteira', 'Cora responde']) {
    testWidgets('pagamento de produtos abre $destino pela barra', (
      tester,
    ) async {
      await _comPagamentoAberto(tester, () async {
        final barra = find.byType(ClubbarNavigationBar);
        await tester.tap(
          find.descendant(of: barra, matching: find.text(destino)),
        );
        await tester.pumpAndSettle();

        expect(find.byType(EscolhaPagamentoScreen), findsNothing);
        expect(find.text('Área principal'), findsOneWidget);
        expect(
          MainNavigationController.abaIndex.value,
          destino == 'Carteira' ? 2 : 0,
        );
        if (destino == 'Cora responde') {
          expect(
            MainNavigationController.telaInterna.value,
            isA<AtendimentoCoraScreen>(),
          );
        } else {
          expect(MainNavigationController.telaInterna.value, isNull);
        }
      });
    });
  }

  testWidgets('nome no topo abre o perfil e permite voltar ao pagamento', (
    tester,
  ) async {
    await _comPagamentoAberto(tester, () async {
      final nome = find.descendant(
        of: find.byType(ClubbarAppBar),
        matching: find.text('Mariana'),
      );
      expect(nome.hitTestable(), findsOneWidget);
      await tester.tap(nome);
      await tester.pumpAndSettle();
      final perfil = find.byType(PerfilScreen);
      expect(perfil, findsOneWidget);
      await tester.tap(
        find.descendant(of: perfil, matching: find.byIcon(Icons.arrow_back)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(EscolhaPagamentoScreen), findsOneWidget);
      expect(nome.hitTestable(), findsOneWidget);
    });
  });
}

Future<void> _comPagamentoAberto(
  WidgetTester tester,
  Future<void> Function() verificar,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 568);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  MainNavigationController.irParaHome();
  addTearDown(MainNavigationController.irParaHome);
  SharedPreferences.setMockInitialValues({
    'cliente_id': 1,
    'nmcliente': 'Mariana Compradora',
  });
  const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final canais = tester.binding.defaultBinaryMessenger;
  canais.setMockMethodCallHandler(canal, (_) async => 'token-teste');
  addTearDown(() => canais.setMockMethodCallHandler(canal, null));

  final cliente = MockClient((request) async {
    final dados = switch (request.url.path) {
      '/clientes/me' => {'nmcliente': 'Mariana Compradora'},
      final caminho when caminho.endsWith('/provedor') => {
        'provedor_pagamento': 'MERCADO_PAGO',
      },
      _ => <String, dynamic>{},
    };
    return http.Response(jsonEncode(dados), 200);
  });
  await http.runWithClient(() async {
    final navegador = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navegador,
        home: const Scaffold(body: Text('Área principal')),
      ),
    );
    navegador.currentState!.push(
      MaterialPageRoute(
        builder: (_) {
          return EscolhaPagamentoScreen(
            loja: Loja.fromJson({
              'loja_id': 1,
              'organizacao_id': 1,
              'nmloja': 'Copo a Copo',
            }),
            totalProdutos: 6,
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    final topbar = find.byType(ClubbarAppBar);
    expect(
      find.descendant(of: topbar, matching: find.text('Pagamento')),
      findsNothing,
    );
    final loja = find.descendant(
      of: topbar,
      matching: find.text('Copo a Copo'),
    );
    final clienteLogado = find.descendant(
      of: topbar,
      matching: find.text('Mariana'),
    );
    expect(loja.hitTestable(), findsOneWidget);
    expect(clienteLogado.hitTestable(), findsOneWidget);
    expect(
      tester.renderObject<RenderParagraph>(clienteLogado).didExceedMaxLines,
      isFalse,
    );
    expect(tester.getTopLeft(loja).dx, lessThan(80));
    expect(
      tester.getTopRight(loja).dx,
      lessThanOrEqualTo(tester.getTopLeft(clienteLogado).dx),
    );
    expect(find.text('Pix'), findsOneWidget);
    expect(find.text('Cartão de crédito'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await verificar();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  }, () => cliente);
}
