import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/agenda/agenda_eventos_screen.dart';
import 'package:clubbar_cliente/screens/detalhe_loja/detalhe_loja_screen.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final agenda in [false, true]) {
    for (final cardapio in [false, true]) {
      testWidgets(
        'exibe agenda $agenda e cardápio $cardapio conforme conteúdo',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          final client = MockClient((request) async {
            final path = request.url.path;
            Object result = [];
            if (path.endsWith('/proximos')) {
              result = agenda
                  ? [
                      {'evento_id': 1, 'nmtituloevento': 'Evento'},
                    ]
                  : [];
            } else if (path.endsWith('/cardapio-publicado')) {
              result = {
                'categorias': [
                  {
                    'itens': [
                      {'sitproduto': 'INATIVO'},
                      if (cardapio) {'sitproduto': 'ATIVO'},
                    ],
                  },
                ],
              };
            }
            return http.Response(
              jsonEncode(result),
              200,
              headers: {'content-type': 'application/json'},
            );
          });
          await http.runWithClient(() async {
            await tester.pumpWidget(
              MaterialApp(
                home: DetalheLojaScreen(
                  loja: Loja.fromJson({
                    'loja_id': 8,
                    'organizacao_id': 6,
                    'nmloja': 'Loja',
                  }),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text('Agenda'), agenda ? findsOneWidget : findsNothing);
            expect(
              find.text('Cardápio'),
              cardapio ? findsOneWidget : findsNothing,
            );
            if (agenda && cardapio) {
              expect(
                tester.getCenter(find.text('Agenda')).dy,
                tester.getCenter(find.text('Cardápio')).dy,
              );
            }
            if (agenda) {
              await tester.tap(find.text('Agenda'));
              expect(
                MainNavigationController.telaInterna.value,
                isA<AgendaEventosScreen>(),
              );
              MainNavigationController.limparTelasInternas();
            }
            if (cardapio) {
              await tester.tap(find.text('Cardápio'));
              expect(
                MainNavigationController.telaInterna.value,
                isA<ProdutosLojaScreen>(),
              );
              MainNavigationController.limparTelasInternas();
            }
            await tester.pumpWidget(const SizedBox.shrink());
          }, () => client);
        },
      );
    }
  }
}
