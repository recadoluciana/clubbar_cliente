import '../utils/horario_brasil.dart';

class AtracaoEvento {
  final int id;
  final String nome;
  final String imagemUrl;
  final List<String> estilos;

  const AtracaoEvento({
    required this.id,
    required this.nome,
    this.imagemUrl = '',
    this.estilos = const [],
  });

  factory AtracaoEvento.fromJson(Map<String, dynamic> json) {
    return AtracaoEvento(
      id: Evento._toInt(json['atracao_id'] ?? json['id'] ?? 0),
      nome: (json['nmatracao'] ?? json['nome'] ?? '').toString().trim(),
      imagemUrl: (json['urlbanneratracao'] ?? json['imagem_url'] ?? '')
          .toString()
          .trim(),
      estilos: (json['estilos'] as List? ?? const [])
          .map(
            (estilo) => estilo is Map
                ? (estilo['nmestilomusical'] ?? '').toString().trim()
                : estilo.toString().trim(),
          )
          .where((estilo) => estilo.isNotEmpty)
          .toList(growable: false),
    );
  }

  AtracaoEvento comImagemUrl(String url) =>
      AtracaoEvento(id: id, nome: nome, imagemUrl: url, estilos: estilos);
}

class Evento {
  final int id;
  final String titulo;
  final String data;
  final String local;
  final String bannerUrl;
  final String audioUrl;
  final String narracaoUrl;

  // 🔥 NOVOS CAMPOS IMPORTANTES
  final int lojaId;
  final int organizacaoId;
  final String nomeLoja;
  final String logoLojaUrl;
  final int totalVendasLoja;
  final List<AtracaoEvento> atracoes;

  Evento({
    required this.id,
    required this.titulo,
    required this.data,
    required this.local,
    required this.bannerUrl,
    this.audioUrl = '',
    this.narracaoUrl = '',
    required this.lojaId,
    required this.organizacaoId,
    required this.nomeLoja,
    this.logoLojaUrl = '',
    this.totalVendasLoja = 0,
    this.atracoes = const [],
  });

  bool get jaIniciado {
    final inicio = HorarioBrasil.deTextoBrasil(data);
    if (inicio == null) return false;
    return !HorarioBrasil.agora().isBefore(inicio);
  }

  factory Evento.fromJson(Map<String, dynamic> json) {
    return Evento(
      id: _toInt(json['evento_id'] ?? json['id'] ?? 0),
      titulo: (json['nmtituloevento'] ?? 'Evento').toString(),
      data: (json['dtinicioevento'] ?? json['data'] ?? '').toString(),
      local: (json['nmlocalevento'] ?? json['nmloja'] ?? '').toString(),
      bannerUrl: (json['urlbannerevento'] ?? '').toString().trim(),
      audioUrl: (json['urlaudioevento'] ?? '').toString().trim(),
      narracaoUrl: (json['urlnarracaoevento'] ?? '').toString().trim(),

      // 🔥 AQUI ESTÁ A CORREÇÃO PRINCIPAL
      lojaId: _toInt(json['loja_id'] ?? 0),
      organizacaoId: _toInt(json['organizacao_id'] ?? 0),
      nomeLoja: (json['nmloja'] ?? '').toString(),
      logoLojaUrl: (json['urllogoloja'] ?? '').toString().trim(),
      totalVendasLoja: _toInt(json['total_vendas_loja'] ?? 0),
      atracoes: (json['atracoes'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) => AtracaoEvento.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
    );
  }

  static int _toInt(dynamic valor) {
    if (valor is int) return valor;
    return int.tryParse(valor.toString()) ?? 0;
  }
}
