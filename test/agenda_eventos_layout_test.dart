import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/agenda/agenda_eventos_screen.dart';
import 'package:clubbar_cliente/screens/login/login_screen.dart';
import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/screens/perfil/perfil_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/widgets/clubbar_app_bar.dart';
import 'package:clubbar_cliente/widgets/clubbar_navigation_bar.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final (largura, logado) in [(320.0, false), (390.0, true)]) {
    testWidgets('agenda mantém a sessão e atualiza ao puxar em $largura', (
      tester,
    ) async {
      await initializeDateFormatting('pt_BR');
      SharedPreferences.setMockInitialValues({
        if (logado) 'cliente_id': 1,
        if (logado) 'nmcliente': 'Mariana Compradora',
      });
      FlutterSecureStorage.setMockInitialValues({
        if (logado) 'access_token': 'token',
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(largura, 740);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      MainNavigationController.irParaHome();
      addTearDown(MainNavigationController.irParaHome);

      var consultas = 0;
      final cliente = MockClient((request) async {
        final resposta = switch (request.url.path) {
          '/eventos/lojas/5/proximos' => [
            if (++consultas > 1)
              {
                'evento_id': 10,
                'nmtituloevento': 'Show de domingo',
                'dtinicioevento': '2099-12-13T20:00:00',
              },
          ],
          '/clientes/me' => {'nmcliente': 'Mariana Compradora'},
          '/carrinho/itens' => {'itens': []},
          '/entregas/pendentes' => [],
          _ => <String, dynamic>{},
        };
        return http.Response(
          jsonEncode(resposta),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      await http.runWithClient(() async {
        MainNavigationController.abrirTela(
          AgendaEventosScreen(
            loja: Loja.fromJson({
              'loja_id': 5,
              'organizacao_id': 1,
              'nmloja': 'Oh! Madalena',
            }),
          ),
        );
        await tester.pumpWidget(
          const MaterialApp(home: MainNavigationScreen()),
        );
        await tester.pumpAndSettle();

        final topo = find.byType(ClubbarAppBar);
        final loja = find.descendant(
          of: topo,
          matching: find.text('Oh! Madalena'),
        );
        final sessao = find.descendant(
          of: topo,
          matching: find.text(logado ? 'Mariana' : 'Login'),
        );
        final iconePerfil = find.descendant(
          of: topo,
          matching: find.byIcon(Icons.person_rounded),
        );
        final titulo = find.text('Agenda de eventos');
        final busca = find.byType(TextField);

        expect(tester.getTopLeft(loja).dx, lessThan(75));
        expect(tester.getTopRight(sessao).dx, greaterThan(largura - 24));
        expect(tester.widget<Icon>(iconePerfil).color, Colors.amber);
        expect(find.byIcon(Icons.refresh_rounded), findsNothing);
        expect(find.byIcon(Icons.confirmation_number_rounded), findsNothing);
        expect(tester.getCenter(titulo).dx, closeTo(largura / 2, 1));
        expect(tester.widget<Text>(titulo).style?.color, Colors.blue.shade700);
        expect(
          tester.getTopLeft(titulo).dy,
          greaterThan(tester.getBottomLeft(topo).dy),
        );
        expect(
          tester.getBottomLeft(titulo).dy,
          lessThan(tester.getTopLeft(busca).dy),
        );
        expect(find.byType(ClubbarNavigationBar), findsOneWidget);

        expect(find.text('Nenhum evento encontrado'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, 280));
        await tester.pumpAndSettle();
        expect(consultas, 2);
        expect(find.text('Show de domingo'), findsOneWidget);

        await tester.tap(sessao);
        await tester.pumpAndSettle();
        if (logado) {
          expect(find.byType(PerfilScreen), findsOneWidget);
          await tester.tap(find.byIcon(Icons.arrow_back));
          await tester.pumpAndSettle();
          expect(find.byType(AgendaEventosScreen), findsOneWidget);
        } else {
          expect(find.byType(LoginScreen), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => cliente);
    });
  }
}
