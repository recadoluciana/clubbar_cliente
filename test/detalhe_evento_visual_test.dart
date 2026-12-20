import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/detalhe_evento/detalhe_evento_screen.dart';
import 'package:clubbar_cliente/screens/login/login_screen.dart';
import 'package:clubbar_cliente/screens/perfil/perfil_screen.dart';
import 'package:clubbar_cliente/widgets/clubbar_app_bar.dart';
import 'package:clubbar_cliente/widgets/clubbar_page_header.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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
      final logado = largura == 375.0;
      SharedPreferences.setMockInitialValues({
        if (logado) 'cliente_id': 1,
        if (logado) 'nmcliente': 'Mariana Compradora',
      });
      FlutterSecureStorage.setMockInitialValues({
        if (logado) 'access_token': 'token',
      });
      tester.view.physicalSize = Size(largura, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var consultasEvento = 0;
      var nomeDoPerfil = 'Mariana Compradora';
      final client = MockClient((request) async {
        final Object resposta;
        if (request.url.path == '/eventos/10') {
          consultasEvento++;
          resposta = {
            'evento_id': 10,
            'nmtituloevento': 'Festival',
            'nmloja': 'Casa',
            'dtinicioevento': '2099-12-13T13:00:00',
            'statusevento': 'ATIVO',
            'email_evento': 'organizador@example.com',
            'whatsapp_evento': '11999999999',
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
        } else if (request.url.path == '/auth/login') {
          resposta = {
            'access_token': 'token',
            'cliente_id': 1,
            'nmcliente': 'Mariana Compradora',
          };
        } else if (request.url.path == '/clientes/me') {
          if (request.method == 'PUT') {
            nomeDoPerfil = jsonDecode(request.body)['nmcliente'] as String;
          }
          resposta = {
            'nmcliente': nomeDoPerfil,
            'emailcliente': 'cliente@example.com',
          };
        } else if (request.url.path == '/compras') {
          resposta = [
            {
              'venda_id': 1,
              'loja_id': 5,
              'nmloja': 'Loja de teste',
              'sitvenda': 'PAGA',
              'itens': [
                {
                  'idtipoproduto': 'P',
                  'nmproduto': 'Produto de teste',
                  'vrunititvenda': 10,
                  'qtitvenda': 1,
                },
              ],
            },
          ];
        } else if (request.url.path == '/clientes/me/preferencias-notificacao' ||
            request.url.path == '/health' ||
            request.url.path.startsWith('/cashback/')) {
          resposta = <String, dynamic>{};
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
        final topbar = find.byType(ClubbarAppBar);
        final titulo = find.descendant(
          of: topbar,
          matching: find.text('Detalhes do evento'),
        );
        final sessao = find.descendant(
          of: topbar,
          matching: find.text(logado ? 'Mariana' : 'Login'),
        );
        final iconePerfil = find.descendant(
          of: topbar,
          matching: find.byIcon(Icons.person_rounded),
        );
        expect(sessao.hitTestable(), findsOneWidget);
        expect(tester.getTopLeft(titulo).dx, lessThan(tester.getTopLeft(sessao).dx));
        expect(tester.getTopRight(sessao).dx, greaterThan(largura - 24));
        expect(tester.widget<Icon>(iconePerfil).color, Colors.amber);
        expect(
          find.descendant(
            of: topbar,
            matching: find.byIcon(Icons.confirmation_number_rounded),
          ),
          findsNothing,
        );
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

        final classificacao = find.text('Classificação etária: Livre');
        final politica = find.widgetWithText(TextButton, 'Política de compra');
        final contato = find.text('Fale com o organizador');
        final email = find.widgetWithText(TextButton, 'E-mail');
        final whatsapp = find.widgetWithText(TextButton, 'WhatsApp');
        expect(
          tester.getTopLeft(politica).dy - tester.getBottomLeft(classificacao).dy,
          greaterThanOrEqualTo(32),
        );
        expect(
          tester.getTopLeft(contato).dy - tester.getBottomLeft(politica).dy,
          greaterThanOrEqualTo(32),
        );
        expect(
          tester.getTopLeft(email).dy - tester.getBottomLeft(contato).dy,
          greaterThanOrEqualTo(16),
        );
        expect(tester.getTopLeft(whatsapp).dy, tester.getTopLeft(email).dy);

        await tester.tap(sessao);
        await tester.pumpAndSettle();
        if (logado) {
          expect(find.byType(PerfilScreen), findsOneWidget);
          Future<void> voltar() async {
            await tester.tap(find.byIcon(Icons.arrow_back));
            await tester.pumpAndSettle();
          }

          for (final (opcao, titulo) in [
            ('Dados pessoais', 'Dados pessoais'),
            ('Alterar senha', 'Alterar senha'),
            ('Notificações', 'Notificações/e-mails'),
            ('Minhas compras e cortesias', 'Minhas compras'),
            ('Cashback', 'Cashback'),
            ('Sobre o aplicativo', 'Sobre o aplicativo'),
          ]) {
            await tester.tap(find.text(opcao));
            await tester.pumpAndSettle();
            expect(tester.widget<ClubbarAppBar>(topbar).titulo, titulo);
            await voltar();
            expect(find.byType(PerfilScreen), findsOneWidget);
          }

          await tester.tap(find.text('Dados pessoais'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Nome completo'),
            'Mariana Teste',
          );
          final salvar = find.text('Salvar alterações');
          await tester.scrollUntilVisible(
            salvar.hitTestable(),
            220,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.tap(salvar);
          await tester.pumpAndSettle();
          expect(find.byType(PerfilScreen), findsOneWidget);
          expect(find.text('Mariana Teste'), findsOneWidget);

          await tester.tap(find.text('Notificações'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Salvar preferências'));
          await tester.pumpAndSettle();
          expect(find.byType(PerfilScreen), findsOneWidget);

          await tester.tap(find.text('Minhas compras e cortesias'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Loja de teste'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Produtos comprados'));
          await tester.pumpAndSettle();
          expect(
            tester.widget<ClubbarAppBar>(topbar).titulo,
            'Minhas compras - Produtos',
          );
          await voltar();
          expect(find.text('Produtos comprados'), findsOneWidget);
          await voltar();
          expect(find.text('Loja de teste'), findsOneWidget);
          await voltar();
          expect(find.byType(PerfilScreen), findsOneWidget);
          await tester.tap(find.byIcon(Icons.arrow_back));
        } else {
          expect(find.byType(LoginScreen), findsOneWidget);
          await tester.tap(find.byIcon(Icons.arrow_back));
          await tester.pumpAndSettle();
          expect(sessao.hitTestable(), findsOneWidget);

          await tester.tap(sessao);
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField).at(0), 'cliente@example.com');
          await tester.enterText(find.byType(TextField).at(1), 'senha123');
          await tester.ensureVisible(find.text('Entrar'));
          await tester.tap(find.text('Entrar'));
        }
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsNothing);
        expect(find.byType(PerfilScreen), findsNothing);
        expect(find.text('Festival'), findsOneWidget);
        expect(find.descendant(of: topbar, matching: find.text('Mariana')), findsOneWidget);
        expect(consultasEvento, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }
}
