import 'dart:convert';
import 'package:clubbar_cliente/screens/pedidos/compras_cortesias_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('mostra cortesias utilizadas e pendentes sem cancelamento', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 5});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final client = MockClient((request) async => http.Response(jsonEncode([
      {'nmloja': 'Casa', 'itens': [
        {'nmproduto': 'Evento', 'idtipoproduto': 'I', 'eh_cortesia': true, 'identregaitvenda': 'SIM'},
        {'nmproduto': 'Bebida', 'idtipoproduto': 'P', 'eh_cortesia': true, 'identregaitvenda': 'NAO'},
        {'nmproduto': 'Compra paga', 'idtipoproduto': 'P', 'eh_cortesia': false},
      ]}
    ]), 200, headers: {'content-type': 'application/json; charset=utf-8'}));
    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: CortesiasResgatadasScreen(lojaChave: 'nome:Casa')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ingresso • Utilizado'), findsOneWidget);
      expect(find.text('Produto • Não entregue'), findsOneWidget);
      expect(find.text('Compra paga'), findsNothing);
      expect(find.textContaining('Cancelar'), findsNothing);
    }, () => client);
  });
}
