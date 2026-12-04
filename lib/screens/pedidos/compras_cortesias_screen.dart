import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../config/app_config.dart';
import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../../utils/horario_brasil.dart';
import '../../widgets/clubbar_app_bar.dart';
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
          return Card(color: Colors.white, surfaceTintColor: Colors.transparent, elevation: 2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(width: 62, height: 62,
              child: foto.isEmpty ? Icon(ingresso ? Icons.confirmation_number_outlined : Icons.local_drink_outlined, color: Colors.green) : Image.network(url, fit: ingresso ? BoxFit.cover : BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.card_giftcard_outlined)))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${item['nmproduto'] ?? 'Cortesia'}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              Text('${compra['nmloja'] ?? 'Estabelecimento'}'),
              if (_data(compra['dtcriacao']).isNotEmpty) Text('Resgatado em: ${_data(compra['dtcriacao'])}'),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: LayoutBuilder(builder: (context, constraints) => Row(
                  children: List.generate((constraints.maxWidth / 7).floor(), (_) =>
                    Container(width: 4, height: 1, margin: const EdgeInsets.only(right: 3), color: Colors.grey.shade400)),
                )),
              ),
              if (ingresso && '${item['nmsetor'] ?? ''}'.isNotEmpty) Text('Setor: ${item['nmsetor']}'),
              if (ingresso && '${item['nmparticipante'] ?? ''}'.isNotEmpty) Text('Participante: ${item['nmparticipante']}'),
              if (ingresso && _data(item['dtinicioevento']).isNotEmpty) Text('Evento: ${_data(item['dtinicioevento'])}'),
              if (!ingresso && _data(item['dtvalidade']).isNotEmpty) Text('Válido até: ${_data(item['dtvalidade'])}'),
              const SizedBox(height: 6),
              Text('${ingresso ? 'Ingresso' : 'Produto'} • $status', style: TextStyle(color: cancelado ? Colors.grey : usado ? Colors.green.shade700 : Colors.orange.shade800, fontWeight: FontWeight.w700)),
            ])),
          ])));
        });
    }),
  );
}
