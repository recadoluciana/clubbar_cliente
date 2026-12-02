import 'dart:convert';

import 'package:clubbar_cliente/screens/carteira/carteira_fichas_loja_screen.dart';
import 'package:clubbar_cliente/screens/carteira/carteira_ingressos_screen.dart';
import 'package:clubbar_cliente/screens/carteira/carteira_loja_screen.dart';
import 'package:clubbar_cliente/screens/carteira/carteira_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('seleciona loja e distingue fichas de produto e ingresso', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(MainNavigationController.limparTelasInternas);
    SharedPreferences.setMockInitialValues({'cliente_id': 1, 'nmcliente': 'Ana'});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final itens = [
      {'loja_id': 1, 'nmloja': 'Loja A', 'itvenda_id': 10, 'produto_id': 3,
        'idtipoproduto': 'P', 'nmproduto': 'Água', 'qtitvenda': 1, 'qrtokenitvenda': 'produto'},
      {'loja_id': 1, 'nmloja': 'Loja A', 'itvenda_id': 11, 'evento_id': 7,
        'idtipoproduto': 'I', 'nmevento': 'Festival', 'nmparticipante': 'Ana',
        'qtitvenda': 1, 'qrtokenitvenda': 'ingresso'},
      {'loja_id': 2, 'nmloja': 'Loja B', 'itvenda_id': 12, 'produto_id': 4,
        'idtipoproduto': 'P', 'nmproduto': 'Suco', 'qtitvenda': 1},
    ];
    final client = MockClient((request) async => http.Response(
      jsonEncode(request.url.path.endsWith('/pendentes') ? itens : []), 200,
      headers: {'content-type': 'application/json'}));
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: CarteiraScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Loja A'), findsOneWidget);
      expect(find.text('Loja B'), findsOneWidget);
      expect(find.text('Produtos: 1 · Ingressos: 1'), findsOneWidget);
      expect(find.text('Produtos: 1 · Ingressos: 0'), findsOneWidget);
      await tester.tap(find.text('Loja A'));
      final tela = MainNavigationController.telaInterna.value as CarteiraFichasLojaScreen;
      await tester.pumpWidget(MaterialApp(home: tela));
      await tester.pumpAndSettle();
      expect(find.text('PRODUTO'), findsOneWidget);
      expect(find.text('INGRESSO'), findsOneWidget);
      expect(find.text('Água'), findsOneWidget);
      expect(find.text('Festival'), findsOneWidget);
      expect(find.text('Suco'), findsNothing);
      final grid = tester.widget<GridView>(find.byType(GridView));
      expect((grid.gridDelegate as SliverGridDelegateWithMaxCrossAxisExtent).childAspectRatio, lessThan(1));
      await tester.tap(find.text('Água'));
      expect(MainNavigationController.telaInterna.value, isA<CarteiraLojaScreen>());
      MainNavigationController.fecharTelaInterna();
      await tester.tap(find.text('Festival'));
      final ingresso = MainNavigationController.telaInterna.value as CarteiraIngressosScreen;
      expect(ingresso.abrirIngressoDiretamente, isTrue);
      expect(ingresso.itens.single['itvenda_id'], 11);
      await tester.pumpWidget(MaterialApp(home: ingresso));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ingresso-11')), findsOneWidget);
      expect(find.text('Exibir QR Code'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
