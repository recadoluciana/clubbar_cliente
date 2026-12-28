import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/atendimento_cora/atendimento_cora_screen.dart';
import 'package:clubbar_cliente/screens/carrinho/carrinho_lojas_screen.dart';
import 'package:clubbar_cliente/screens/carrinho/carrinho_screen.dart';
import 'package:clubbar_cliente/screens/carteira/carteira_screen.dart';
import 'package:clubbar_cliente/screens/carteira/carteira_ingressos_screen.dart';
import 'package:clubbar_cliente/screens/detalhe_evento/detalhe_evento_screen.dart';
import 'package:clubbar_cliente/screens/detalhe_evento/participantes_reserva_screen.dart';
import 'package:clubbar_cliente/screens/detalhe_loja/detalhe_loja_screen.dart';
import 'package:clubbar_cliente/screens/home/home_screen.dart';
import 'package:clubbar_cliente/screens/login/login_screen.dart';
import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/escolha_pagamento_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/mercado_pago_primeiro_cartao_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/pagamento_sucesso_screen.dart';
import 'package:clubbar_cliente/screens/pagamento/pix_pagamento_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/widgets/clubbar_page_header.dart';
import 'package:clubbar_cliente/widgets/clubbar_app_bar.dart';
import 'package:clubbar_cliente/widgets/confetes_celebracao.dart';
import 'package:clubbar_cliente/utils/value_formatters.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await initializeDateFormatting('pt_BR');
    SharedPreferences.setMockInitialValues({'cliente_id': 1});
    PackageInfo.setMockInitialValues(
      appName: 'Clubbar',
      packageName: 'clubbar',
      version: '1.0',
      buildNumber: '1',
      buildSignature: '',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (_) async => 'test-token',
    );
    for (final channel in [
      'com.llfbandit.app_links/messages',
      'com.llfbandit.app_links/events',
    ]) {
      messenger.setMockMethodCallHandler(
        MethodChannel(channel),
        (_) async => null,
      );
    }
    MainNavigationController.irParaHome();
  });

  testWidgets('carteira de ingressos mantém os quatro destinos na barra', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    MainNavigationController.abrirTela(CarteiraIngressosScreen(
      nomeLoja: 'Produtora',
      logoLoja: '',
      nomeCliente: 'Cliente',
      itens: const [],
      onAtualizar: null,
      onVoltar: MainNavigationController.fecharTelaInterna,
    ));
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: MainNavigationScreen()));
      await tester.pumpAndSettle();
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      final barra = find.byWidget(scaffold.bottomNavigationBar!);
      expect(find.descendant(of: barra, matching: find.text('Minha compra')), findsNothing);
      for (final opcao in ['Home', 'Carteira', 'Cora responde']) {
        final atalho = find.descendant(of: barra, matching: find.text(opcao));
        expect(atalho.hitTestable(), findsOneWidget);
      }
      expect(
        find.descendant(of: barra, matching: find.byIcon(Icons.account_balance_wallet)),
        findsOneWidget,
      );
      await tester.tap(find.text('Carteira'));
      await tester.pumpAndSettle();
      expect(find.byType(CarteiraScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => MockClient((_) async => http.Response('{}', 200)));
  });

  Future<void> executar(
    WidgetTester tester,
    Future<void> Function(List<http.Request> requests) verificar, {
    bool cortesia = false,
    bool cortesiaJaResgatada = false,
    bool falhaConsultaCortesia = false,
    bool sessaoExpiradaCortesia = false,
    double larguraTela = 500,
    bool perfilSemCpf = false,
    bool perfilSemNome = false,
    String provedor = 'MERCADO_PAGO',
    String Function()? statusPagamento,
    int segundosReserva = 900,
    int? segundosStatus,
    bool Function()? statusFalhou,
    bool Function()? reservaExpirada,
    bool respostaExclusaoDesatualizada = false,
    bool cortesiaComPrecoIncorreto = false,
    bool cortesiaApenasPrimeiroSetor = false,
    bool cortesiaEsgotada = false,
    bool somenteDetalhes = false,
    bool detalhesComDescricao = false,
    String? horarioCortesia,
    void Function()? verificarSetores,
    void Function()? verificarDetalhes,
    double taxaMinima = 0,
    bool setorUnico = false,
    bool multiplosLotesMesmoSetor = false,
    bool variasModalidades = false,
    bool Function()? cotacaoFalhou,
    int? segundosPix,
    bool cancelamentoFalhou = false,
    bool Function()? participantesFalhou,
  }) async {
    tester.view.physicalSize = Size(larguraTela, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final requests = <http.Request>[];
    final modalidade = cortesia ? 'Cortesia' : 'Inteira';
    final valor = cortesia ? (cortesiaComPrecoIncorreto ? 3 : 0) : 10;
    final reserva = {
      'compra_evento_id': 20,
      'reserva_ingresso_id': 30,
      'cliente_id': 1,
      'quantidade': 1,
      'segundos_restantes': segundosReserva,
      'valor_total': valor,
      'status': 'PREENCHENDO',
      'itens': [
        {
          'reserva_ingresso_id': 30,
          'lotepreco_id': 1,
          'quantidade': 1,
          'nome_modalidade': modalidade,
          'nome_setor': 'Pista',
          'valor_unitario': valor,
          'valor_total': valor,
        },
      ],
    };
    final client = MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      final Object resposta;
      if (path == '/reservas-ingressos/30/participantes' && participantesFalhou?.call() == true) {
        return http.Response(jsonEncode({'detail': 'Não foi possível salvar os participantes.'}), 503);
      }
      if (path == '/reservas-ingressos/30' && request.method == 'DELETE' && cancelamentoFalhou) {
        return http.Response(jsonEncode({'detail': 'Não foi possível cancelar a reserva.'}), 409);
      }
      if (path == '/reservas-ingressos/30/status' && statusFalhou?.call() == true) {
        return http.Response(jsonEncode({'detail': 'Sem conexão'}), 500);
      }
      if (path == '/reservas-ingressos/30/cotacao-mercado-pago' && cotacaoFalhou?.call() == true) {
        return http.Response(jsonEncode({'detail': 'Erro na cotação'}), 500);
      }
      if (path == '/eventos/10') {
        resposta = {
          'evento_id': 10,
          'nmtituloevento': 'Festival',
          'nmloja': 'Casa',
          'dtinicioevento': '2099-12-13T13:00:00',
          'statusevento': 'ATIVO',
          if (detalhesComDescricao) ...{
            'dsdescevento': 'Descrição do festival',
            'classificacaoetaria': '18 anos',
            'email_evento': 'organizador@example.com',
            'whatsapp_evento': '11999999999',
          },
        };
      } else if (path == '/eventos/10/lotes') {
        resposta = [
          for (var id = 1; id <= (setorUnico && !multiplosLotesMesmoSetor ? 1 : 2); id++)
            {
              'lote_id': id,
              'loteglobal_id': multiplosLotesMesmoSetor ? id : 1,
              'evento_id': 10,
              'nmlote': multiplosLotesMesmoSetor ? 'Lote $id' : 'Lote 1',
              'nmsetor': multiplosLotesMesmoSetor || id == 1 ? 'Pista' : 'VIP',
              'qttotallote': 50,
              if (horarioCortesia != null) 'horariolimiteentradacortesia': horarioCortesia,
              'precos': [
                {'lotepreco_id': id, 'nmpreco': cortesiaApenasPrimeiroSetor && id == 2 ? 'Inteira' : modalidade, 'tipopreco': cortesiaApenasPrimeiroSetor && id == 2 ? 'INTEIRA' : cortesia ? 'CORTESIA' : 'INTEIRA', 'vrpreco': cortesiaApenasPrimeiroSetor && id == 2 ? 10 : valor, if (cortesiaEsgotada) 'qtdisponivelmodalidade': 0},
                // Mantém esses testes na tela de seleção com um setor e mais
                // de uma modalidade; o caminho de modalidade única tem testes próprios.
                if (setorUnico && !multiplosLotesMesmoSetor && !variasModalidades)
                  {'lotepreco_id': 999, 'nmpreco': cortesia ? 'Pago esgotado' : 'Cortesia esgotada',
                   'tipopreco': cortesia ? 'INTEIRA' : 'CORTESIA', 'vrpreco': cortesia ? 10 : 0,
                   'qtdisponivelmodalidade': 0},
                if (cortesia && verificarSetores != null) {'lotepreco_id': 1000 + id, 'nmpreco': 'Inteira adicional', 'tipopreco': 'INTEIRA', 'vrpreco': 10},
                if (variasModalidades && id == 1) {'lotepreco_id': 101, 'nmpreco': 'Meia', 'tipopreco': 'MEIA', 'vrpreco': 5},
                if (variasModalidades && id == 1) {'lotepreco_id': 102, 'nmpreco': 'Esgotado', 'tipopreco': 'INTEIRA', 'vrpreco': 99, 'qtdisponivelmodalidade': 0},
              ],
            },
        ];
      } else if (path == '/reservas-ingressos/resgate-cortesia') {
        resposta = {'gratuito': true, 'venda_id': 40};
      } else if (path == '/reservas-ingressos/grupo' || path == '/reservas-ingressos/compra-evento/20/ingressos-grupo') {
        final corpo = jsonDecode(request.body) as Map<String, dynamic>;
        final selecionados = (corpo['itens'] as List).cast<Map>();
        final itens = <Map<String, dynamic>>[
          if (path.endsWith('ingressos-grupo')) ...((reserva['itens'] as List).cast<Map<String, dynamic>>()),
        ];
        for (final selecionado in selecionados) {
          for (var i = 0; i < (selecionado['quantidade'] as int); i++) {
            itens.add({
              'reserva_ingresso_id': 30 + itens.length,
              'lotepreco_id': selecionado['lotepreco_id'],
              'quantidade': 1,
              'nome_modalidade': modalidade,
              'nome_setor': selecionado['lote_id'] == 1 ? 'Pista' : 'VIP',
              'valor_unitario': valor,
              'valor_total': valor,
            });
          }
        }
        resposta = {...reserva, 'itens': itens, 'quantidade': itens.length, 'valor_total': valor * itens.length};
      } else if (path == '/reservas-ingressos/compra-evento') {
        resposta = reserva;
      } else if (path == '/reservas-ingressos/compra-evento/20/ingressos/30' && request.method == 'DELETE') {
        // Simula também a resposta antiga que incluía o item recém-removido.
        resposta = respostaExclusaoDesatualizada
            ? {...reserva, 'ok': true}
            : {'ok': true, 'quantidade': 0, 'valor_total': 0, 'itens': []};
      } else if (path == '/reservas-ingressos/30/participante') {
        resposta = {'ok': true};
      } else if (path == '/reservas-ingressos/30/participantes') {
        resposta = {
          ...reserva,
          'gratuito': cortesia,
          if (cortesia) 'venda_id': 40,
        };
      } else if (path == '/reservas-ingressos/30' ||
          path == '/reservas-ingressos/30/status') {
        resposta = {
          ...reserva,
          if (segundosStatus != null) 'segundos_restantes': segundosStatus,
          if (reservaExpirada?.call() == true) ...{
            'status': 'EXPIRADA',
            'segundos_restantes': 0,
          },
          if (statusPagamento != null) 'status_pagamento': statusPagamento(),
        };
      } else if (path.endsWith('/cortesia/status')) {
        if (sessaoExpiradaCortesia) return http.Response('{"detail":"Token inválido"}', 401);
        if (falhaConsultaCortesia) return http.Response('{"detail":"Falha"}', 503);
        resposta = {'resgatada': cortesiaJaResgatada};
      } else if (path == '/clientes/me') {
        resposta = {
          'nmcliente': perfilSemNome ? '' : 'Pessoa Teste',
          'nrcpfcliente': perfilSemCpf ? null : '12345678909',
          'nrtelcliente': '11999990000',
          'cepcliente': '12345678',
          'endcliente': 'Rua Teste',
          'nrendcliente': '42',
          'bairrocliente': 'Centro',
          'cidadecliente': 'São Paulo',
          'ufcliente': 'SP',
        };
      } else if (path == '/reservas-ingressos/30/cotacao-mercado-pago') {
        resposta = {
          'ingressos': valor,
          'conveniencia': 0,
          'percentual_conveniencia': 0,
          'processamento': 0.2,
          'total': valor + 0.2,
        };
      } else if (path == '/reservas-ingressos/30/mercado-pago' ||
          path == '/reservas-ingressos/30/pix') {
        resposta = {
          'pagamento_id': 'pix-teste',
          if (segundosPix != null) 'segundos_restantes': segundosPix,
          if (segundosPix != null) 'pix_expiration_date': DateTime.now().toUtc().add(Duration(seconds: segundosPix)).toIso8601String(),
          'pix_copia_cola': 'codigo-teste',
          'valor_total': valor,
          'expiration_date': '2099-12-13T13:00:00-03:00',
        };
      } else if (path == '/pagamentos/lojas/5/provedor') {
        resposta = {'provedor_pagamento': provedor, 'mercado_pago_public_key': 'TEST-key'};
      } else if (path.contains('/cartoes-globais/')) {
        resposta = {'public_key': 'TEST-key', 'cards': []};
      } else if (path == '/campanhas-doacao/vigente') {
        resposta = {'campanha': null};
      } else if (path == '/campanhas-doacao/participantes') {
        resposta = {'participantes': []};
      } else if (path.endsWith('/quantidade-vendida')) {
        resposta = {'qtvendidalote': 0, 'qtdisponivel': 50};
      } else if (path.contains('carrinho') ||
          path.contains('get_carteira_qt')) {
        resposta = {'itens': [], 'qt_total': 0};
      } else if (path == '/health') {
        resposta = {'api': 'online', 'database': 'online'};
      } else if (request.method == 'POST') {
        resposta = {};
      } else {
        resposta = [];
      }
      return http.Response(
        jsonEncode(resposta),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    await http.runWithClient(() async {
      MainNavigationController.abrirTela(
        DetalheEventoScreen(
          eventoId: 10,
          loja: Loja.fromJson({
            'loja_id': 5,
            'organizacao_id': 1,
            'nmloja': 'Casa',
            'vrtaxaminimaingresso': taxaMinima,
          }),
        ),
      );
      await tester.pumpWidget(const MaterialApp(home: MainNavigationScreen()));
      await tester.pumpAndSettle();
      verificarDetalhes?.call();
      if (somenteDetalhes) {
        await tester.pumpWidget(const SizedBox.shrink());
        return;
      }
      final apenasCortesia = cortesia && verificarSetores == null;
      await tester.tap(find.text(apenasCortesia ? 'Resgatar cortesia' : 'Comprar ingresso'));
      await tester.pumpAndSettle();
      verificarSetores?.call();
      if (!setorUnico && !(apenasCortesia && cortesiaApenasPrimeiroSetor)) {
        await tester.ensureVisible(find.text('Setor: Pista'));
        await tester.tap(find.text('Setor: Pista'));
        await tester.pumpAndSettle();
      }
      expect(find.text(cortesia && verificarSetores != null ? 'Inteira adicional' : modalidade), multiplosLotesMesmoSetor ? findsNWidgets(2) : findsOneWidget);
      for (final item in ['Home', 'Carteira', 'Cora responde']) {
        expect(find.text(item), findsNothing);
      }
      // O setor permanece dentro do shell; não cobre a navegação com outra rota.
      expect(
        Navigator.of(
          tester.element(find.text(cortesia && verificarSetores != null ? 'Inteira adicional' : modalidade).first),
          rootNavigator: true,
        ).canPop(),
        isFalse,
      );
      await verificar(requests);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, () => client);
    MainNavigationController.irParaHome();
    expect(tester.takeException(), isNull);
  }

  Future<void> selecionarEComprar(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Aumentar quantidade'));
    await tester.pump();
    await tester.tap(find.text('Minha compra (1)'));
    await tester.pumpAndSettle();
  }

  for (final largura in [320.0, 500.0]) {
    testWidgets('classificação, política e contatos em linhas centralizadas em $largura', (
      tester,
    ) async {
      await executar(
        tester,
        (_) async {},
        somenteDetalhes: true,
        detalhesComDescricao: true,
        larguraTela: largura,
        verificarDetalhes: () {
          final descricao = tester.getRect(find.text('Descrição do festival'));
          final classificacao = tester
              .getRect(find.text('Classificação etária: 18 anos'))
              .expandToInclude(
                tester.getRect(find.byIcon(Icons.verified_user_outlined)),
              );
          final politica = tester.getRect(
            find.widgetWithText(TextButton, 'Política de compra'),
          );
          final contato = tester
              .getRect(find.text('Fale com o organizador'))
              .expandToInclude(
                tester.getRect(find.widgetWithText(TextButton, 'E-mail')),
              )
              .expandToInclude(
                tester.getRect(find.widgetWithText(TextButton, 'WhatsApp')),
              );

          expect(classificacao.top, greaterThan(descricao.bottom));
          expect(politica.top - classificacao.bottom, greaterThanOrEqualTo(10));
          expect(contato.top - politica.bottom, greaterThanOrEqualTo(10));
          for (final linha in [classificacao, politica, contato]) {
            expect(linha.center.dx, closeTo(largura / 2, 1));
          }
        },
      );
    });
  }

  for (final setorUnico in [true, false]) {
    testWidgets('detalhes limpos e seleção adaptada: setor único $setorUnico', (tester) async {
      await executar(tester, (_) async {
        expect(find.text('Inteira'), findsOneWidget);
        expect(find.text('Comprar ingressos'), findsWidgets);
      }, setorUnico: setorUnico, verificarDetalhes: () {
        expect(find.text('Detalhes do evento'), findsOneWidget);
        for (final item in ['Home', 'Carteira', 'Cora responde']) {
          expect(find.text(item), findsOneWidget);
        }
        expect(find.text('Casa'), findsOneWidget);
        expect(find.text('Setor: Pista'), findsNothing);
        expect(find.text('Inteira'), findsNothing);
        expect(find.text('Lote 1'), findsNothing);
      }, verificarSetores: setorUnico ? null : () {
        expect(find.text('Selecione um setor'), findsOneWidget);
        expect(find.text('Setor: Pista'), findsOneWidget);
        expect(find.text('Setor: VIP'), findsOneWidget);
        expect(find.text('Inteira'), findsNothing);
      });
    });
  }

  testWidgets('um setor com vários lotes abre as modalidades com seus lotes', (tester) async {
    await executar(tester, (_) async {
      expect(find.text('Selecione um setor'), findsNothing);
      expect(find.text('Lote 1'), findsOneWidget);
      expect(find.text('Lote 2'), findsOneWidget);
      expect(find.text('Inteira'), findsNWidgets(2));
    }, setorUnico: true, multiplosLotesMesmoSetor: true);
  });

  testWidgets('selecionar setor troca o layout sem abrir outra rota', (tester) async {
    Route<dynamic>? rotaDaCompra;
    await executar(tester, (_) async {
      final rotaModalidades = ModalRoute.of(tester.element(find.text('Inteira')));
      expect(rotaModalidades, same(rotaDaCompra));
    }, verificarSetores: () {
      rotaDaCompra = ModalRoute.of(tester.element(find.text('Selecione um setor')));
    });
  });

  testWidgets('adicionar outro setor preserva participante e prazo', (tester) async {
    await executar(tester, (requests) async {
      await selecionarEComprar(tester);
      final prazo = tester.widget<ParticipantesReservaScreen>(find.byType(ParticipantesReservaScreen)).prazoReserva;
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Pessoa Teste');
      await tester.tap(find.text('Adicionar mais ingressos'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.textContaining('Tempo para concluir a compra:'), findsOneWidget);
      await tester.tap(find.text('Setor: VIP'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      await tester.tap(find.text('Minha compra (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Pessoa Teste'), findsOneWidget);
      expect(find.text('Participante 2'), findsOneWidget);
      expect(tester.widget<ParticipantesReservaScreen>(find.byType(ParticipantesReservaScreen)).prazoReserva, prazo);
      expect(requests.where((r) => r.method == 'POST' && r.url.path == '/reservas-ingressos/compra-evento/20/ingressos-grupo'), hasLength(1));
    });
  });

  testWidgets('atualiza disponibilidade na tela de compra', (tester) async {
    await executar(tester, (requests) async {
      final antes = requests.where((r) => r.url.path == '/eventos/10/lotes').length;
      await tester.tap(find.text('Atualizar'));
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.url.path == '/eventos/10/lotes').length, greaterThan(antes));
      expect(find.text('Inteira'), findsOneWidget);
    }, setorUnico: true);
  });

  testWidgets('cortesia de ingresso esgotada permanece desabilitada', (tester) async {
    await executar(tester, (_) async {},
      setorUnico: true, cortesia: true, cortesiaEsgotada: true,
      horarioCortesia: '23:00', somenteDetalhes: true,
      verificarDetalhes: () {
        final botao = find.widgetWithText(FilledButton, 'Cortesia indisponível');
        expect(botao, findsOneWidget);
        expect(tester.widget<FilledButton>(botao).onPressed, isNull);
        expect(find.text('Resgatar cortesia'), findsNothing);
      });
  });

  testWidgets('cabeçalho do setor mostra data entre evento e setor', (tester) async {
    await executar(tester, (_) async {
      final nome = find.text('Festival');
      final data = find.text('domingo, 13/12/2099 às 13h00');
      final setor = find.text('Setor: Pista');
      expect(nome, findsOneWidget);
      expect(data, findsOneWidget);
      expect(setor, findsOneWidget);
      expect(tester.widget<Text>(data).style?.color, Colors.blue.shade700);
      expect(tester.widget<Text>(setor).style?.color, Colors.black);
      expect(tester.widget<Text>(setor).textAlign, TextAlign.right);
      expect(tester.getCenter(nome).dy, lessThan(tester.getCenter(data).dy));
      expect(tester.getCenter(data).dy, lessThan(tester.getCenter(setor).dy));
    });
  });

  testWidgets('compra em evento com setor único mostra data azul sem setor', (tester) async {
    await executar(tester, (_) async {
      final data = find.text('domingo, 13/12/2099 às 13h00');
      expect(data, findsOneWidget);
      expect(tester.widget<Text>(data).style?.color, Colors.blue.shade700);
      expect(find.text('Setor: Pista'), findsNothing);
    }, setorUnico: true);
  });

  testWidgets('cortesia em evento com setor único mostra data azul sem setor', (tester) async {
    await executar(tester, (_) async {
      final data = find.text('domingo, 13/12/2099 às 13h00');
      expect(data, findsOneWidget);
      expect(tester.widget<Text>(data).style?.color, Colors.blue.shade700);
      expect(find.text('Setor: Pista'), findsNothing);
    }, cortesia: true, setorUnico: true);
  });

  testWidgets('cortesia mostra setor à esquerda quando o evento tem outros setores', (tester) async {
    await executar(tester, (_) async {
      final setor = find.text('Setor: Pista');
      expect(setor, findsOneWidget);
      final texto = tester.widget<Text>(setor);
      expect(texto.style?.color, Colors.black);
      expect(texto.textAlign, TextAlign.left);
      expect(tester.getTopLeft(setor).dx, closeTo(tester.getTopLeft(find.text('domingo, 13/12/2099 às 13h00')).dx, 1));
    }, cortesia: true, cortesiaApenasPrimeiroSetor: true);
  });

  testWidgets('setor mostra botão de compra no rodapé sem sacola ou navegação', (tester) async {
    await executar(tester, (_) async {
      expect(find.byTooltip('Conferir sacola'), findsNothing);
      expect(find.text('Minha compra'), findsOneWidget);
      expect(find.textContaining('Tempo para concluir a compra:'), findsNothing);
      final botao = find.widgetWithText(FilledButton, 'Minha compra');
      expect(tester.widget<FilledButton>(botao).onPressed, isNull);
      expect(tester.widget<FilledButton>(botao).style?.backgroundColor?.resolve({WidgetState.disabled}), Colors.grey.shade300);
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      expect(find.text('Minha compra (2)'), findsOneWidget);
      final botaoAtivo = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Minha compra (2)'));
      expect(botaoAtivo.style?.backgroundColor?.resolve({}), Colors.blue.shade700);
    });
  });

  testWidgets('seleção começa em zero e só reserva ao comprar', (tester) async {
    await executar(tester, (requests) async {
      expect(find.text('Adicionar'), findsNothing);
      expect(find.byTooltip('Diminuir quantidade'), findsOneWidget);
      expect(tester.widget<IconButton>(find.ancestor(of: find.byTooltip('Diminuir quantidade'), matching: find.byType(IconButton)).first).onPressed, isNull);
      expect(find.text('Minha compra (1)'), findsNothing);
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      expect(find.text('Minha compra (1)'), findsOneWidget);
      expect(requests.where((r) => r.method == 'POST' && r.url.path.startsWith('/reservas-ingressos/')), isEmpty);
      expect(find.byIcon(Icons.timer_outlined), findsNothing);
      await tester.tap(find.text('Minha compra (1)'));
      await tester.pumpAndSettle();
      final envio = requests.where((r) => r.method == 'POST' && r.url.path == '/reservas-ingressos/grupo').single;
      expect((jsonDecode(envio.body) as Map)['itens'], [{'lote_id': 1, 'lotepreco_id': 1, 'quantidade': 1}]);
      expect(find.byType(ParticipantesReservaScreen), findsOneWidget);
      expect(find.byIcon(Icons.timer_outlined), findsWidgets);
    }, segundosReserva: 600);
  });

  testWidgets('seleção atravessa setores e compra todos juntos', (tester) async {
    await executar(tester, (requests) async {
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      expect(requests.where((r) => r.method == 'POST' && r.url.path == '/reservas-ingressos/grupo'), isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Setor: VIP'));
      await tester.tap(find.text('Setor: VIP'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      expect(find.text('Minha compra (2)'), findsOneWidget);
      await tester.tap(find.text('Minha compra (2)'));
      await tester.pumpAndSettle();
      final envio = requests.where((r) => r.method == 'POST' && r.url.path == '/reservas-ingressos/grupo').single;
      expect((jsonDecode(envio.body) as Map)['itens'], [
        {'lote_id': 1, 'lotepreco_id': 1, 'quantidade': 1},
        {'lote_id': 2, 'lotepreco_id': 2, 'quantidade': 1},
      ]);
      expect(find.text('Participante 1'), findsOneWidget);
      expect(find.text('Participante 2'), findsOneWidget);
    });
  });

  testWidgets('adicionar mais preserva prazo e participante já informado', (tester) async {
    await executar(tester, (requests) async {
      await selecionarEComprar(tester);
      final prazo = tester.widget<ParticipantesReservaScreen>(find.byType(ParticipantesReservaScreen)).prazoReserva;
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Pessoa Teste');
      await tester.tap(find.text('Adicionar mais ingressos'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      await tester.tap(find.text('Minha compra (2)'));
      await tester.pumpAndSettle();
      expect(tester.widget<ParticipantesReservaScreen>(find.byType(ParticipantesReservaScreen)).prazoReserva, prazo);
      expect(find.text('Pessoa Teste'), findsOneWidget);
      expect(find.text('Participante 2'), findsOneWidget);
      expect(requests.where((r) => r.method == 'POST' && r.url.path == '/reservas-ingressos/compra-evento/20/ingressos-grupo'), hasLength(1));
    });
  });

  testWidgets('Voltar do setor mantém o detalhe montado', (tester) async {
    await executar(tester, (requests) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Selecione um setor'), findsOneWidget);
      expect(find.text('Setor: VIP'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Comprar ingresso'), findsOneWidget);
      expect(requests.where((r) => r.url.path == '/eventos/10'), hasLength(1));
      expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
      expect(
        MainNavigationController.telaInterna.value,
        isA<DetalheEventoScreen>(),
      );
    });
  });

  testWidgets('tela única mantém o prazo ao voltar e reabrir', (tester) async {
    await executar(tester, (_) async {
      tester.view.physicalSize = const Size(800, 1000);
      await tester.pump();
      await selecionarEComprar(tester);
      await tester.pump(const Duration(seconds: 60));
      expect(find.byType(ParticipantesReservaScreen), findsOneWidget);
      expect(find.text('Participante 1'), findsOneWidget);
      expect(find.text('Home'), findsNothing);
      expect(find.textContaining(RegExp(r'13:5[5-9]|14:00')), findsWidgets);
      await tester.tap(find.text('Adicionar mais ingressos'));
      await tester.pumpAndSettle();
      expect(find.text('Inteira'), findsOneWidget);
      await tester.tap(find.text('Minha compra (1)'));
      await tester.pumpAndSettle();
      expect(find.text('15:00'), findsNothing);
      expect(find.textContaining(RegExp(r'13:5[0-9]|14:00')), findsWidgets);
    }, segundosReserva: 840);
  });

  testWidgets('excluir último ingresso esvazia a sacola no primeiro clique', (tester) async {
    await executar(tester, (requests) async {
      await selecionarEComprar(tester);
      await tester.tap(find.text('Adicionar mais ingressos'));
      await tester.pumpAndSettle();
      expect(find.text('Minha compra (1)'), findsOneWidget);
      await tester.tap(find.text('Minha compra (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Excluir ingresso'));
      await tester.pumpAndSettle();
      expect(find.byType(ParticipantesReservaScreen), findsNothing);
      expect(find.text('Minha compra'), findsOneWidget);
      expect(requests.where((r) => r.method == 'DELETE' && r.url.path == '/reservas-ingressos/compra-evento/20/ingressos/30'), hasLength(1));
      await selecionarEComprar(tester);
      expect(requests.where((r) => r.method == 'POST' && r.url.path == '/reservas-ingressos/grupo'), hasLength(2));
      expect(requests.where((r) => r.method == 'POST' && r.url.path == '/reservas-ingressos/compra-evento/20/ingressos'), isEmpty);
    }, respostaExclusaoDesatualizada: true);
  });

  testWidgets('idas e voltas preservam o mesmo prazo entre todas as telas', (tester) async {
    await executar(tester, (_) async {
      await selecionarEComprar(tester);
      final prazo = tester.widget<ParticipantesReservaScreen>(find.byType(ParticipantesReservaScreen)).prazoReserva;
      expect(prazo, isNotNull);
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Pessoa Teste');
      await tester.enterText(find.widgetWithText(TextField, 'CPF'), '12345678909');
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('Continuar para pagamento'));
        await tester.pumpAndSettle();
        expect(tester.widget<EscolhaPagamentoScreen>(find.byType(EscolhaPagamentoScreen)).reservaExpiracao, prazo);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Adicionar mais ingressos'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Minha compra (1)'));
        await tester.pumpAndSettle();
        expect(tester.widget<ParticipantesReservaScreen>(find.byType(ParticipantesReservaScreen)).prazoReserva, prazo);
        expect(find.text('Pessoa Teste'), findsOneWidget);
      }
    }, segundosReserva: 840, segundosStatus: 900);
  });

  testWidgets('contador continua ao voltar sem resposta do servidor', (tester) async {
    var falhou = false;
    await executar(tester, (_) async {
      await selecionarEComprar(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Pessoa Teste');
      await tester.enterText(find.widgetWithText(TextField, 'CPF'), '12345678909');
      await tester.tap(find.text('Continuar para pagamento'));
      await tester.pumpAndSettle();
      falhou = true;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      int segundosNoTopo() {
        final texto = tester.widget<Text>(find.descendant(
          of: find.byType(ClubbarAppBar),
          matching: find.byWidgetPredicate((widget) => widget is Text && RegExp(r'^\d{2}:\d{2}$').hasMatch(widget.data ?? '')),
        )).data!;
        final partes = texto.split(':').map(int.parse).toList();
        return partes[0] * 60 + partes[1];
      }
      final antes = segundosNoTopo();
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
      await tester.pump(const Duration(seconds: 1));
      expect(segundosNoTopo(), lessThan(antes));
    }, segundosReserva: 840, statusFalhou: () => falhou);
  });

  testWidgets('prazo expirado no pagamento limpa a sacola ao voltar', (tester) async {
    var expirou = false;
    await executar(tester, (requests) async {
      await selecionarEComprar(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Participante Teste');
      await tester.enterText(find.widgetWithText(TextField, 'CPF'), '12345678909');
      await tester.tap(find.text('Continuar para pagamento'));
      await tester.pumpAndSettle();
      expect(find.byType(EscolhaPagamentoScreen), findsOneWidget);
      expirou = true;
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('O tempo para a compra expirou'), findsOneWidget);
      await tester.tap(find.text('VOLTAR'));
      await tester.pumpAndSettle();
      expect(find.byType(ParticipantesReservaScreen), findsNothing);
      await selecionarEComprar(tester);
      expect(requests.where((r) => r.method == 'POST' && r.url.path == '/reservas-ingressos/grupo'), hasLength(2));
    }, segundosReserva: 2, reservaExpirada: () => expirou);
  });

  testWidgets('resumo oficial é exibido antes do Pix sem confirmação extra', (tester) async {
    await executar(tester, (requests) async {
      await selecionarEComprar(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Pessoa Teste');
      await tester.enterText(find.widgetWithText(TextField, 'CPF'), '12345678909');
      await tester.tap(find.text('Continuar para pagamento'));
      await tester.pumpAndSettle();
      expect(find.text('Taxa de conveniência (0%)'), findsOneWidget);
      expect(find.text('Taxa de processamento (2%)'), findsOneWidget);
      expect(find.text('R\$ 0,20'), findsOneWidget);
      expect(find.text('Total a pagar'), findsOneWidget);
      expect(find.text('R\$ 10,20'), findsOneWidget);
      expect(find.text('Entenda as taxas'), findsOneWidget);
      await tester.tap(find.text('Pix'));
      await tester.pumpAndSettle();
      expect(find.text('Confirme o valor'), findsNothing);
      final envio = requests.where((r) => r.method == 'POST' && r.url.path == '/reservas-ingressos/30/mercado-pago').single;
      expect((jsonDecode(envio.body) as Map)['valor_total_confirmado'], 10.2);
      expect(find.byType(PixPagamentoScreen), findsOneWidget);
    });
  });

  testWidgets('Pix mantém reserva após vencer o prazo original da compra', (tester) async {
    await executar(tester, (_) async {
      await selecionarEComprar(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Pessoa Teste');
      await tester.enterText(find.widgetWithText(TextField, 'CPF'), '12345678909');
      await tester.tap(find.text('Continuar para pagamento'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pix'));
      await tester.pumpAndSettle();
      expect(find.byType(PixPagamentoScreen), findsOneWidget);
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(PixPagamentoScreen), findsOneWidget);
      expect(find.text('O tempo para a compra expirou'), findsNothing);
    }, segundosReserva: 2, segundosPix: 1800);
  });

  testWidgets('cartão abre diretamente após exibir a cotação', (tester) async {
    await executar(tester, (_) async {
      tester.view.physicalSize = const Size(800, 1200);
      await tester.pump();
      await selecionarEComprar(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Pessoa Teste');
      await tester.enterText(find.widgetWithText(TextField, 'CPF'), '12345678909');
      await tester.tap(find.text('Continuar para pagamento'));
      await tester.pumpAndSettle();
      expect(find.text('R\$ 10,20'), findsOneWidget);
      await tester.tapAt(tester.getTopLeft(find.widgetWithText(ElevatedButton, 'Cartão de crédito')) + const Offset(20, 12));
      await tester.pumpAndSettle();
      expect(find.text('Confirme o valor'), findsNothing);
      expect(find.byType(MercadoPagoPrimeiroCartaoScreen), findsOneWidget);
    });
  });

  testWidgets('erro na cotação bloqueia pagamento e permite nova tentativa', (tester) async {
    var falhou = true;
    await executar(tester, (requests) async {
      await selecionarEComprar(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Pessoa Teste');
      await tester.enterText(find.widgetWithText(TextField, 'CPF'), '12345678909');
      await tester.tap(find.text('Continuar para pagamento'));
      await tester.pumpAndSettle();
      expect(find.text('Não foi possível carregar o resumo da compra.'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Pix')).onPressed, isNull);
      expect(requests.where((r) => r.url.path == '/reservas-ingressos/30/mercado-pago'), isEmpty);
      falhou = false;
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();
      expect(find.text('R\$ 10,20'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Pix')).onPressed, isNotNull);
    }, cotacaoFalhou: () => falhou);
  });

  testWidgets('Pix Asaas para ingresso fica indisponível e cartão permanece', (tester) async {
    await executar(tester, (_) async {
      await selecionarEComprar(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Pessoa Teste');
      await tester.enterText(find.widgetWithText(TextField, 'CPF'), '12345678909');
      await tester.tap(find.text('Continuar para pagamento'));
      await tester.pumpAndSettle();
      expect(find.text('Pix temporariamente indisponível para ingressos neste estabelecimento.'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Pix')).onPressed, isNull);
      expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Cartão de crédito')).onPressed, isNotNull);
    }, provedor: 'ASAAS');
  });

  testWidgets('confere ingressos com os campos visíveis em uma janela curta', (
    tester,
  ) async {
    await executar(tester, (_) async {
      await selecionarEComprar(tester);
      final subtotal = find.text('Subtotal');
      final nome = find.widgetWithText(TextField, 'Nome completo');
      final cpf = find.widgetWithText(TextField, 'CPF');
      final continuar = find.text('Continuar para pagamento');
      final alturaInicialDoSubtotal = tester.getTopLeft(subtotal).dy;
      expect(continuar.hitTestable(), findsOneWidget);

      await tester.enterText(nome, 'Participante Teste');
      tester.view.physicalSize = const Size(390, 320);
      await tester.pumpAndSettle();

      await Scrollable.ensureVisible(
        tester.element(cpf),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
      await tester.pumpAndSettle();
      expect(nome.hitTestable(), findsOneWidget);
      expect(cpf.hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(subtotal).dy, lessThan(alturaInicialDoSubtotal));

      await tester.enterText(cpf, '12345678909');
      addTearDown(tester.view.resetViewInsets);
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.viewInsets = const FakeViewPadding(bottom: 680);
      await tester.pumpAndSettle();

      expect(cpf.hitTestable(), findsOneWidget);

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();

      expect(find.text('Participante Teste'), findsOneWidget);
      expect(find.text('12345678909'), findsOneWidget);
      expect(continuar.hitTestable(), findsOneWidget);
    }, larguraTela: 390);
  });

  testWidgets('preserva participante ao voltar e salva ao continuar', (tester) async {
    await executar(tester, (requests) async {
      tester.view.physicalSize = const Size(800, 1000);
      await tester.pump();
      await selecionarEComprar(tester);
      expect(find.text('Conferir ingressos'), findsOneWidget);
      expect(find.text('Salvar participante'), findsNothing);
      expect(find.text('Participante não salvo'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Participante Teste');
      await tester.enterText(find.widgetWithText(TextField, 'CPF'), '12345678909');
      expect(requests.where((r) => r.url.path == '/reservas-ingressos/30/participantes'), isEmpty);
      await tester.tap(find.text('Adicionar mais ingressos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Minha compra (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Participante Teste'), findsOneWidget);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'CPF')).controller!.text.replaceAll(RegExp(r'\D'), ''), '12345678909');
      await tester.tap(find.text('Continuar para pagamento'));
      await tester.pumpAndSettle();
      final envio = requests.where((r) => r.method == 'PUT' && r.url.path == '/reservas-ingressos/30/participantes').single;
      expect((jsonDecode(envio.body) as Map)['participantes'], [
        {'nome': 'Participante Teste', 'cpf': '12345678909'},
      ]);
      expect(find.byType(EscolhaPagamentoScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Participante Teste'), findsOneWidget);
    });
  });

  testWidgets('erro ao salvar participantes impede pagamento e permite tentar novamente', (tester) async {
    var falhou = true;
    await executar(tester, (requests) async {
      await selecionarEComprar(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Nome completo'), 'Participante Teste');
      await tester.enterText(find.widgetWithText(TextField, 'CPF'), '12345678909');
      await tester.tap(find.text('Continuar para pagamento'));
      await tester.pumpAndSettle();
      expect(find.byType(ParticipantesReservaScreen), findsOneWidget);
      expect(find.byType(EscolhaPagamentoScreen), findsNothing);
      expect(find.text('Participante Teste'), findsOneWidget);
      expect(requests.where((r) => r.method == 'PUT' && r.url.path == '/reservas-ingressos/30/participantes'), hasLength(1));
      falhou = false;
      await tester.tap(find.text('Continuar para pagamento'));
      await tester.pumpAndSettle();
      expect(find.byType(EscolhaPagamentoScreen), findsOneWidget);
      expect(requests.where((r) => r.method == 'PUT' && r.url.path == '/reservas-ingressos/30/participantes'), hasLength(2));
    }, participantesFalhou: () => falhou);
  });

  testWidgets('evento mostra compra no rodapé e permite reabrir reserva', (tester) async {
    await executar(tester, (requests) async {
      await tester.pump();
      expect(MainNavigationController.ocultarBarra.value, isTrue);
      expect(find.descendant(of: find.byType(ClubbarAppBar), matching: find.byIcon(Icons.shopping_bag_outlined)), findsNothing);
      expect(find.descendant(of: find.byType(ClubbarAppBar), matching: find.byIcon(Icons.timer_outlined)), findsNothing);
      expect(find.text('Minha compra'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('Aumentar quantidade'));
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      expect(find.text('Minha compra (1)'), findsOneWidget);
      await tester.tap(find.text('Minha compra (1)'));
      await tester.pumpAndSettle();
      expect(find.byType(ParticipantesReservaScreen), findsOneWidget);
      await tester.tap(find.text('Adicionar mais ingressos'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(ClubbarAppBar), matching: find.byIcon(Icons.shopping_bag_outlined)), findsNothing);
      expect(find.descendant(of: find.byType(ClubbarAppBar), matching: find.byIcon(Icons.timer_outlined)), findsOneWidget);
      expect(find.text('Minha compra (1)'), findsOneWidget);
      await tester.tap(find.text('Minha compra (1)'));
      await tester.pumpAndSettle();
      expect(find.byType(ParticipantesReservaScreen), findsOneWidget);
      expect(requests.where((r) => r.method == 'POST' && r.url.path == '/reservas-ingressos/grupo'), hasLength(1));
    }, setorUnico: true, segundosReserva: 600);
  });

  testWidgets('quantidade reservada permanece ao voltar ao evento e pode ser removida', (tester) async {
    await executar(tester, (requests) async {
      final aumentar = find.byTooltip('Aumentar quantidade');
      await tester.ensureVisible(aumentar);
      await tester.tap(aumentar);
      await tester.pump();
      await tester.tap(find.text('Minha compra (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adicionar mais ingressos'));
      await tester.pumpAndSettle();
      final controle = find.ancestor(of: find.byTooltip('Diminuir quantidade'), matching: find.byType(Row)).first;
      expect(find.descendant(of: controle, matching: find.text('1')), findsOneWidget);
      await tester.tap(find.byTooltip('Diminuir quantidade'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: controle, matching: find.text('0')), findsOneWidget);
      expect(find.text('Minha compra'), findsOneWidget);
      expect(requests.where((r) => r.method == 'DELETE' && r.url.path == '/reservas-ingressos/compra-evento/20/ingressos/30'), hasLength(1));
    }, setorUnico: true);
  });

  testWidgets('quantidade reservada permanece ao voltar ao setor', (tester) async {
    await executar(tester, (_) async {
      await selecionarEComprar(tester);
      await tester.tap(find.text('Adicionar mais ingressos'));
      await tester.pumpAndSettle();
      final controle = find.ancestor(of: find.byTooltip('Diminuir quantidade'), matching: find.byType(Row)).first;
      expect(find.descendant(of: controle, matching: find.text('1')), findsOneWidget);
      expect(find.text('Minha compra (1)'), findsOneWidget);
      final contador = find.textContaining('Tempo para concluir a compra:');
      expect(contador, findsOneWidget);
      expect(tester.getTopLeft(contador).dy, greaterThan(tester.getBottomLeft(find.text('Minha compra (1)')).dy));
      await tester.tap(find.text('Minha compra (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Participante 1'), findsOneWidget);
    });
  });

  for (final setorUnico in [true, false]) {
    testWidgets('avisa expiração na seleção ${setorUnico ? 'do evento' : 'do setor'}', (tester) async {
      await executar(tester, (_) async {
        await tester.ensureVisible(find.byTooltip('Aumentar quantidade'));
        await tester.tap(find.byTooltip('Aumentar quantidade'));
        await tester.pump();
        await tester.tap(find.text('Minha compra (1)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Adicionar mais ingressos'));
        await tester.pumpAndSettle();
        if (setorUnico) {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        expect(find.byIcon(Icons.timer_outlined), findsWidgets);
        await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.text('O tempo para a compra expirou'), findsOneWidget);
        await tester.tap(find.text('VOLTAR'));
        await tester.pumpAndSettle();
        if (setorUnico) {
          await tester.tap(find.text('Comprar ingresso'));
          await tester.pumpAndSettle();
        }
        final controle = find.ancestor(of: find.byTooltip('Diminuir quantidade'), matching: find.byType(Row)).first;
        expect(find.descendant(of: controle, matching: find.text('0')), findsOneWidget);
      }, setorUnico: setorUnico, segundosReserva: 2, reservaExpirada: () => true);
    });
  }

  testWidgets('voltar confirma saída e só cancela reserva após confirmação', (tester) async {
    await executar(tester, (requests) async {
      await tester.ensureVisible(find.byTooltip('Aumentar quantidade'));
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      await tester.tap(find.text('Minha compra (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adicionar mais ingressos'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_back).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_back).first);
      await tester.pumpAndSettle();
      expect(find.text('Deseja sair desta tela?'), findsOneWidget);
      expect(find.text('A sua compra será cancelada.'), findsOneWidget);
      await tester.tap(find.text('Continuar compra'));
      await tester.pumpAndSettle();
      expect(find.byType(DetalheEventoScreen), findsOneWidget);
      expect(requests.where((r) => r.method == 'DELETE' && r.url.path == '/reservas-ingressos/30'), isEmpty);
      await tester.tap(find.byIcon(Icons.arrow_back).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sair e cancelar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(requests.where((r) => r.method == 'DELETE' && r.url.path == '/reservas-ingressos/30'), hasLength(1));
      expect(find.byType(DetalheEventoScreen), findsNothing);
    }, setorUnico: true);
  });

  testWidgets('voltar do aparelho avisa sobre ingresso selecionado', (tester) async {
    await executar(tester, (_) async {
      await tester.ensureVisible(find.byTooltip('Aumentar quantidade'));
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Deseja sair desta tela?'), findsOneWidget);
      await tester.tap(find.text('Continuar compra'));
      await tester.pumpAndSettle();
      expect(find.text('Comprar ingresso'), findsOneWidget);
    }, setorUnico: true);
  });

  testWidgets('falha ao cancelar mantém a pessoa no evento', (tester) async {
    await executar(tester, (_) async {
      await tester.ensureVisible(find.byTooltip('Aumentar quantidade'));
      await tester.tap(find.byTooltip('Aumentar quantidade'));
      await tester.pump();
      await tester.tap(find.text('Minha compra (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adicionar mais ingressos'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_back).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_back).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sair e cancelar'));
      await tester.pumpAndSettle();
      expect(find.byType(DetalheEventoScreen), findsOneWidget);
      expect(find.text('Não foi possível cancelar a reserva.'), findsOneWidget);
    }, setorUnico: true, cancelamentoFalhou: true);
  });

  testWidgets('detalhe direto mostra total na linha do preço e quantidade', (tester) async {
    await executar(tester, (_) async {
      tester.view.physicalSize = const Size(800, 1000);
      await tester.pump();
      final unitario = find.byWidgetPredicate((widget) => widget is Text &&
        widget.textSpan?.toPlainText().contains(ValueFormatters.moeda(10) + ' (+' + ValueFormatters.moeda(2.99) + ')') == true);
      final aumentar = find.byTooltip('Aumentar quantidade');
      final total = find.text(ValueFormatters.moeda(12.99));
      await tester.ensureVisible(aumentar);
      await tester.tap(aumentar);
      await tester.pump();
      expect(unitario, findsOneWidget);
      expect(total, findsOneWidget);
      expect(find.text('Subtotal'), findsNothing);
      expect(tester.getCenter(unitario).dy, closeTo(tester.getCenter(aumentar).dy, 1));
      expect(tester.getCenter(total).dy, closeTo(tester.getCenter(aumentar).dy, 1));
      expect(tester.widget<Text>(total).style?.fontSize, 17);
      expect(find.text('5 ingressos por compra'), findsNothing);
      expect(find.text('Máximo de 5 ingressos por compra, considerando todos os setores.'), findsOneWidget);
      expect(tester.getCenter(find.text('Disponível')).dy, greaterThan(tester.getCenter(unitario).dy));
      await tester.tap(aumentar);
      await tester.pump();
      expect(find.text(ValueFormatters.moeda(25.98)), findsOneWidget);
    }, taxaMinima: 2.99, setorUnico: true);
  });

  testWidgets('preço, quantidade e total aparecem na mesma linha', (tester) async {
    await executar(tester, (_) async {
      tester.view.physicalSize = const Size(800, 1000);
      await tester.pump();
      final unitario = find.byWidgetPredicate((widget) => widget is Text &&
        widget.textSpan?.toPlainText().contains(ValueFormatters.moeda(10) + ' (+' + ValueFormatters.moeda(2.99) + ')') == true);
      final aumentar = find.byTooltip('Aumentar quantidade');
      final totalInicial = find.text(ValueFormatters.moeda(12.99));
      await tester.tap(aumentar);
      await tester.pump();
      expect(unitario, findsOneWidget);
      expect(totalInicial, findsOneWidget);
      expect(find.text('Subtotal'), findsNothing);
      expect(tester.getCenter(unitario).dy, closeTo(tester.getCenter(aumentar).dy, 1));
      expect(tester.getCenter(totalInicial).dy, closeTo(tester.getCenter(aumentar).dy, 1));
      expect(tester.getCenter(unitario).dx, lessThan(tester.getCenter(aumentar).dx));
      expect(tester.getCenter(totalInicial).dx, greaterThan(tester.getCenter(aumentar).dx));
      expect(find.text('5 ingressos por compra'), findsNothing);
      expect(find.text('Máximo de 5 ingressos por compra, considerando todos os setores.'), findsOneWidget);
      expect(tester.getCenter(find.text('Disponível')).dy, greaterThan(tester.getCenter(unitario).dy));
      await tester.tap(aumentar);
      await tester.pump();
      expect(find.text(ValueFormatters.moeda(25.98)), findsOneWidget);
    }, taxaMinima: 2.99);
  });

  testWidgets('setores mostram orientação e faixa de preços disponíveis', (tester) async {
    await executar(tester, (_) async {}, variasModalidades: true,
      verificarSetores: () {
        final pista = find.ancestor(of: find.text('Setor: Pista'), matching: find.byType(Card)).first;
        final vip = find.ancestor(of: find.text('Setor: VIP'), matching: find.byType(Card)).first;
        expect(find.text('Selecione um setor'), findsOneWidget);
        expect(find.descendant(of: pista, matching: find.text('Preços entre ' + ValueFormatters.moeda(5) + ' e ' + ValueFormatters.moeda(10))), findsOneWidget);
        expect(find.descendant(of: vip, matching: find.text('Preço: ' + ValueFormatters.moeda(10))), findsOneWidget);
        expect(find.textContaining('99,00'), findsNothing);
      });
  });

  testWidgets('compra e cortesia têm telas separadas', (tester) async {
    await executar(tester, (_) async {
      expect(find.text('Cortesia'), findsNothing);
      expect(find.text('Inteira adicional'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final resgatar = find.widgetWithText(FilledButton, 'Resgatar cortesia');
      await tester.ensureVisible(resgatar);
      await tester.tap(resgatar);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Setor: Pista'));
      await tester.pumpAndSettle();
      expect(find.text('Cortesia'), findsOneWidget);
      expect(find.text('Inteira adicional'), findsNothing);
      expect(find.textContaining('Minha compra ('), findsNothing);
      expect(find.text('Resgatar'), findsOneWidget);
    }, cortesia: true, variasModalidades: true, verificarSetores: () {});
  });

  testWidgets('faixa inclui cortesia disponível com valor zero', (tester) async {
    await executar(tester, (_) async {}, cortesia: true, variasModalidades: true,
      verificarSetores: () {
        final pista = find.ancestor(of: find.text('Setor: Pista'), matching: find.byType(Card)).first;
        expect(find.descendant(of: pista, matching: find.text('Preços entre ' + ValueFormatters.moeda(5) + ' e ' + ValueFormatters.moeda(10))), findsOneWidget);
        expect(find.descendant(of: pista, matching: find.text('Cortesia disponível')), findsOneWidget);
      });
  });

  testWidgets('aviso de cortesia aparece apenas no setor disponível', (tester) async {
    await executar(tester, (_) async {}, cortesia: true,
      cortesiaApenasPrimeiroSetor: true,
      verificarSetores: () {
        final setorPista = find.ancestor(of: find.text('Setor: Pista'), matching: find.byType(Card)).first;
        final setorVip = find.ancestor(of: find.text('Setor: VIP'), matching: find.byType(Card)).first;
        expect(find.descendant(of: setorPista, matching: find.text('Cortesia disponível')), findsOneWidget);
        expect(find.descendant(of: setorVip, matching: find.text('Cortesia disponível')), findsNothing);
      });
  });

  testWidgets('não exibe aviso de cortesia esgotada', (tester) async {
    await executar(tester, (_) async {}, cortesia: true,
      cortesiaEsgotada: true,
      verificarSetores: () => expect(find.text('Cortesia disponível'), findsNothing));
  });

  testWidgets('cortesia já resgatada desabilita o botão', (tester) async {
    await executar(tester, (requests) async {
      expect(find.text('Você já resgatou esta cortesia.'), findsOneWidget);
      expect(find.text('Cortesia já resgatada'), findsNothing);
      final botao = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Resgatar'));
      expect(botao.onPressed, isNull);
      expect(requests.where((r) => r.url.path.endsWith('/cortesia/status')), hasLength(1));
    }, cortesia: true, cortesiaJaResgatada: true);
  });

  testWidgets('falha ao consultar cortesia impede resgate e orienta atualizar', (tester) async {
    await executar(tester, (_) async {
      expect(find.text('Não foi possível verificar. Toque em Atualizar.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Resgatar')).onPressed, isNull);
    }, cortesia: true, falhaConsultaCortesia: true);
  });

  for (final largura in [320.0, 375.0]) {
  testWidgets('sessão expirada mostra opção de entrar novamente em $largura', (tester) async {
    await executar(tester, (_) async {
      expect(find.text('Sua sessão expirou. Entre novamente para resgatar a cortesia.'), findsOneWidget);
      expect(find.text('Não foi possível verificar. Toque em Atualizar.'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Resgatar')).onPressed, isNull);
      await tester.tap(find.widgetWithText(TextButton, 'Entrar novamente'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, cortesia: true, sessaoExpiradaCortesia: true, larguraTela: largura);
  });
  }

  testWidgets('visitante pode iniciar resgate e entrar na conta', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await executar(tester, (requests) async {
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Resgatar')).onPressed, isNotNull);
      expect(requests.where((r) => r.url.path.endsWith('/cortesia/status')), isEmpty);
    }, cortesia: true);
  });

  testWidgets('cortesia abre popup e resgata um CPF sem usar sacola', (tester) async {
    await executar(tester, (requests) async {
      expect(find.text('Resgatar'), findsOneWidget);
      await tester.tap(find.text('Resgatar'));
      await tester.pumpAndSettle();
      expect(find.text('Resgatar cortesia'), findsWidgets);
      final cancelar = tester.widget<TextButton>(find.widgetWithText(TextButton, 'Cancelar'));
      final resgatar = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Resgatar cortesia'));
      expect(cancelar.style!.foregroundColor!.resolve({}), Colors.red);
      expect(resgatar.style!.backgroundColor!.resolve({}), Colors.green.shade700);
      expect(find.text('Nome: Pessoa Teste'), findsOneWidget);
      expect(find.text('CPF: 123.456.789-09'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      final consultasLotes = requests.where((r) => r.url.path == '/eventos/10/lotes').length;
      await tester.tap(find.widgetWithText(FilledButton, 'Resgatar cortesia'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      final envio = requests.where((r) => r.url.path == '/reservas-ingressos/resgate-cortesia').single;
      final corpo = jsonDecode(envio.body) as Map<String, dynamic>;
      expect(corpo['quantidade'], 1);
      expect(corpo['participante']['cpf'], '12345678909');
      expect(requests.where((r) => r.url.path == '/reservas-ingressos/compra-evento'), isEmpty);
      expect(find.text('Ver carteira'), findsOneWidget);
      expect(find.byType(ConfetesCelebracao), findsOneWidget);
      expect(find.text('Resgate realizado com sucesso!'), findsOneWidget);
      expect(requests.where((r) => r.url.path == '/eventos/10/lotes'), hasLength(consultasLotes));
    }, cortesia: true);
  });

  testWidgets('cortesia solicita completar cadastro quando falta CPF', (tester) async {
    await executar(tester, (requests) async {
      await tester.tap(find.text('Resgatar'));
      await tester.pumpAndSettle();
      expect(find.text('Complete seu cadastro'), findsOneWidget);
      expect(find.text('Atualizar dados'), findsOneWidget);
      expect(find.text('Para resgatar a cortesia, informe seu CPF válido nos dados pessoais.'), findsOneWidget);
      final cancelar = tester.widget<TextButton>(find.widgetWithText(TextButton, 'Cancelar'));
      final atualizar = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Atualizar dados'));
      expect(cancelar.style!.foregroundColor!.resolve({}), Colors.red);
      expect(atualizar.style!.backgroundColor!.resolve({}), Colors.green.shade700);
      expect(requests.where((r) => r.url.path == '/reservas-ingressos/resgate-cortesia'), isEmpty);
    }, cortesia: true, perfilSemCpf: true);
  });

  testWidgets('cortesia pede somente o nome quando CPF já é válido', (tester) async {
    await executar(tester, (_) async {
      await tester.tap(find.text('Resgatar'));
      await tester.pumpAndSettle();
      expect(find.text('Para resgatar a cortesia, informe seu nome completo nos dados pessoais.'), findsOneWidget);
    }, cortesia: true, perfilSemNome: true);
  });

  testWidgets('cortesia pede nome e CPF quando ambos estão ausentes', (tester) async {
    await executar(tester, (_) async {
      await tester.tap(find.text('Resgatar'));
      await tester.pumpAndSettle();
      expect(find.text('Para resgatar a cortesia, informe seu nome e CPF válidos nos dados pessoais.'), findsOneWidget);
    }, cortesia: true, perfilSemNome: true, perfilSemCpf: true);
  });

  testWidgets('cortesia com preço incorreto abre resgate sem sacola', (tester) async {
    await executar(tester, (requests) async {
      expect(find.text('Limite de 1 ingresso por pessoa/CPF.'), findsOneWidget);
      expect(find.textContaining('ingressos restantes'), findsNothing);
      expect(find.text('Subtotal'), findsNothing);
      expect(find.text('Resgatar'), findsOneWidget);
      await tester.tap(find.text('Resgatar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Resgatar cortesia'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(requests.where((r) => r.url.path == '/reservas-ingressos/resgate-cortesia'), hasLength(1));
      expect(requests.where((r) => r.url.path == '/reservas-ingressos/compra-evento'), isEmpty);
      expect(find.text('Ver carteira'), findsOneWidget);
    }, cortesia: true, cortesiaComPrecoIncorreto: true);
  });

  for (final origem in [
    'pagamento',
    'pix Mercado Pago',
  ]) {
    final pix = origem.startsWith('pix');
    final provedor = origem == 'pix Asaas' ? 'ASAAS' : 'MERCADO_PAGO';
    for (final destino in ['Home', 'Carteira', 'Cora responde']) {
      testWidgets('$origem navega diretamente para $destino', (tester) async {
        await executar(tester, (_) async {
          if (origem != 'setor') {
            await selecionarEComprar(tester);
            expect(find.text('Conferir ingressos'), findsOneWidget);
            for (final item in [
              'Home',
              'Carteira',
              'Cora responde',
            ]) {
              expect(find.text(item), findsNothing);
            }
            expect(
              Navigator.of(
                tester.element(find.text('Conferir ingressos')),
                rootNavigator: true,
              ).canPop(),
              isFalse,
            );
          }
          if (origem == 'participantes' || origem == 'pagamento' || pix) {
            tester.view.physicalSize = const Size(800, 1000);
            await tester.pump();
            expect(find.byType(ParticipantesReservaScreen), findsOneWidget);
            for (final item in [
              'Home',
              'Carteira',
              'Cora responde',
            ]) {
              expect(find.text(item), findsNothing);
            }
            expect(
              Navigator.of(
                tester.element(find.byType(ParticipantesReservaScreen)),
                rootNavigator: true,
              ).canPop(),
              isFalse,
            );
          }
          if (origem == 'pagamento' || pix) {
            await tester.enterText(
              find.widgetWithText(TextField, 'Nome completo'),
              'Participante Teste',
            );
            await tester.enterText(
              find.widgetWithText(TextField, 'CPF'),
              '12345678909',
            );
            await tester.tap(find.text('Continuar para pagamento'));
            await tester.pumpAndSettle();
            expect(find.byType(EscolhaPagamentoScreen), findsOneWidget);
            for (final item in [
              'Home',
              'Carteira',
              'Cora responde',
            ]) {
              expect(find.text(item), findsOneWidget);
            }
            expect(
              Navigator.of(
                tester.element(find.byType(EscolhaPagamentoScreen)),
                rootNavigator: true,
              ).canPop(),
              isFalse,
            );
          }
          if (pix) {
            await tester.tap(find.text('Pix'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 500));
            await tester.pump();
            await tester.pumpAndSettle();
            expect(find.byType(PixPagamentoScreen), findsOneWidget);
            for (final item in [
              'Home',
              'Carteira',
              'Cora responde',
            ]) {
              expect(find.text(item), findsOneWidget);
            }
            expect(
              Navigator.of(
                tester.element(find.byType(PixPagamentoScreen)),
                rootNavigator: true,
              ).canPop(),
              isFalse,
            );
            tester.view.physicalSize = switch (destino) {
              'Home' => const Size(320, 568),
              'Carteira' => const Size(844, 390),
              _ => const Size(500, 900),
            };
            await tester.pump();
            final resumo = find.byType(ClubbarPageHeader);
            final qrCode = find.byType(QrImageView);
            final copiar = find.widgetWithText(
              ElevatedButton,
              'Copiar código PIX',
            );
            expect(tester.getRect(resumo).width, tester.view.physicalSize.width);
            await tester.scrollUntilVisible(qrCode, 160, scrollable: find.byType(Scrollable).first);
            expect(qrCode, findsOneWidget);
            await tester.scrollUntilVisible(copiar, 160, scrollable: find.byType(Scrollable).first);
            await tester.ensureVisible(copiar);
            await tester.pumpAndSettle();
            expect(copiar.hitTestable(), findsOneWidget);
            expect(tester.takeException(), isNull);
            // Os tamanhos reduzidos acima verificam o Pix; os destinos usam
            // o tamanho padrão deste teste de navegação.
            tester.view.physicalSize = const Size(500, 1000);
            await tester.pump();
          }
          await tester.tap(find.text(destino));
          // Home tem uma animação contínua; não esperamos todas as animações.
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump();
          expect(find.text('Setor: Pista'), findsNothing);
          expect(find.text('Conferir ingressos'), findsNothing);
          expect(find.byType(ParticipantesReservaScreen), findsNothing);
          expect(find.byType(EscolhaPagamentoScreen), findsNothing);
          expect(find.byType(PixPagamentoScreen), findsNothing);
          switch (destino) {
            case 'Home':
              expect(find.byType(HomeScreen), findsOneWidget);
            case 'Minha compra':
              expect(find.byType(CarrinhoScreen), findsOneWidget);
              expect(
                tester
                    .widget<CarrinhoScreen>(find.byType(CarrinhoScreen))
                    .loja
                    .id,
                5,
              );
            case 'Carteira':
              expect(find.byType(CarteiraScreen), findsOneWidget);
              expect(
                tester
                    .widget<CarteiraScreen>(find.byType(CarteiraScreen))
                    .lojaSelecionadaId,
                5,
              );
            case 'Cora responde':
              expect(find.byType(AtendimentoCoraScreen), findsOneWidget);
          }
        }, provedor: provedor);
      });
    }
  }

  for (final fluxo in [
    'retorno',
    'pix pago',
  ]) {
    final cortesia = fluxo.startsWith('cortesia');
    testWidgets('participantes continuam para $fluxo', (tester) async {
      var statusPagamento = 'PENDENTE';
      await executar(
        tester,
        (requests) async {
          tester.view.physicalSize = const Size(800, 1000);
          await tester.pump();
          await selecionarEComprar(tester);
          await tester.enterText(
            find.widgetWithText(TextField, 'Nome completo'),
            'Participante Teste',
          );
          await tester.enterText(
            find.widgetWithText(TextField, 'CPF'),
            '12345678909',
          );
          await tester.tap(
            find.text(
              cortesia ? 'Resgatar cortesia' : 'Continuar para pagamento',
            ),
          );
          await tester.pumpAndSettle();
          final envio = requests.singleWhere(
            (r) => r.method == 'PUT' && r.url.path.endsWith('/participantes'),
          );
          expect(jsonDecode(envio.body)['participantes'], [
            {'nome': 'Participante Teste', 'cpf': '12345678909'},
          ]);
          if (cortesia) {
            for (final item in [
              'Home',
              'Carteira',
              'Cora responde',
            ]) {
              expect(find.text(item), findsOneWidget);
            }
            expect(find.byType(PagamentoSucessoScreen), findsOneWidget);
            expect(find.text('Ver carteira'), findsOneWidget);
            expect(find.text('Festival'), findsOneWidget);
            expect(find.text('🎉'), findsOneWidget);
            expect(
              find.byType(ParticipantesReservaScreen, skipOffstage: false),
              findsNothing,
            );
            expect(
              find.byType(MainNavigationScreen, skipOffstage: false),
              findsOneWidget,
            );
            final destino = fluxo == 'cortesia'
                ? 'Voltar do sistema'
                : fluxo.substring('cortesia '.length);
            if (destino == 'Voltar do sistema') {
              await tester.binding.handlePopRoute();
            } else {
              await tester.tap(find.text(destino));
            }
            // Home tem animação contínua e Cora pode retornar à confirmação.
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 500));
            await tester.pump();
            expect(find.byType(PagamentoSucessoScreen), findsNothing);
            expect(
              find.byType(ParticipantesReservaScreen, skipOffstage: false),
              findsNothing,
            );
            expect(
              find.byType(MainNavigationScreen, skipOffstage: false),
              findsOneWidget,
            );
            switch (destino) {
              case 'Home':
              case 'Voltar do sistema':
                expect(find.byType(HomeScreen), findsOneWidget);
              case 'Minha compra':
                expect(find.byType(CarrinhoLojasScreen), findsOneWidget);
              case 'Carteira':
                expect(find.byType(CarteiraScreen), findsOneWidget);
              case 'Cora responde':
                expect(find.byType(AtendimentoCoraScreen), findsOneWidget);
              case 'Voltar para Casa':
                expect(find.byType(DetalheLojaScreen), findsOneWidget);
                expect(
                  tester
                      .widget<DetalheLojaScreen>(find.byType(DetalheLojaScreen))
                      .loja
                      .id,
                  5,
                );
            }
          } else {
            for (final item in [
              'Home',
              'Carteira',
              'Cora responde',
            ]) {
              expect(find.text(item), findsOneWidget);
            }
            expect(find.byType(EscolhaPagamentoScreen), findsOneWidget);
            expect(
              tester
                  .widget<EscolhaPagamentoScreen>(
                    find.byType(EscolhaPagamentoScreen),
                  )
                  .totalPagar,
              10,
            );
            await tester.tap(find.text('Pix'));
            // O botão mantém o indicador animado enquanto aguarda a confirmação.
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 500));
            await tester.pump();
            expect(find.text('Confirme o valor'), findsNothing);
            await tester.pumpAndSettle();
            expect(find.byType(PixPagamentoScreen), findsOneWidget);
            for (final item in [
              'Home',
              'Carteira',
              'Cora responde',
            ]) {
              expect(find.text(item), findsOneWidget);
            }
            expect(
              requests.where(
                (r) =>
                    r.method == 'POST' &&
                    r.url.path == '/reservas-ingressos/30/mercado-pago',
              ),
              hasLength(1),
            );
            if (fluxo == 'pix pago') {
              statusPagamento = 'PAGO';
              await tester.pump(const Duration(seconds: 3));
              await tester.pumpAndSettle();
              expect(find.byType(PagamentoSucessoScreen), findsOneWidget);
              expect(
                find.text('Ver carteira'),
                findsOneWidget,
              );
              expect(
                find.byType(PixPagamentoScreen, skipOffstage: false),
                findsNothing,
              );
              expect(
                find.byType(MainNavigationScreen, skipOffstage: false),
                findsOneWidget,
              );
              expect(find.text('Home'), findsOneWidget);
              expect(find.text('Carteira'), findsOneWidget);
              expect(find.text('Ver cardápio'), findsOneWidget);
              expect(find.text('Compra realizada com sucesso!'), findsOneWidget);
              return;
            }
            await tester.tap(find.byIcon(Icons.arrow_back));
            await tester.pumpAndSettle();
            expect(find.byType(EscolhaPagamentoScreen), findsOneWidget);
            expect(find.text('Home'), findsOneWidget);
            await tester.tap(find.byIcon(Icons.arrow_back));
            await tester.pumpAndSettle();
            expect(find.byType(ParticipantesReservaScreen), findsOneWidget);
            expect(find.text('Home'), findsNothing);
            expect(find.text('Participante Teste'), findsOneWidget);
            expect(find.text('12345678909'), findsOneWidget);
            await tester.tap(find.byIcon(Icons.arrow_back));
            await tester.pumpAndSettle();
            expect(find.text('Conferir ingressos'), findsNothing);
          }
          expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
        },
        cortesia: cortesia,
        statusPagamento: () => statusPagamento,
      );
    });
  }
}
