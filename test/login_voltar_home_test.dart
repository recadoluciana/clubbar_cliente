import 'package:clubbar_cliente/screens/login/login_screen.dart';
import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final mostrarVoltar in [false, true]) {
    testWidgets('login permite voltar à Home sem entrar (origem: $mostrarVoltar)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      PackageInfo.setMockInitialValues(appName: 'Clubbar', packageName: 'br.com.clubbar', version: '1', buildNumber: '1', buildSignature: '');
      const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => null);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
      addTearDown(MainNavigationController.irParaHome);
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(home: LoginScreen(mostrarVoltar: mostrarVoltar)));
        await tester.pump();
        expect(find.byIcon(Icons.arrow_back), findsOneWidget);
        await tester.tap(find.byIcon(Icons.arrow_back));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pump();
        expect(find.byType(MainNavigationScreen), findsOneWidget);
        expect(find.byType(LoginScreen), findsNothing);
        expect(MainNavigationController.abaIndex.value, 0);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => MockClient((_) async => http.Response('[]', 200)));
    });
  }
}
