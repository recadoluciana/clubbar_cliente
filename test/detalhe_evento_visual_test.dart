import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/detalhe_evento/detalhe_evento_screen.dart';
import 'package:clubbar_cliente/widgets/clubbar_page_header.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final largura in [320.0, 375.0]) {
    testWidgets('detalhes do evento mantêm ações e informações em $largura', (tester) async {
      await initializeDateFormatting('pt_BR');
      SharedPreferences.setMockInitialValues({'cliente_id': 1});
      tester.view.physicalSize = Size(largura, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = MockClient((request) async {
        final Object resposta;
        if (request.url.path == '/eventos/10') {
          resposta = {
            'evento_id': 10,
            'nmtituloevento': 'Festival',
            'nmloja': 'Casa',
            'dtinicioevento': '2099-12-13T13:00:00',
            'statusevento': 'ATIVO',
          };
        } else if (request.url.path == '/eventos/10/lotes') {
          resposta = [
            {
              'lote_id': 1, 'loteglobal_id': 1, 'evento_id': 10,
              'nmlote': 'Lote 1', 'nmsetor': 'Pista', 'qttotallote': 50,
              'precos': [{'lotepreco_id': 1, 'nmpreco': 'Inteira',
                'tipopreco': largura == 375.0 ? 'INTEIRA' : 'CORTESIA',
                'vrpreco': largura == 375.0 ? 10 : 0}],
            },
          ];
        } else {
          resposta = [];
        }
        return http.Response(jsonEncode(resposta), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          home: DetalheEventoScreen(
            eventoId: 10,
            loja: Loja.fromJson({'loja_id': 5, 'organizacao_id': 1, 'nmloja': 'Casa'}),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Festival'), findsOneWidget);
        expect(find.text('APRESENTADO POR'), findsNothing);
        final cabecalho = tester.widget<ClubbarPageHeader>(find.byType(ClubbarPageHeader));
        expect(cabecalho.titulo, 'Casa');
        expect(cabecalho.tamanhoAvatar, 52);
        expect(cabecalho.subtitulo, isEmpty);
        expect(find.byTooltip('Compartilhar'), findsOneWidget);
        final ingresso = find.widgetWithText(FilledButton, 'Comprar ingresso');
        expect(ingresso, largura == 375.0 ? findsOneWidget : findsNothing);
        if (largura == 375.0) {
          expect(tester.widget<FilledButton>(ingresso).onPressed, isNotNull);
        }
        final cardapio = find.widgetWithText(FilledButton, 'Comprar produto');
        expect(cardapio, findsOneWidget);
        expect(find.descendant(of: cardapio, matching: find.text('Ver cardápio')), findsOneWidget);
        expect(tester.widget<FilledButton>(cardapio).onPressed, isNull);
        expect(find.text(largura == 320.0 ? 'Resgatar cortesia' : 'Cortesia indisponível'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }
}
