import 'dart:convert';

import 'package:clubbar_cliente/services/api_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('envia a sessão nas operações de carrinho e cashback', () async {
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, (_) async => 'token-teste');
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null));
    final caminhos = <String>[];
    final client = MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer token-teste');
      caminhos.add(request.url.path);
      final resposta = request.url.path.endsWith('qtde_itens_geral')
          ? {'qt_total': 0} : <String, dynamic>{};
      return http.Response(jsonEncode(resposta), 200);
    });
    await http.runWithClient(() async {
      final api = ApiService();
      await api.adicionarAoCarrinho(clienteId: 1, organizacaoId: 1, lojaId: 2, produtoId: 3);
      await api.buscarCarrinho(clienteId: 1, organizacaoId: 1, lojaId: 2);
      await api.removerItemCarrinho(carrinhoId: 1, produtoId: 3, observacao: '');
      await api.buscarQuantidadeCarrinho(clienteId: 1);
      await api.cashbackDisponivel(clienteId: 1, lojaId: 2, totalCompra: 10);
      await api.resumoCashback(clienteId: 1, lojaId: 2);
    }, () => client);
    expect(caminhos, hasLength(6));
  });
}
