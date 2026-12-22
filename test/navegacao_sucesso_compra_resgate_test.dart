import 'dart:convert';

import 'package:clubbar_cliente/screens/carteira/carteira_fichas_loja_screen.dart';
import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/pagamento_sucesso_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'confirmação abre diretamente as fichas do estabelecimento da compra',
    (tester) async {
      SharedPreferences.setMockInitialValues({'cliente_id': 2});
      const storage = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        storage,
        (_) async => 'token',
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          storage,
          null,
        );
        MainNavigationController.irParaHome();
      });

      final consultas = <String?>[];
      final httpClient = MockClient((request) async {
        Object resposta = <String, dynamic>{};
        if (request.url.path == '/entregas/pendentes') {
          resposta = [];
          final lojaId = request.url.queryParameters['loja_id'];
          consultas.add(lojaId);
          if (lojaId == '8') {
            resposta = [
              {
                'loja_id': 8,
                'nmloja': 'Copo a Copo',
                'itvenda_id': 21,
                'idtipoproduto': 'P',
                'nmproduto': 'Água mineral resgatada',
                'qtitvenda': 1,
              },
              {
                'loja_id': 8,
                'nmloja': 'Copo a Copo',
                'itvenda_id': 22,
                'idtipoproduto': 'I',
                'nmevento': 'Show comprado',
                'qtitvenda': 1,
              },
            ];
          }
        }
        return http.Response(
          jsonEncode(resposta),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      MainNavigationController.irParaHome();
      MainNavigationController.abrirTela(
        const PagamentoSucessoScreen(lojaIdCarteira: 8),
      );
      await http.runWithClient(() async {
        await tester.pumpWidget(
          const MaterialApp(home: MainNavigationScreen()),
        );
        await tester.pump();
        await tester.tap(find.text('Ver carteira'));
        await tester.pumpAndSettle();

        expect(consultas, isNotEmpty);
        expect(consultas, everyElement('8'));
        expect(find.byType(CarteiraFichasLojaScreen), findsOneWidget);
        expect(find.text('Água mineral resgatada'), findsOneWidget);
        expect(find.text('Show comprado'), findsOneWidget);

        final carteira = tester.widget<CarteiraFichasLojaScreen>(
          find.byType(CarteiraFichasLojaScreen),
        );
        expect(carteira.nomeLoja, 'Copo a Copo');
        carteira.onVoltar();
        expect(MainNavigationController.abaIndex.value, 2);
        expect(MainNavigationController.telaInterna.value, isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => httpClient);
    },
  );

  for (final (ingresso, cortesia) in [
    (true, true),
    (false, true),
    (true, false),
    (false, false),
  ]) {
    testWidgets(
      'sucesso mantém barra e carteira acessível: ingresso=$ingresso cortesia=$cortesia',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        const storage = MethodChannel(
          'plugins.it_nomads.com/flutter_secure_storage',
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          storage,
          (_) async => null,
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            storage,
            null,
          );
          MainNavigationController.ocultarBarra.value = false;
          MainNavigationController.irParaHome();
        });
        MainNavigationController.irParaHome();
        MainNavigationController.ocultarBarra.value = true;
        MainNavigationController.abrirTela(
          PagamentoSucessoScreen(ingresso: ingresso, resgateCortesia: cortesia),
        );
        await tester.pumpWidget(
          const MaterialApp(home: MainNavigationScreen()),
        );
        await tester.pump();
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Carteira'), findsOneWidget);
        expect(find.text('Cora responde'), findsOneWidget);
        await tester.tap(find.text('Ver carteira'));
        await tester.pump();
        expect(MainNavigationController.abaIndex.value, 2);
        expect(MainNavigationController.ocultarBarra.value, isFalse);
        expect(find.text('Carteira'), findsWidgets);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
