import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/escolha_pagamento_screen.dart';
import 'package:clubbar_cliente/services/api_service.dart';
import 'package:clubbar_cliente/services/auth_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Auth extends AuthStorage {
  @override
  Future<int?> obterClienteId() async => 1;
}

class _Api extends ApiService {
  bool conectada = false;

  @override
  Future<Map<String, dynamic>> consultarProvedorPagamentoLoja({required int lojaId}) async {
    if (!conectada) {
      throw Exception('A conta Mercado Pago do titular não está conectada para este estabelecimento.');
    }
    return {'provedor_pagamento': 'MERCADO_PAGO'};
  }

  @override
  Future<Map<String, dynamic>> cotarReservaMercadoPago({required int reservaId, required int clienteId, required String metodo}) async => {
    'ingressos': 10, 'conveniencia': 2.99, 'processamento': 0.2,
    'total': 13.19, 'percentual_conveniencia': 10,
  };

  @override
  Future<Map<String, dynamic>?> campanhaDoacaoVigente({required int lojaId, int? reservaIngressoId}) async => null;
}

void main() {
  testWidgets('conexão pendente não anuncia Asaas e permite tentar novamente', (tester) async {
    tester.view.physicalSize = const Size(500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _Api();
    await tester.pumpWidget(MaterialApp(home: EscolhaPagamentoScreen(
      loja: Loja.fromJson({'loja_id': 1, 'organizacao_id': 1, 'nmloja': 'Teste'}),
      totalProdutos: 0, totalIngressos: 10, reservaIngressoId: 2,
      apiService: api, authStorage: _Auth(),
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('precisa conectar a conta de recebimentos'), findsOneWidget);
    expect(find.textContaining('pelo Asaas'), findsNothing);
    expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Pix')).onPressed, isNull);
    expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Cartão de crédito')).onPressed, isNull);

    api.conectada = true;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.textContaining('pelo Mercado Pago'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Pix')).onPressed, isNotNull);
    expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Cartão de crédito')).onPressed, isNotNull);
  });
}
