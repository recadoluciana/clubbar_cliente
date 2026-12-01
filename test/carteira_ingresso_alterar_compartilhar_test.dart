import 'dart:convert';

import 'package:clubbar_cliente/screens/carteira/carteira_ingressos_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('permite compartilhar ingresso atual quando alteração está indisponível', (tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final client = MockClient((_) async => http.Response('{"detail":"Prazo encerrado."}', 409));
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: CarteiraIngressosScreen(
        nomeLoja: 'Loja', logoLoja: '', nomeCliente: 'Cliente', onAtualizar: null, onVoltar: () {},
        itens: [{'itvenda_id': 1, 'nmevento': 'Evento', 'qtitvenda': 1}],
      )));
      await tester.pump();
      await tester.tap(find.text('Ver ingressos'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Alterar participante'));
      await tester.pumpAndSettle();
      expect(find.text('Prazo encerrado.'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Alterar participante')).onPressed, isNull);
      await tester.tap(find.text('Compartilhar ingresso atual'));
      await tester.pumpAndSettle();
      expect(find.text('QR Code do ingresso não disponível.'), findsOneWidget);
    }, () => client);
  });

  for (final tipo in ['INTEIRA', 'CORTESIA']) {
    testWidgets('$tipo altera participante antes de compartilhar', (tester) async {
      tester.view.physicalSize = const Size(500, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
      Map<String, dynamic>? alteracao;
      final client = MockClient((request) async {
        if (request.method == 'PUT') alteracao = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{"ok":true}', 200);
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(home: CarteiraIngressosScreen(
          nomeLoja: 'Loja', logoLoja: '', nomeCliente: 'Cliente', onAtualizar: null, onVoltar: () {},
          itens: [{'itvenda_id': 1, 'evento_id': 2, 'nmevento': 'Evento', 'tipopreco': tipo,
            'nmparticipante': 'Pessoa Original', 'cpfparticipante': '12345678909', 'qtitvenda': 1}],
        )));
        await tester.pump();
        await tester.tap(find.text('Ver ingressos'));
        await tester.pumpAndSettle();
        expect(find.text('Presentear'), findsNothing);
        await tester.tap(find.byTooltip('Alterar participante'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Nome do novo participante'), 'Pessoa Nova');
        await tester.enterText(find.widgetWithText(TextField, 'CPF do novo participante'), '52998224725');
        await tester.tap(find.text('Compartilhar ingresso após alterar participante'));
        await tester.tap(find.widgetWithText(ElevatedButton, 'Alterar participante'));
        await tester.pumpAndSettle();
        expect(alteracao?['nmparticipante'], 'Pessoa Nova');
        expect(alteracao?['cpfparticipante'], '52998224725');
        expect(find.text('Pessoa Nova'), findsOneWidget);
        // Sem token, o erro confirma que o compartilhamento foi iniciado somente após salvar.
        expect(find.text('QR Code do ingresso não disponível.'), findsOneWidget);
      }, () => client);
    });
  }
}
