import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/detalhe_evento/participantes_reserva_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('teclado deixa os dados do participante visíveis e restaura o rodapé', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    SharedPreferences.setMockInitialValues({'cliente_id': 1});
    final client = MockClient((request) async => http.Response('{}', 200));
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: ParticipantesReservaScreen(
        loja: Loja.fromJson({'loja_id': 5, 'organizacao_id': 1, 'nmloja': 'Casa'}),
        nomeEvento: 'Festival', dataHoraEvento: '13/12/2026 13:00',
        nomeLote: 'Lote', nomeSetor: 'Setor', modalidade: 'Inteira',
        reserva: {
          'reserva_ingresso_id': 30, 'compra_evento_id': 20, 'cliente_id': 1,
          'segundos_restantes': 600, 'quantidade': 1, 'valor_total': 33,
          'itens': [{'reserva_ingresso_id': 30, 'quantidade': 1, 'valor_total': 33}],
        },
        onRemoverIngresso: (_) async {},
      )));
      await tester.pump();
      expect(find.text('Continuar para pagamento'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Pessoa Teste');
      tester.view.viewInsets = const FakeViewPadding(bottom: 350);
      await tester.pumpAndSettle();
      expect(find.text('Continuar para pagamento'), findsNothing);
      expect(find.text('Adicionar mais ingressos'), findsNothing);
      expect(find.text('Festival'), findsNothing);
      final cpf = find.widgetWithText(TextField, 'CPF');
      await tester.tap(cpf);
      await tester.pumpAndSettle();
      expect(tester.getRect(cpf).bottom, lessThanOrEqualTo(844 - 350));
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(find.text('Continuar para pagamento'), findsOneWidget);
      expect(find.text('Pessoa Teste'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
  testWidgets('excluir um ingresso preserva os dados do outro', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'cliente_id': 1});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => 'token');
    final removidos = <int>[];
    final client = MockClient((request) async => http.Response(jsonEncode({'ok': true}), 200));
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: ParticipantesReservaScreen(
        loja: Loja.fromJson({'loja_id': 5, 'organizacao_id': 1, 'nmloja': 'Casa'}),
        nomeEvento: 'Festival', dataHoraEvento: '13/12/2026 13:00',
        nomeLote: 'Lote', nomeSetor: 'Setor', modalidade: 'Inteira',
        reserva: {
          'reserva_ingresso_id': 30, 'compra_evento_id': 20, 'cliente_id': 1,
          'segundos_restantes': 900, 'quantidade': 2, 'valor_total': 66,
          'itens': [
            {'reserva_ingresso_id': 30, 'quantidade': 1, 'valor_total': 33, 'nome_modalidade': 'Inteira', 'nome_lote': 'Lote 1', 'nome_setor': 'Pista'},
            {'reserva_ingresso_id': 31, 'quantidade': 1, 'valor_total': 33, 'nome_modalidade': 'Inteira'},
          ],
        },
        onRemoverIngresso: (item) async => removidos.add(item['reserva_ingresso_id'] as int),
      )));
      await tester.pump();
      final setor = find.text('Setor: Pista');
      final modalidade = find.text('Modalidade: Inteira');
      expect(setor, findsOneWidget);
      expect(modalidade, findsNWidgets(2));
      expect(tester.widget<Text>(setor).style?.fontWeight, isNot(FontWeight.bold));
      expect(find.textContaining('Lote:'), findsNothing);
      expect(find.textContaining('Valor:'), findsNothing);
      expect(find.text('Adicionar mais ingressos'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo').at(0), 'Primeira Pessoa');
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo').at(1), 'Segunda Pessoa');
      await tester.tap(find.byTooltip('Excluir ingresso').first);
      await tester.pump();
      expect(removidos, [30]);
      expect(find.text('Segunda Pessoa'), findsOneWidget);
      expect(find.text('Primeira Pessoa'), findsNothing);
      expect(find.byTooltip('Excluir ingresso'), findsOneWidget);
      expect(find.textContaining('33,00'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
  testWidgets('limite de ingressos oculta botão até remover participante', (tester) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 1});
    final client = MockClient((request) async => http.Response('{}', 200));
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: ParticipantesReservaScreen(
        loja: Loja.fromJson({'loja_id': 5, 'organizacao_id': 1, 'nmloja': 'Casa'}),
        nomeEvento: 'Festival', dataHoraEvento: '13/12/2026 13:00',
        nomeLote: 'Lote', nomeSetor: 'Setor', modalidade: 'Inteira',
        reserva: {
          'reserva_ingresso_id': 30, 'compra_evento_id': 20, 'cliente_id': 1,
          'segundos_restantes': 600, 'quantidade': 5, 'valor_total': 165,
          'itens': List.generate(5, (i) => {
            'reserva_ingresso_id': 30 + i, 'quantidade': 1, 'valor_total': 33,
            'nome_modalidade': 'Inteira',
          }),
        },
        onRemoverIngresso: (_) async {},
      )));
      await tester.pump();
      expect(find.text('Adicionar mais ingressos'), findsNothing);
      await tester.tap(find.byTooltip('Excluir ingresso').first);
      await tester.pump();
      expect(find.text('Adicionar mais ingressos'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });

}
