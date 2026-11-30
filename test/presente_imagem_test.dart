import 'package:clubbar_cliente/utils/presente_image_generator.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final tipo in ['P', 'I']) {
    testWidgets('gera imagem de presente com QR para $tipo', (tester) async {
      await tester.runAsync(() async {
      final dados = await PresenteImageGenerator.gerar(
        tipo: tipo,
        nomeItem: tipo == 'P' ? 'Chá gelado' : 'Evento',
        nomeLoja: 'Copo a Copo',
        nomeRemetente: 'Trícia Murad Abreu',
        imagemUrl: '',
        dadosQr: 'CLUBBAR-${tipo == 'P' ? 'PRODUTO' : 'INGRESSO'}:teste',
        validade: '28/02/2027',
        nomeParticipante: tipo == 'I' ? 'Participante' : '',
        cpfParticipante: tipo == 'I' ? '123.456.789-00' : '',
      );
      expect(dados, isNotNull);
      final imagem = await decodeImageFromList(dados!);
      expect(imagem.width, 1080);
      expect(imagem.height, 1520);
      imagem.dispose();
      });
    });
  }
}
