import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/pix_pagamento_screen.dart';
import 'package:clubbar_cliente/services/api_service.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/screens/detalhe_loja/detalhe_loja_screen.dart';
import 'package:clubbar_cliente/widgets/clubbar_page_header.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

class _ApiIndisponivel extends ApiService {
  @override
  Future<Map<String, dynamic>> consultarPixPorPagamentoId({
    required String pagamentoId,
  }) async => throw Exception('Sem conexão');
}

class _ApiMercadoPago extends ApiService {
  int consultas = 0;
  int cancelamentos = 0;
  bool erroCancelamento = false;
  bool indisponivel = false;
  String status = 'PENDENTE';

  @override
  Future<void> cancelarPixMercadoPago({required String pagamentoId}) async {
    cancelamentos++;
    if (erroCancelamento) throw Exception('Cancelamento não confirmado');
  }

  @override
  Future<Map<String, dynamic>> consultarCheckoutMercadoPago({
    required String preferenceId,
  }) async {
    consultas++;
    if (indisponivel) throw Exception('Sem conexão');
    return {'status': status};
  }
}

class _ApiReservaMercadoPago extends _ApiMercadoPago {
  int consultasReserva = 0;
  bool reservaExpirada = false;

  @override
  Future<Map<String, dynamic>> consultarReserva({
    required int reservaId,
    required int clienteId,
  }) async {
    consultasReserva++;
    return {
      'status_pagamento': 'PENDENTE',
      'status': reservaExpirada ? 'EXPIRADA' : 'AGUARDANDO_PAGAMENTO',
    };
  }
}

Loja _lojaTeste() => Loja(
  id: 1,
  organizacaoId: 1,
  nome: 'Loja teste',
  endereco: '',
  bairro: '',
  cidade: '',
  imagemUrl: '',
  instagram: '',
  vrtaxaprod: 0,
  vrtaxaing: 0,
  dsestiloloja: '',
  nrtelloja: '',
  sgEstado: '',
);

