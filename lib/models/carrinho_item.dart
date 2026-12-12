import '../services/api_service.dart';

class ItemCarrinho {
  final int itCarrinhoId;
  final int produtoId;
  final int? cardapioItemId;
  final int? campanhaId;
  final int? grupoItemId;
  final int? beneficioResgateId;
  final String? tipoCampanha;
  final String? nomeBrinde;
  final int? produtoBrindeId;
  final int? quantidadePacote;
  final double? valorPacote;
  final String nome;
  final String observacao;
  final String fotoUrl;
  final int quantidade;

  final double valorEconomia;
  final double precoOriginal;
  final double precoFinal;
  final bool descontoAtivo;
  final String tipodesconto;
  final double vrdesconto;
  final String idtipoproduto;
  final String nmparticipante;
  final String cpfparticipante;

  ItemCarrinho({
    required this.itCarrinhoId,
    required this.produtoId,
    this.cardapioItemId,
    this.campanhaId,
    this.grupoItemId,
    this.beneficioResgateId,
    this.tipoCampanha,
    this.nomeBrinde,
    this.produtoBrindeId,
    this.quantidadePacote,
    this.valorPacote,
    required this.nome,
    required this.observacao,
    required this.fotoUrl,
    required this.quantidade,
    this.valorEconomia = 0,
    required this.precoOriginal,
    required this.precoFinal,
    required this.descontoAtivo,
    required this.tipodesconto,
    required this.vrdesconto,
    required this.idtipoproduto,
    required this.nmparticipante,
    required this.cpfparticipante,
  });

  factory ItemCarrinho.fromJson(Map<String, dynamic> json) {
    return ItemCarrinho(
      itCarrinhoId: _toInt(json['itcarrinho_id']),
      produtoId: _toInt(json['produto_id']),
      cardapioItemId: json['cardapioitem_id'] == null
          ? null
          : _toInt(json['cardapioitem_id']),
      campanhaId: json['campanha_id'] == null
          ? null
          : _toInt(json['campanha_id']),
      grupoItemId: json['grupoitem_id'] == null ? null : _toInt(json['grupoitem_id']),
      beneficioResgateId: json['beneficio_resgate_id'] == null ? null : _toInt(json['beneficio_resgate_id']),
      tipoCampanha: json['tipo_campanha']?.toString(),
      nomeBrinde: json['nmproduto_brinde']?.toString(),
      produtoBrindeId: json['produto_brinde_id'] == null ? null : _toInt(json['produto_brinde_id']),
      quantidadePacote: json['qtitenspacote'] == null
          ? null
          : _toInt(json['qtitenspacote']),
      valorPacote: json['vrpacote'] == null
          ? null
          : _toDouble(json['vrpacote']),
      nome: (json['nmproduto'] ?? '').toString(),
      observacao: (json['observacao'] ?? json['dsobsitcar'] ?? '').toString(),
      fotoUrl: _buildUrl((json['urlfotoproduto'] ?? '').toString()),
      quantidade: _toInt(json['qt'], fallback: 1),
      valorEconomia: _toDouble(json['valor_economia']),
      precoOriginal: _toDouble(json['vrprecoprod']),
      precoFinal: _toDouble(json['vrprecofinal'] ?? json['vrprecoprod']),
      descontoAtivo: json['descontoativo'] == true,
      tipodesconto: (json['tipodesconto'] ?? 'NENHUM').toString(),
      vrdesconto: _toDouble(json['vrdesconto']),
      idtipoproduto: (json['idtipoproduto'] ?? 'P').toString(),
      nmparticipante: (json['nmparticipante'] ?? '').toString(),
      cpfparticipante: (json['cpfparticipante'] ?? '').toString(),
    );
  }

  static String _buildUrl(String url) {
    final texto = url.trim();

    if (texto.isEmpty) return '';
    if (texto.startsWith('http')) return texto;

    return '${ApiService.baseUrl}${texto.startsWith('/') ? '' : '/'}$texto';
  }

  static int _toInt(dynamic valor, {int fallback = 0}) {
    if (valor is int) return valor;
    return int.tryParse(valor.toString()) ?? fallback;
  }

  static double _toDouble(dynamic valor) {
    if (valor is double) return valor;
    if (valor is int) return valor.toDouble();
    return double.tryParse(valor.toString()) ?? 0;
  }
}
