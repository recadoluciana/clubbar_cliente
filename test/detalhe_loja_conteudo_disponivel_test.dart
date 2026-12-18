import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/agenda/agenda_eventos_screen.dart';
import 'package:clubbar_cliente/screens/detalhe_loja/detalhe_loja_screen.dart';
import 'package:clubbar_cliente/screens/login/login_screen.dart';
import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/screens/perfil/perfil_screen.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/widgets/clubbar_app_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final logado in [false, true]) {
    testWidgets('topo da loja mostra o nome da sessão ou Login ($logado)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(MainNavigationController.irParaHome);
      SharedPreferences.setMockInitialValues({
        if (logado) 'nmcliente': 'Mariana Silva',
      });
      const canal = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final canais = tester.binding.defaultBinaryMessenger;
      canais.setMockMethodCallHandler(
        canal,
        (_) async => logado ? 'token' : null,
      );
      addTearDown(() => canais.setMockMethodCallHandler(canal, null));

      await http.runWithClient(() async {
        final telaLoja = DetalheLojaScreen(
          loja: Loja.fromJson({
            'loja_id': 8,
            'nmloja': 'Copo a Copo',
            'aberto24x7': true,
          }),
        );
        MainNavigationController.irParaCarteira();
        MainNavigationController.abrirTela(telaLoja);
        await tester.pumpWidget(const MaterialApp(home: MainNavigationScreen()));
        await tester.pumpAndSettle();
        final topo = find.byType(ClubbarAppBar);
        final loja = find.descendant(
          of: topo,
          matching: find.text('Copo a Copo'),
        );
        final sessao = find.descendant(
          of: topo,
          matching: find.text(logado ? 'Mariana' : 'Login'),
        );
        final icone = find.descendant(
          of: topo,
          matching: find.byIcon(Icons.person_rounded),
        );
        expect(tester.widget<Icon>(icone).color, Colors.amber);
        expect(tester.getTopLeft(loja).dx, lessThan(80));
        expect(tester.getTopLeft(sessao).dx, greaterThan(220));
        expect(
          tester.getTopRight(loja).dx,
          lessThanOrEqualTo(tester.getTopLeft(icone).dx),
        );
        expect(
          tester.getTopRight(icone).dx,
          lessThan(tester.getTopLeft(sessao).dx),
        );

        await tester.tap(sessao);
        await tester.pumpAndSettle();
        if (logado) {
          expect(
            MainNavigationController.telaInterna.value,
            isA<PerfilScreen>(),
          );
          await tester.tap(find.descendant(
            of: find.byType(PerfilScreen),
            matching: find.byIcon(Icons.arrow_back),
          ));
          await tester.pump();
          expect(find.byType(PerfilScreen), findsNothing);
          expect(find.byWidget(telaLoja), findsOneWidget);
          expect(MainNavigationController.abaIndex.value, 2);

          await tester.pumpAndSettle();
          await tester.tap(sessao);
          await tester.pumpAndSettle();
          expect(find.byType(PerfilScreen), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pump();
          expect(find.byType(PerfilScreen), findsNothing);
          expect(find.byWidget(telaLoja), findsOneWidget);
          expect(MainNavigationController.abaIndex.value, 2);
        } else {
          expect(find.byType(LoginScreen), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => MockClient((_) async => http.Response('[]', 200)));
    });
  }

  for (final disponivel in [false, true]) {
    testWidgets('consulta rápida de cardápio: $disponivel', (tester) async {
      SharedPreferences.setMockInitialValues({});
      var consultouDisponibilidade = false;
      final client = MockClient((request) async {
        Object result = [];
        if (request.url.path.endsWith('/cardapio-publicado')) {
          consultouDisponibilidade =
              request.url.queryParameters['somente_disponibilidade'] == 'true';
          result = {'disponivel': disponivel};
        } else if (request.url.path.endsWith('/dados_loja/8')) {
          result = {'loja_id': 8, 'emailcontato': 'teste@example.com', 'nrtelloja': '11999999999'};
        }
        return http.Response(jsonEncode(result), 200,
            headers: {'content-type': 'application/json'});
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(home: DetalheLojaScreen(
          loja: Loja.fromJson({'loja_id': 8, 'nmloja': 'Loja'}),
        )));
        await tester.pumpAndSettle();
        expect(consultouDisponibilidade, isTrue);
        expect(find.text('Cardápio'), disponivel ? findsOneWidget : findsNothing);
        await tester.ensureVisible(find.text('Precisa de ajuda? Fale com o estabelecimento.'));
        expect(find.text('E-mail'), findsOneWidget);
        expect(find.text('WhatsApp'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }
  for (final aberto24h in [true, false]) {
    testWidgets('mostra horário adequado para loja 24 horas: $aberto24h', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final client = MockClient((request) async => http.Response(
        jsonEncode(request.url.path.endsWith('/horarios')
            ? [{'diasemana': 1, 'horaabertura': '10:00', 'horafechamento': '18:00'}]
            : []),
        200, headers: {'content-type': 'application/json'},
      ));
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(home: DetalheLojaScreen(
          loja: Loja.fromJson({'loja_id': 8, 'nmloja': 'Loja', 'aberto24x7': aberto24h}),
        )));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Ver horários de atendimento'), findsNothing);
        if (aberto24h) {
          expect(find.text('Aberto 24 horas, todos os dias da semana'), findsOneWidget);
          expect(find.text('Horário de funcionamento'), findsNothing);
        } else {
          await tester.tap(find.text('Horário de funcionamento'));
          await tester.pumpAndSettle();
          expect(find.text('Horários de Loja'), findsOneWidget);
          expect(find.text('Segunda-feira'), findsOneWidget);
          expect(find.textContaining('10:00'), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }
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
