import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/detalhe_loja/detalhe_loja_screen.dart';
import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final voltarSistema in [false, true]) {
    testWidgets('voltar da loja abre Home (sistema: $voltarSistema)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => null);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
      addTearDown(MainNavigationController.irParaHome);
      final client = MockClient((_) async => http.Response('[]', 200));
      await http.runWithClient(() async {
        MainNavigationController.irParaHome();
        MainNavigationController.abaIndex.value = 2;
        MainNavigationController.abrirTela(const Text('Tela anterior'));
        MainNavigationController.abrirTela(DetalheLojaScreen(loja: Loja.fromJson({
          'loja_id': 1, 'organizacao_id': 1, 'nmloja': 'Loja teste',
        })));
        await tester.pumpWidget(const MaterialApp(home: MainNavigationScreen()));
        await tester.pump();
        if (voltarSistema) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(find.byIcon(Icons.arrow_back));
        }
        await tester.pump();
        expect(MainNavigationController.abaIndex.value, 0);
        expect(MainNavigationController.telaInterna.value, isNull);
        MainNavigationController.fecharTelaInterna();
        expect(MainNavigationController.telaInterna.value, isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }
}
