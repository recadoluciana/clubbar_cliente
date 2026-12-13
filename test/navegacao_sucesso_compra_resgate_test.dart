import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/pagamento_sucesso_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('abre confirmação na navegação principal após pagamento', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, (_) async => null);
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, null);
      MainNavigationController.irParaHome();
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => PagamentoSucessoScreen.abrir(
          context, tela: const PagamentoSucessoScreen(),
        ),
        child: const Text('Concluir'),
      ),
    ))));
    await tester.tap(find.text('Concluir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Compra realizada com sucesso!'), findsOneWidget);
    expect(find.text('Carteira'), findsOneWidget);
    expect(find.text('Concluir'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final cortesia in [false, true]) {
    testWidgets('barra na confirmação de ${cortesia ? 'resgate' : 'compra'}',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(storage, (_) async => null);
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, null);
        MainNavigationController.ocultarBarra.value = false;
        MainNavigationController.irParaHome();
      });
      MainNavigationController.irParaHome();
      MainNavigationController.ocultarBarra.value = true;
      MainNavigationController.abrirTela(PagamentoSucessoScreen(resgateCortesia: cortesia));

      await tester.pumpWidget(const MaterialApp(home: MainNavigationScreen()));
      await tester.pump();
      expect(find.text(cortesia ? 'Resgate realizado com sucesso!' : 'Compra realizada com sucesso!'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Carteira'), findsOneWidget);
      expect(find.text('Cora responde'), findsOneWidget);

      await tester.tap(find.text('Home'));
      await tester.pump();
      expect(MainNavigationController.telaInterna.value, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
