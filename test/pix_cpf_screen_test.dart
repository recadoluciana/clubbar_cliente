import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/pagamento/pix_cpf_screen.dart';
import 'package:clubbar_cliente/services/api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _ApiCpfComErro extends ApiService {
  int tentativas = 0;

  @override
  Future<Map<String, dynamic>> buscarMeuPerfil() async => {'nmcliente': 'Cliente Teste'};

  @override
  Future<void> atualizarMeuPerfil({
    required String nome, String? telefone, required String cpf, String? endereco,
    String? numero, String? complemento, String? bairro, String? cep,
    String? cidade, String? uf, int? idCidadeIbge,
  }) async {
    tentativas++;
    throw Exception('Não foi possível salvar o CPF');
  }
}

void main() {
  testWidgets('falha ao salvar mantém o formulário e permite tentar novamente', (tester) async {
    final api = _ApiCpfComErro();
    final loja = Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Loja teste'});
    await tester.pumpWidget(MaterialApp(home: PixCpfScreen(loja: loja, apiService: api)));
    await tester.enterText(find.byType(TextFormField), '52998224725');
    await tester.tap(find.text('Gerar Pix'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Não foi possível salvar o CPF'), findsOneWidget);
    expect(find.text('Gerar Pix'), findsOneWidget);
    expect(api.tentativas, 1);
  });
}