Future<void> _abrirPixMercadoPago(
  WidgetTester tester,
  _ApiMercadoPago api, {
  required bool teste,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: PixPagamentoScreen(
        loja: _lojaTeste(),
        mercadoPago: true,
        pagamento: {
          'pagamento_id': 'pix-teste',
          'ambiente_teste': teste,
          'expiration_date': DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 30))
              .toIso8601String(),
          'pix_copia_cola': 'codigo-teste',
        },
        apiService: api,
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('QR Code e copiar aparecem sem rolagem em celular', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _abrirPixMercadoPago(tester, _ApiMercadoPago(), teste: false);
    final qr = find.byType(QrImageView);
    final copiar = find.widgetWithText(ElevatedButton, 'Copiar código PIX');
    expect(tester.getRect(qr).bottom, lessThanOrEqualTo(667));
    expect(tester.getRect(copiar).bottom, lessThanOrEqualTo(667));
    final adicionar = tester.getRect(find.text('Adicionar + itens'));
    final cancelar = tester.getRect(find.text('Cancelar compra'));
    expect(adicionar.top, lessThan(cancelar.bottom));
    expect(cancelar.top, lessThan(adicionar.bottom));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('seta voltar cancela o Pix e abre detalhes da loja', (
    tester,
  ) async {
    final api = _ApiMercadoPago();
    await _abrirPixMercadoPago(tester, api, teste: false);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();
    expect(api.cancelamentos, 1);
    expect(
      MainNavigationController.telaInterna.value,
      isA<DetalheLojaScreen>(),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    MainNavigationController.irParaHome();
  });

  testWidgets('falha ao voltar mantém o Pix aberto', (tester) async {
    final api = _ApiMercadoPago()..erroCancelamento = true;
    await _abrirPixMercadoPago(tester, api, teste: false);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();
    expect(api.cancelamentos, 1);
    expect(find.textContaining('Cancelamento não confirmado'), findsOneWidget);
    expect(find.byType(PixPagamentoScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('cancelar compra encerra Pix e abre detalhes da loja', (
    tester,
  ) async {
    final api = _ApiMercadoPago();
    await _abrirPixMercadoPago(tester, api, teste: false);
    await tester.tap(find.text('Cancelar compra'));
    await tester.pump();
    expect(api.cancelamentos, 1);
    expect(
      MainNavigationController.telaInterna.value,
      isA<DetalheLojaScreen>(),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    MainNavigationController.irParaHome();
  });

  testWidgets('falha ao cancelar compra mantém o Pix aberto', (tester) async {
    final api = _ApiMercadoPago()..erroCancelamento = true;
    await _abrirPixMercadoPago(tester, api, teste: false);
    await tester.tap(find.text('Cancelar compra'));
    await tester.pump();
    expect(api.cancelamentos, 1);
    expect(find.textContaining('Cancelamento não confirmado'), findsOneWidget);
    expect(find.byType(PixPagamentoScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('cancelamento confirmado abre o cardápio para adicionar itens', (
    tester,
  ) async {
    final api = _ApiMercadoPago();
    await _abrirPixMercadoPago(tester, api, teste: false);
    await tester.tap(find.text('Adicionar + itens'));
    await tester.pump();
    expect(api.cancelamentos, 1);
    expect(
      MainNavigationController.telaInterna.value,
      isA<ProdutosLojaScreen>(),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    MainNavigationController.irParaHome();
  });

  testWidgets('falha ao cancelar mantém o cliente na tela do Pix', (
    tester,
  ) async {
    final api = _ApiMercadoPago()..erroCancelamento = true;
    await _abrirPixMercadoPago(tester, api, teste: false);
    expect(find.text('Adicionar + itens'), findsOneWidget);
    await tester.tap(find.text('Adicionar + itens'));
    await tester.pump();
    expect(api.cancelamentos, 1);
    expect(find.textContaining('Cancelamento não confirmado'), findsOneWidget);
    expect(find.byType(PixPagamentoScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  test('barra muda de verde para amarelo e vermelho conforme o prazo', () {
    const prazo = Duration(minutes: 30);
    expect(corPrazoPix(const Duration(minutes: 20), prazo), Colors.green);
    expect(corPrazoPix(const Duration(minutes: 5), prazo), Colors.amber);
    expect(corPrazoPix(const Duration(minutes: 1), prazo), Colors.red);
    expect(
      corPrazoPix(const Duration(minutes: 4), const Duration(minutes: 5)),
      Colors.green,
    );
    expect(
      corPrazoPix(const Duration(minutes: 2), const Duration(minutes: 5)),
      Colors.amber,
    );
  });
  testWidgets('reserva expirada no Pix retorna resultado terminal', (
    tester,
  ) async {
    final api = _ApiReservaMercadoPago()..reservaExpirada = true;
    bool? resultado;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                resultado = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PixPagamentoScreen(
                      loja: _lojaTeste(),
                      mercadoPago: true,
                      reservaIngressoId: 2,
                      clienteId: 3,
                      apiService: api,
                      pagamento: {
                        'pagamento_id': 'reserva-pix',
                        'expiration_date': '2020-01-01T00:00:00Z',
                        'pix_copia_cola': 'codigo-teste',
                      },
                    ),
                  ),
                );
              },
              child: const Text('Abrir Pix'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir Pix'));
    await tester.pumpAndSettle();
    expect(find.text('O tempo para a compra expirou'), findsOneWidget);
    await tester.tap(find.text('VOLTAR'));
    await tester.pumpAndSettle();
    expect(resultado, true);
  });
  testWidgets('Pix ainda pendente ao fim do prazo não afirma que expirou', (
    tester,
  ) async {
    final api = _ApiMercadoPago();
    await tester.pumpWidget(
      MaterialApp(
        home: PixPagamentoScreen(
          loja: _lojaTeste(),
          mercadoPago: true,
          apiService: api,
          pagamento: {
            'pagamento_id': 'pix-teste',
            'expiration_date': '2020-01-01T00:00:00Z',
            'pix_copia_cola': 'codigo-teste',
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('O prazo do Pix expirou'), findsNothing);
    expect(
      find.textContaining(
        'a confirmação do pagamento ainda não foi verificada',
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Pix expirado mostra aviso e aguarda o cliente voltar', (
    tester,
  ) async {
    final api = _ApiMercadoPago()..status = 'EXPIRED';
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PixPagamentoScreen(
                    loja: _lojaTeste(),
                    mercadoPago: true,
                    apiService: api,
                    pagamento: {
                      'pagamento_id': 'pix-teste',
                      'expiration_date': '2020-01-01T00:00:00Z',
                      'pix_copia_cola': 'codigo-teste',
                    },
                  ),
                ),
              ),
              child: const Text('Abrir Pix'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir Pix'));
    await tester.pumpAndSettle();
    expect(find.text('O prazo do Pix expirou'), findsOneWidget);
    expect(find.byType(PixPagamentoScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('O prazo do Pix expirou'), findsOneWidget);
    await tester.tap(find.text('VOLTAR'));
    await tester.pumpAndSettle();
    expect(find.byType(PixPagamentoScreen), findsNothing);
    expect(find.text('Abrir Pix'), findsOneWidget);
  });
  testWidgets('Pix de ingresso consulta a reserva', (tester) async {
    final api = _ApiReservaMercadoPago();
    await tester.pumpWidget(
      MaterialApp(
        home: PixPagamentoScreen(
          loja: _lojaTeste(),
          mercadoPago: true,
          reservaIngressoId: 2,
          clienteId: 3,
          pagamento: {
            'pagamento_id': 'reserva-pix',
            'expiration_date': DateTime.now()
                .toUtc()
                .add(const Duration(minutes: 30))
                .toIso8601String(),
            'pix_copia_cola': 'codigo-teste',
          },
          apiService: api,
        ),
      ),
    );
    await tester.pump();
    expect(api.consultasReserva, greaterThan(0));
    expect(api.consultas, 0);
    expect(find.text('Pagamento iniciado'), findsNothing);
    expect(find.text('Aguardando pagamento'), findsNothing);
    expect(find.textContaining('QR Code Pix expira em'), findsOneWidget);
    expect(
      find.textContaining('Pague o Pix dentro do prazo exibido'),
      findsNothing,
    );
    expect(
      find.text(
        'Os ingressos serão confirmados após a aprovação do pagamento.',
      ),
      findsOneWidget,
    );
    final barra = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(barra.value, greaterThan(0.9));
    expect(barra.valueColor?.value, Colors.green);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('informa a limitação do sandbox e mantém o Pix pendente', (
    tester,
  ) async {
    final api = _ApiMercadoPago();
    await _abrirPixMercadoPago(tester, api, teste: true);
    expect(
      find.textContaining('Não use seu banco para pagá-lo.'),
      findsOneWidget,
    );
    final consultasAntes = api.consultas;
    final verificar = find.text('Verificar pagamento agora');
    await tester.scrollUntilVisible(
      verificar,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(verificar);
    await tester.pump();
    expect(api.consultas, greaterThan(consultasAntes));
    expect(find.textContaining('O Pix continua pendente.'), findsOneWidget);
    expect(find.byType(PixPagamentoScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final tamanho in [
    const Size(320, 568),
    const Size(500, 900),
    const Size(844, 390),
  ]) {
    testWidgets('consulta e copia Pix sem cortar conteúdo em $tamanho', (
      tester,
    ) async {
      tester.view.physicalSize = tamanho;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? textoCopiado;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          textoCopiado = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final api = _ApiMercadoPago();
      await _abrirPixMercadoPago(tester, api, teste: false);
      final resumo = find.byType(ClubbarPageHeader);
      final copiar = find.widgetWithText(ElevatedButton, 'Copiar código PIX');
      final posicaoResumo = tester.getRect(resumo);
      expect(posicaoResumo.left, 0);
      expect(posicaoResumo.width, tamanho.width);
      expect(tester.takeException(), isNull);
      expect(
        find.textContaining('Não use seu banco para pagá-lo.'),
        findsNothing,
      );
      final aviso = find.text(
        'A compra será confirmada após a aprovação do pagamento.',
      );
      await tester.scrollUntilVisible(
        aviso,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(aviso).bottom, lessThanOrEqualTo(tamanho.height));
      expect(tester.getRect(aviso).top, greaterThanOrEqualTo(0));
      final verificar = find.text('Verificar pagamento agora');
      await tester.scrollUntilVisible(
        verificar,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(verificar);
      await tester.pump();
      expect(find.textContaining('sem pagar novamente.'), findsOneWidget);
      expect(find.byType(PixPagamentoScreen), findsOneWidget);
      ScaffoldMessenger.of(tester.element(verificar)).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        copiar,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      expect(tester.getRect(copiar).bottom, lessThanOrEqualTo(tamanho.height));
      await tester.tap(copiar);
      await tester.pump();
      expect(textoCopiado, 'codigo-teste');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('falha na consulta manual não informa pagamento confirmado', (
    tester,
  ) async {
    final api = _ApiMercadoPago();
    await _abrirPixMercadoPago(tester, api, teste: false);
    api.indisponivel = true;
    final verificar = find.text('Verificar pagamento agora');
    await tester.scrollUntilVisible(
      verificar,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(verificar);
    await tester.pump();
    expect(
      find.textContaining('Não foi possível consultar o pagamento agora.'),
      findsOneWidget,
    );
    expect(find.byType(PixPagamentoScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('não informa expiração quando a verificação falha', (
    tester,
  ) async {
    final loja = Loja(
      id: 1,
      organizacaoId: 1,
      nome: 'Loja teste',
      endereco: '',
      bairro: '',
      cidade: '',
      imagemUrl: '',
      instagram: '',
      vrtaxaprod: 0,
      vrtaxaing: 0,
      dsestiloloja: '',
      nrtelloja: '',
      sgEstado: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PixPagamentoScreen(
          loja: loja,
          pagamento: {
            'pagamento_id': 'pix-teste',
            'expiration_date': '2020-01-01T00:00:00Z',
            'pix_copia_cola': 'codigo-teste',
          },
          apiService: _ApiIndisponivel(),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.textContaining(
        'a confirmação do pagamento ainda não foi verificada',
      ),
      findsOneWidget,
    );
    expect(find.text('Verificar pagamento agora'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
