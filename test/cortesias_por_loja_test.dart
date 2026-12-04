import 'dart:convert';

import 'package:clubbar_cliente/screens/pedidos/compras_cortesias_screen.dart';
import 'package:clubbar_cliente/screens/pedidos/meus_pedidos_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('loja com apenas cortesia aparece e mostra somente suas cortesias', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 3, 'nmcliente': 'Cliente'});
    FlutterSecureStorage.setMockInitialValues({'access_token': 'token'});
    MainNavigationController.limparTelasInternas();
    addTearDown(MainNavigationController.limparTelasInternas);
    final compras = [
      {'loja_id': 8, 'nmloja': 'Copo a Copo', 'itens': [
        {'produto_id': 1, 'nmproduto': 'Cortesia da loja', 'idtipoproduto': 'P', 'eh_cortesia': true, 'vrunititvenda': 0}
      ]},
      {'loja_id': 9, 'nmloja': 'Outro local', 'itens': [
        {'produto_id': 2, 'nmproduto': 'Cortesia de outra loja', 'idtipoproduto': 'P', 'eh_cortesia': true, 'vrunititvenda': 0}
      ]},
    ];
    final client = MockClient((request) async {
      final Object body = request.url.path == '/compras'
          ? compras
          : request.url.path == '/clientes/me'
              ? {'nmcliente': 'Cliente'}
              : <String, dynamic>{};
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: MeusPedidosScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Copo a Copo'), findsOneWidget);
      expect(find.text('Outro local'), findsOneWidget);
      await tester.tap(find.text('Copo a Copo'));
      final loja = MainNavigationController.telaInterna.value as MeusPedidosScreen;
      expect(loja.lojaChave, 'id:8');
      await tester.pumpWidget(MaterialApp(home: loja));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cortesias resgatadas'));
      final tela = MainNavigationController.telaInterna.value as CortesiasResgatadasScreen;
      await tester.pumpWidget(MaterialApp(home: tela));
      await tester.pumpAndSettle();
      expect(find.text('Cortesia da loja'), findsOneWidget);
      expect(find.text('Cortesia de outra loja'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
