import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../config/app_config.dart';
import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../../utils/horario_brasil.dart';
import '../../widgets/clubbar_app_bar.dart';
import 'card_historico_item.dart';
import 'compras_produtos_por_loja.dart';

class CortesiasResgatadasScreen extends StatefulWidget {
  const CortesiasResgatadasScreen({super.key, required this.lojaChave});
  final String lojaChave;
  @override
  State<CortesiasResgatadasScreen> createState() => _CortesiasResgatadasScreenState();
}

class _CortesiasResgatadasScreenState extends State<CortesiasResgatadasScreen> {
  late Future<List<Map<String, dynamic>>> _dados;

  @override
  void initState() { super.initState(); _dados = _carregar(); }

  Future<List<Map<String, dynamic>>> _carregar() async {
    final clienteId = await AuthStorage().obterClienteId();
    if (clienteId == null || clienteId == 0) throw Exception('Faça login novamente para consultar suas cortesias.');
    final compras = await ApiService().buscarCompras(clienteId: clienteId);
    return comprasDaLoja(compras, widget.lojaChave);
  }

  String _data(dynamic valor) {
    final texto = '${valor ?? ''}'.trim();
    if (RegExp(r'^\d{2}/\d{2}/\d{4}( \d{2}:\d{2})?$').hasMatch(texto)) {
      return texto;
    }
    final data = HorarioBrasil.deTextoBrasil(valor);
    return data == null ? '' : DateFormat('dd/MM/yyyy HH:mm').format(data);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF6F6F6),
    appBar: const ClubbarAppBar(titulo: 'Cortesias resgatadas', mostrarVoltar: true, mostrarSessao: false),
    body: FutureBuilder<List<Map<String, dynamic>>>(future: _dados, builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) {
        return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Não foi possível carregar suas cortesias.'),
        TextButton(onPressed: () => setState(() => _dados = _carregar()), child: const Text('Tentar novamente')),
        ]));
      }
      final registros = [for (final compra in snapshot.data ?? <Map<String, dynamic>>[])
        for (final item in (compra['itens'] as List? ?? []).whereType<Map>())
          if (item['eh_cortesia'] == true) (compra: compra, item: Map<String, dynamic>.from(item))];
      if (registros.isEmpty) return const Center(child: Text('Você ainda não possui cortesias resgatadas.'));
      return ListView.separated(padding: const EdgeInsets.all(16), itemCount: registros.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10), itemBuilder: (context, index) {
          final compra = registros[index].compra;
          final item = registros[index].item;
          final ingresso = item['idtipoproduto'] == 'I';
          final cancelado = '${item['sititvenda'] ?? ''}'.toUpperCase() == 'CANCELADO';
          final usado = '${item['identregaitvenda'] ?? ''}'.toUpperCase() == 'SIM' ||
              (!ingresso && '${item['idcontrolebar'] ?? ''}'.toUpperCase() == 'ENTREGUE');
          final status = cancelado ? 'Cancelada anteriormente' : usado ? (ingresso ? 'Utilizado' : 'Entregue') : (ingresso ? 'Não utilizado' : 'Não entregue');
          final foto = '${ingresso ? item['urlbannerevento'] ?? '' : item['urlfotoproduto'] ?? ''}'.trim();
          final url = foto.startsWith('http') ? foto : '${AppConfig.apiBaseUrl}$foto';
          final dataResgate = _data(compra['dtcriacao']);
          return CardHistoricoItem(
            imagem: foto.isEmpty
                ? Icon(
                    ingresso ? Icons.confirmation_number_outlined : Icons.local_drink_outlined,
                    color: Colors.green,
                  )
                : Image.network(
                    url,
                    fit: ingresso ? BoxFit.cover : BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(Icons.card_giftcard_outlined),
                  ),
            titulo: '${item['nmproduto'] ?? 'Cortesia'}',
            resumo: [
              Text('${compra['nmloja'] ?? 'Estabelecimento'}'),
              if (dataResgate.isNotEmpty) Text('Resgatado em: $dataResgate'),
            ],
            detalhes: [
              if (ingresso && '${item['nmsetor'] ?? ''}'.isNotEmpty) Text('Setor: ${item['nmsetor']}'),
              if (ingresso && '${item['nmparticipante'] ?? ''}'.isNotEmpty) Text('Participante: ${item['nmparticipante']}'),
              if (ingresso && _data(item['dtinicioevento']).isNotEmpty) Text('Evento: ${_data(item['dtinicioevento'])}'),
              if (!ingresso && _data(item['dtvalidade']).isNotEmpty) Text('Válido até: ${_data(item['dtvalidade'])}'),
              const SizedBox(height: 6),
              Text('${ingresso ? 'Ingresso' : 'Produto'} • $status', style: TextStyle(color: cancelado ? Colors.grey : usado ? Colors.green.shade700 : Colors.orange.shade800, fontWeight: FontWeight.w700)),
            ],
          );
        });
    }),
  );
}
