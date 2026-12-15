import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/pagamento_sucesso_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final (ingresso, cortesia) in [
    (true, true),
    (false, true),
    (true, false),
    (false, false),
  ]) {
    testWidgets(
      'sucesso sem barra e carteira acessível: ingresso=$ingresso cortesia=$cortesia',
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
          PagamentoSucessoScreen(
            oferecerCardapio: ingresso,
            resgateCortesia: cortesia,
          ),
        );
        await tester.pumpWidget(
          const MaterialApp(home: MainNavigationScreen()),
        );
        await tester.pump();
        expect(find.text('Ver minha compra'), findsNWidgets(2));
        expect(find.text('Home'), findsNothing);
        expect(find.text('Carteira'), findsNothing);
        expect(find.text('Cora responde'), findsNothing);
        await tester.tap(find.text('Ver item comprado na sua carteira'));
        await tester.pump();
        expect(MainNavigationController.abaIndex.value, 2);
        expect(MainNavigationController.ocultarBarra.value, isFalse);
        expect(find.text('Carteira'), findsWidgets);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
