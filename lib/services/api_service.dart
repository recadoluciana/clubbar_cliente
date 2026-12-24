import 'dart:convert';

import 'http_with_timeout.dart' as http;

import 'auth_storage.dart';

import '../models/auth_response.dart';
import '../models/evento.dart';
import '../models/loja.dart';
import '../models/loja_horario.dart';
import '../models/categoria.dart';
import '../models/produto.dart';
import '../models/carteira_item.dart';
import '../models/evento_detalhe.dart';
import '../models/evento_lote.dart';

import 'package:clubbar_cliente/config/app_config.dart';

typedef ResultadoGiro = ({int resgateId, int percentual});
typedef CartaoSalvoPerfil = ({String id, String finalCartao});

class SessaoCortesiaExpirada implements Exception {
  const SessaoCortesiaExpirada();
}

class EmailNaoConfirmadoParaSalvarCartao implements Exception {
  const EmailNaoConfirmadoParaSalvarCartao();

  static const mensagem = 'Confirme seu e-mail antes de salvar um cartão.';

  @override
  String toString() => mensagem;
}

class ApiService {
  static final String baseUrl = AppConfig.apiBaseUrl;

  String _mensagemDeCompra(String mensagem) {
    final texto = mensagem.toLowerCase();
    if (texto == 'carrinho vazio' || texto == 'carrinho sem itens') {
      return 'Você ainda não selecionou produtos.';
    }
    if (texto.startsWith('carrinho inválido') ||
        texto.startsWith('carrinho invalido') ||
        texto.startsWith('carrinho não encontrado') ||
        texto.startsWith('carrinho nao encontrado')) {
      return 'Não foi possível localizar sua compra. Atualize a tela e tente novamente.';
    }
    return mensagem
        .replaceAll(RegExp('no carrinho', caseSensitive: false), 'na compra')
        .replaceAll(RegExp('do carrinho', caseSensitive: false), 'da compra')
        .replaceAll(RegExp('ao carrinho', caseSensitive: false), 'à compra')
        .replaceAll(RegExp('este carrinho', caseSensitive: false), 'Esta compra')
        .replaceAll(RegExp('carrinho', caseSensitive: false), 'compra');
  }

  bool erroDeSessao(Object erro) {
    final texto = erro.toString().toLowerCase();
    return texto.contains('token inválido') ||
        texto.contains('token expirado') ||
        texto.contains('sessão expirada') ||
        texto.contains('sessão encerrada') ||
        texto.contains('não autenticado') ||
        texto.contains('unauthorized');
  }

  String mensagemErroAmigavel(Object e) {
    final texto = e.toString();

    final textoLower = texto.toLowerCase();

    if (erroDeSessao(e)) {
      return 'Sua sessão terminou. Entre novamente para continuar.';
    }

    // O valor monetário pode conter "500"; preserve esta mensagem da API.
    if (textoLower.contains('saldo de cashback insuficiente')) {
      return texto.startsWith('Exception: ')
          ? texto.replaceFirst('Exception: ', '')
          : texto;
    }

    if (textoLower.contains('socketexception') ||
        textoLower.contains('failed host lookup') ||
        textoLower.contains('connection refused')) {
      return 'Sem conexão com a internet ou servidor indisponível.';
    }

    if (textoLower.contains('timeout')) {
      return 'O servidor demorou para responder. Tente novamente.';
    }

    if (textoLower.contains('502') ||
        textoLower.contains('503') ||
        textoLower.contains('500')) {
      return 'Sistema em atualização. Tente novamente em instantes.';
    }

    if (textoLower.contains('valor mínimo para pagamento')) {
      return 'Para seguir com o pagamento, adicione mais itens ao pedido até atingir R\$ 5,00.';
    }

    // Preserva a mensagem amigável enviada pela API
    if (texto.startsWith('Exception: ')) {
      return texto.replaceFirst('Exception: ', '');
    }

    return texto;
  }

  String _extrairMensagemHttp(http.Response response) {
    try {
      final data = jsonDecode(response.body);

      if (data is Map) {
        final detail = data['detail'];
        if (detail is String && detail.trim().isNotEmpty) {
          if (detail.toLowerCase().contains(
            'produto de ingresso do lote não encontrado',
          )) {
            return 'Não foi possível preparar este ingresso. Atualize a tela e tente novamente.';
          }
          return _mensagemDeCompra(detail);
        }

        if (detail is Map) {
          final errors = detail['errors'];
          if (errors is List) {
            final mensagens = errors
                .whereType<Map>()
                .map((erro) => erro['description']?.toString().trim() ?? '')
                .where((mensagem) => mensagem.isNotEmpty)
                .toList();
            if (mensagens.isNotEmpty) return mensagens.join('\n');
          }
        }

        final message = data['message'];
        if (message is String && message.trim().isNotEmpty) {
          return message;
        }

        final mensagem = data['mensagem'];
        if (mensagem is String && mensagem.trim().isNotEmpty) {
          return mensagem;
        }
      }
    } catch (_) {}

    switch (response.statusCode) {
      case 500:
      case 502:
      case 503:
        return 'Sistema em atualização. Tente novamente em instantes.';
      case 401:
        return 'Sessão expirada. Faça login novamente.';
      case 404:
        return 'Recurso não encontrado.';
      default:
        return 'Erro na comunicação com o servidor.';
    }
  }

  String montarUrlCartaoWeb({
    required int clienteId,
    required int organizacaoId,
    required int lojaId,
  }) {
    return '$baseUrl/pagamentos/cartao-web'
        '?cliente_id=$clienteId'
        '&organizacao_id=$organizacaoId'
        '&loja_id=$lojaId';
  }

  Future<Map<String, String>> _headersAutenticado() async {
    final token = await AuthStorage().obterToken();

    if (token == null || token.isEmpty) {
      throw Exception('Usuário não autenticado');
    }

    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  // ===============================
  // LOGIN
  // ===============================
  Future<AuthResponse> login({
    required String email,
    required String senha,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'senha': senha}),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);
        return AuthResponse.fromJson(data);
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  /// Obtém o Client ID público do Google em tempo de execução.
  ///
  /// Em builds web, variáveis do Railway não viram `--dart-define`; por isso
  /// esta configuração vem da API, que expõe apenas o identificador público.
  Future<String?> obterGoogleOAuthClientId() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/auth/social-config'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode != 200) return null;

      final dados = jsonDecode(utf8.decode(response.bodyBytes));
      if (dados is! Map<String, dynamic>) return null;

      final clientId = dados['google_client_id']?.toString().trim();
      return clientId == null || clientId.isEmpty ? null : clientId;
    } catch (_) {
      return null;
    }
  }

  Future<AuthResponse> loginSocial({
    required String provedor,
    String? idToken,
    String? accessToken,
    String? authorizationCode,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/login-social'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'provedor': provedor,
          ...?(idToken == null ? null : <String, dynamic>{'id_token': idToken}),
          ...?(accessToken == null
              ? null
              : <String, dynamic>{'access_token': accessToken}),
          ...?(authorizationCode == null
              ? null
              : <String, dynamic>{'authorization_code': authorizationCode}),
        }),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final corpo = utf8.decode(response.bodyBytes).trim();
        if (corpo.isEmpty) {
          throw Exception('A autenticação não retornou os dados da conta.');
        }

        try {
          return AuthResponse.fromJson(jsonDecode(corpo));
        } on FormatException {
          throw Exception(
            'Não foi possível validar os dados da conta. Tente entrar novamente.',
          );
        }
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  // ===============================
  // LOJAS
  // ===============================
  Future<List<Loja>> buscarLojas() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/lojas/listar_todas_ativas'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);

        if (data is List) {
          return data.map((e) => Loja.fromJson(e)).toList();
        }

        if (data is Map && data['items'] is List) {
          return (data['items'] as List).map((e) => Loja.fromJson(e)).toList();
        }

        return [];
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  // ===============================
  // EVENTOS
  // ===============================
  Future<List<Evento>> buscarEventos() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/eventos/proximos'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);

        List<Evento> eventos = [];

        if (data is List) {
          eventos = data.map((e) => Evento.fromJson(e)).toList();
        } else if (data is Map && data['items'] is List) {
          eventos = (data['items'] as List)
              .map((e) => Evento.fromJson(e))
              .toList();
        }

        return eventos.map((evento) {
          final banner = evento.bannerUrl.startsWith('http')
              ? evento.bannerUrl
              : '$baseUrl${evento.bannerUrl}';
          final logoLoja = evento.logoLojaUrl.isEmpty
              ? ''
              : evento.logoLojaUrl.startsWith('http')
              ? evento.logoLojaUrl
              : '$baseUrl${evento.logoLojaUrl}';
          final atracoes = evento.atracoes.map((atracao) {
            var imagem = atracao.imagemUrl;
            if (imagem.isNotEmpty && !imagem.startsWith('http')) {
              imagem = '$baseUrl$imagem';
            }
            if (imagem.startsWith('http://')) {
              imagem = imagem.replaceFirst('http://', 'https://');
            }
            return atracao.comImagemUrl(imagem);
          }).toList();

          return Evento(
            id: evento.id,
            titulo: evento.titulo,
            data: evento.data,
            local: evento.local,
            bannerUrl: banner,
            audioUrl: evento.audioUrl.isEmpty || evento.audioUrl.startsWith('http')
                ? evento.audioUrl
                : '$baseUrl${evento.audioUrl}',
            narracaoUrl: evento.narracaoUrl.isEmpty || evento.narracaoUrl.startsWith('http')
                ? evento.narracaoUrl
                : '$baseUrl${evento.narracaoUrl}',
            lojaId: evento.lojaId,
            organizacaoId: evento.organizacaoId,
            nomeLoja: evento.nomeLoja,
            logoLojaUrl: logoLoja,
            totalVendasLoja: evento.totalVendasLoja,
            atracoes: atracoes,
          );
        }).toList();
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  // ===============================
  // CARTEIRA
  // ===============================
  Future<List<CarteiraItem>> buscarCarteira({
    required int clienteId,
    required int lojaId,
  }) async {
    try {
      final response = await http.get(
        Uri.parse(
          '$baseUrl/entregas/pendentes?cliente_id=$clienteId&loja_id=$lojaId',
        ),
        headers: await _headersAutenticado(),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);

        if (data is List) {
          return data.map((e) => CarteiraItem.fromJson(e)).toList();
        }

        if (data is Map && data['items'] is List) {
          return (data['items'] as List)
              .map((e) => CarteiraItem.fromJson(e))
              .toList();
        }

        return [];
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  // ===============================
  // CATEGORIAS
  // ===============================
  Future<Map<String, dynamic>> buscarCardapioPublicado(
    int lojaId, {
    bool somenteDisponibilidade = false,
    int? eventoId,
  }) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/lojas/$lojaId/cardapio-publicado').replace(queryParameters: {
          if (somenteDisponibilidade) 'somente_disponibilidade': 'true',
          if (eventoId != null) 'evento_id': '$eventoId',
        }),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);
        return data is Map<String, dynamic>
            ? data
            : Map<String, dynamic>.from(data as Map);
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<List<Categoria>> buscarCategoriasPorLoja(int lojaId) async {
    try {
      final data = await buscarCardapioPublicado(lojaId);
      if (data['categorias'] is List) {
        return (data['categorias'] as List)
            .map((e) => Categoria.fromJson(e))
            .toList();
      }
      return [];
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  // ===============================
  // PRODUTOS
  // ===============================
  Future<List<Produto>> buscarProdutosPorLoja(int lojaId) async {
    try {
      final data = await buscarCardapioPublicado(lojaId);
      if (data['categorias'] is List) {
        return (data['categorias'] as List)
            .expand((categoria) => (categoria['itens'] as List? ?? const []))
            .map((e) => Produto.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      return [];
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<List<Produto>> buscarProdutosMaisVendidos({int limite = 10}) async {
    try {
      final uri = Uri.parse('$baseUrl/produtos/mais-vendidos')
          .replace(queryParameters: {'limite': limite.toString()});
      final response = await http.get(
        uri,
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);
        if (data is List) {
          return data.map((e) => Produto.fromJson(e)).toList();
        }
        return [];
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<ResultadoGiro> sortearProduto({
    required int campanhaId,
    required int clienteId,
    required int lojaId,
    required int produtoId,
    required int cardapioItemId,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/beneficios-produtos/$campanhaId/sortear'),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'cliente_id': clienteId,
        'loja_id': lojaId,
        'produto_id': produtoId,
        'cardapioitem_id': cardapioItemId,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(response));
    }
    final dados = jsonDecode(response.body);
    final percentual = dados['percentual_desconto'];
    if (percentual is! int || !const [0, 10, 20].contains(percentual)) {
      throw const FormatException('Resultado da roleta inválido.');
    }
    return (resgateId: dados['resgate_id'] as int, percentual: percentual);
  }

  Future<void> confirmarGiro({
    required int campanhaId,
    required int resgateId,
    required int clienteId,
    required int lojaId,
    required int produtoId,
    required int cardapioItemId,
    required int precoCentavos,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/beneficios-produtos/$campanhaId/premios/$resgateId/confirmar'),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'cliente_id': clienteId,
        'loja_id': lojaId,
        'produto_id': produtoId,
        'cardapioitem_id': cardapioItemId,
        'preco_confirmado': (precoCentavos / 100).toStringAsFixed(2),
      }),
    );
    if (response.statusCode != 200) throw Exception(_extrairMensagemHttp(response));
  }

  Future<void> dispensarGiro(int campanhaId, int resgateId, int clienteId) async {
    final response = await http.post(
      Uri.parse('$baseUrl/beneficios-produtos/$campanhaId/premios/$resgateId/dispensar'),
      headers: await _headersAutenticado(),
      body: jsonEncode({'cliente_id': clienteId}),
    );
    if (response.statusCode != 200) throw Exception(_extrairMensagemHttp(response));
  }

  Future<void> adicionarAoCarrinho({
    required int clienteId,
    required int organizacaoId,
    required int lojaId,
    int? produtoId,
    int? cardapioItemId,
    int? loteId,
    String idtipoproduto = 'P',
    int quantidade = 1,
    String? observacao,
    String? nmparticipante,
    String? cpfparticipante,
    int? beneficioResgateId,
    int? campanhaId,
    int? grupoItemId,
    bool ignorarBeneficioAutomatico = false,
    bool precoNormal = false,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/carrinho/adicionar'),
        headers: await _headersAutenticado(),
        body: jsonEncode({
          'cliente_id': clienteId,
          'organizacao_id': organizacaoId,
          'loja_id': lojaId,
          'produto_id': produtoId,
          'cardapioitem_id': cardapioItemId,
          'lote_id': loteId,
          'idtipoproduto': idtipoproduto,
          'qt': quantidade,
          'obs': observacao,
          'nmparticipante': nmparticipante,
          'cpfparticipante': cpfparticipante,
          'beneficio_resgate_id': beneficioResgateId,
          'campanha_id': campanhaId,
          'grupoitem_id': grupoItemId,
          'ignorar_beneficio_automatico': ignorarBeneficioAutomatico,
          'preco_normal': precoNormal,
        }),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return;
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<Map<String, dynamic>> buscarOfertasHome({int? clienteId}) async {
    final token = await AuthStorage().obterToken();
    final uri = Uri.parse('$baseUrl/beneficios-produtos/home').replace(
      queryParameters: {if (clienteId != null && clienteId > 0) 'cliente_id': '$clienteId'},
    );
    final resposta = await http.get(
      uri,
      headers: {if (token != null) 'Authorization': 'Bearer $token'},
    );
    if (resposta.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(resposta));
    }
    return Map<String, dynamic>.from(jsonDecode(resposta.body) as Map);
  }

  Future<List<Map<String, dynamic>>> beneficiosProdutosAtivos({
    required int lojaId,
    int? clienteId,
    int? cardapioId,
  }) async {
    final token = await AuthStorage().obterToken();
    final clienteValido = clienteId != null && clienteId > 0;
    final response = await http.get(
      Uri.parse('$baseUrl/beneficios-produtos/lojas/$lojaId/ofertas').replace(queryParameters: {
        if (clienteValido) 'cliente_id': '$clienteId',
        if (cardapioId != null) 'cardapio_id': '$cardapioId',
      }),
      headers: {if (token != null) 'Authorization': 'Bearer $token'},
    );
    if (response.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return (jsonDecode(response.body) as List)
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<List<Map<String, dynamic>>> gruposPromocionaisAtivos({required int lojaId, int? cardapioId}) async {
    final uri = Uri.parse('$baseUrl/beneficios-produtos/grupos/lojas/$lojaId/ativas').replace(
      queryParameters: {if (cardapioId != null) 'cardapio_id': '$cardapioId'});
    final resposta = await http.get(uri);
    if (resposta.statusCode == 404) return [];
    if (resposta.statusCode != 200) throw Exception(_extrairMensagemHttp(resposta));
    final dados = jsonDecode(resposta.body);
    if (dados is! List) return [];
    return dados.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<Map<String, dynamic>> resgatarCortesiaDaCampanha({
    required int campanhaId,
    required int clienteId,
    int? cardapioItemId,
  }) async {
    final token = await AuthStorage().obterToken();
    final response = await http.post(
      Uri.parse('$baseUrl/beneficios-produtos/$campanhaId/resgatar-cortesia'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'cliente_id': clienteId, 'cardapioitem_id': cardapioItemId}),
    );
    if (response.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> criarReservaIngresso({
    required int clienteId,
    required int loteId,
    required int lotePrecoId,
    int? beneficioId,
    String? tipoBeneficio,
    required int quantidade,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/reservas-ingressos'),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'cliente_id': clienteId,
        'lote_id': loteId,
        'lotepreco_id': lotePrecoId,
        'beneficio_id': beneficioId,
        'tipo_beneficio': tipoBeneficio,
        'quantidade': quantidade,
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> criarReservaIngressoGrupo({
    required int clienteId,
    required List<Map<String, dynamic>> itens,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/reservas-ingressos/grupo'),
      headers: await _headersAutenticado(),
      body: jsonEncode({'cliente_id': clienteId, 'itens': itens}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> adicionarGrupoCompraEvento({
    required int compraEventoId,
    required int clienteId,
    required List<Map<String, dynamic>> itens,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/reservas-ingressos/compra-evento/$compraEventoId/ingressos-grupo'),
      headers: await _headersAutenticado(),
      body: jsonEncode({'cliente_id': clienteId, 'itens': itens}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> resgatarCortesiaDireta({
    required int clienteId,
    required int loteId,
    required int lotePrecoId,
    required String nome,
    required String cpf,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/reservas-ingressos/resgate-cortesia'),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'cliente_id': clienteId, 'lote_id': loteId, 'lotepreco_id': lotePrecoId,
        'quantidade': 1, 'participante': {'nome': nome, 'cpf': cpf},
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> criarCompraEventoItem({
    required int clienteId,
    required Map<String, dynamic> item,
  }) async {
    final response = await http.post(
      Uri.parse(
        '$baseUrl/reservas-ingressos/compra-evento?cliente_id=$clienteId',
      ),
      headers: await _headersAutenticado(),
      body: jsonEncode(item),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> adicionarIngressoCompraEvento({
    required int compraEventoId,
    required int clienteId,
    required Map<String, dynamic> item,
  }) async {
    final response = await http.post(
      Uri.parse(
        '$baseUrl/reservas-ingressos/compra-evento/$compraEventoId/ingressos?cliente_id=$clienteId',
      ),
      headers: await _headersAutenticado(),
      body: jsonEncode(item),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> removerIngressoCompraEvento({
    required int compraEventoId,
    required int reservaId,
    required int clienteId,
  }) async {
    final response = await http.delete(
      Uri.parse(
        '$baseUrl/reservas-ingressos/compra-evento/$compraEventoId/ingressos/$reservaId?cliente_id=$clienteId',
      ),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> salvarParticipanteIndividual({
    required int reservaId,
    required Map<String, dynamic> participante,
  }) async {
    final response = await http.put(
      Uri.parse('$baseUrl/reservas-ingressos/$reservaId/participante'),
      headers: await _headersAutenticado(),
      body: jsonEncode(participante),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> salvarParticipantesReserva({
    required int reservaId,
    required List<Map<String, dynamic>> participantes,
  }) async {
    final response = await http.put(
      Uri.parse('$baseUrl/reservas-ingressos/$reservaId/participantes'),
      headers: await _headersAutenticado(),
      body: jsonEncode({'participantes': participantes}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> cancelarReservaIngresso({
    required int reservaId,
    required int clienteId,
  }) async {
    final response = await http.delete(
      Uri.parse('$baseUrl/reservas-ingressos/$reservaId?cliente_id=$clienteId'),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> criarPixReserva({
    required int reservaId,
    required int clienteId,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/reservas-ingressos/$reservaId/pix'),
      headers: await _headersAutenticado(),
      body: jsonEncode({'cliente_id': clienteId, 'parcelas': 1}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> criarCheckoutReserva({
    required int reservaId,
    required int clienteId,
    int parcelas = 1,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/reservas-ingressos/$reservaId/checkout'),
      headers: await _headersAutenticado(),
      body: jsonEncode({'cliente_id': clienteId, 'parcelas': parcelas}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> cotarReservaMercadoPago({
    required int reservaId,
    required int clienteId,
    required String metodo,
  }) async {
    final response = await http.post(
      Uri.parse(
        '$baseUrl/reservas-ingressos/$reservaId/cotacao-mercado-pago?metodo=$metodo',
      ),
      headers: await _headersAutenticado(),
      body: jsonEncode({'cliente_id': clienteId}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> criarCheckoutReservaMercadoPago({
    required int reservaId,
    required int clienteId,
    required String metodo,
    String? cardToken,
    String? paymentMethodId,
    String? issuerId,
    int installments = 1,
    String? payerEmail,
    String? payerDocument,
    String? deviceId,
    double? valorTotalConfirmado,
    bool usarCartaoGlobal = false,
    bool usarCartaoSalvo = false,
    String? cartaoSalvoId,
  }) async {
    final response = await http.post(
      Uri.parse(
        '$baseUrl/reservas-ingressos/$reservaId/mercado-pago?metodo=$metodo',
      ),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'cliente_id': clienteId,
        'parcelas': installments,
        'card_token': cardToken,
        'payment_method_id': paymentMethodId,
        'issuer_id': issuerId,
        'payer_email': payerEmail,
        'payer_document': payerDocument,
        'device_id': deviceId,
        'valor_total_confirmado': valorTotalConfirmado,
        if (usarCartaoGlobal) 'usar_cartao_global': true,
        if (usarCartaoSalvo) 'usar_cartao_salvo': true,
        if (cartaoSalvoId != null) 'cartao_salvo_id': cartaoSalvoId,
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> consultarReserva({
    required int reservaId,
    required int clienteId,
  }) async {
    final response = await http.get(
      Uri.parse(
        '$baseUrl/reservas-ingressos/$reservaId/status?cliente_id=$clienteId',
      ),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> buscarCarrinho({
    required int clienteId,
    required int organizacaoId,
    required int lojaId,
  }) async {
    try {
      final response = await http.get(
        Uri.parse(
          '$baseUrl/carrinho/itens?cliente_id=$clienteId&organizacao_id=$organizacaoId&loja_id=$lojaId',
        ),
        headers: await _headersAutenticado(),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);

        if (data is Map<String, dynamic>) {
          return data;
        }

        return {'carrinho_id': 0, 'itens': []};
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<void> revisarPrecosCarrinho({required int carrinhoId, required int clienteId,
      required List<Map<String, dynamic>> itens}) async {
    final response = await http.post(
      Uri.parse('$baseUrl/carrinho/$carrinhoId/revisar-precos'),
      headers: await _headersAutenticado(),
      body: jsonEncode({'cliente_id': clienteId, 'itens': itens.map((item) => {
        'itcarrinho_id': item['itcarrinho_id'], 'preco_atual': item['preco_atual'],
      }).toList()}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
  }

  Future<void> removerItemCarrinho({
    required int carrinhoId,
    required int produtoId,
    int? cardapioItemId,
    int? campanhaId,
    int? grupoItemId,
    int? beneficioResgateId,
    int? produtoBrindeId,
    required String observacao,
  }) async {
    try {
      final uri =
          Uri.parse('$baseUrl/carrinho/$carrinhoId/produto/$produtoId/um')
              .replace(
                queryParameters: {
                  'observacao': observacao,
                  if (cardapioItemId != null)
                    'cardapioitem_id': cardapioItemId.toString(),
                  if (campanhaId != null) 'campanha_id': campanhaId.toString(),
                  if (grupoItemId != null) 'grupoitem_id': grupoItemId.toString(),
                  if (produtoBrindeId != null) 'produto_brinde_id': produtoBrindeId.toString(),
                  if (beneficioResgateId != null) 'beneficio_resgate_id': beneficioResgateId.toString(),
                },
              );

      final response = await http.delete(
        uri,
        headers: await _headersAutenticado(),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return;
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<Map<String, dynamic>> pagarCarrinhoPix({
    required int clienteId,
    required int organizacaoId,
    required int lojaId,
  }) {
    return pagarNovo(
      clienteId: clienteId,
      organizacaoId: organizacaoId,
      lojaId: lojaId,
      dsmetodopag: 'PIX',
    );
  }

  Future<Map<String, dynamic>> resgatarCortesiaCarrinho({
    required int clienteId,
    required int organizacaoId,
    required int lojaId,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/pagamentos/resgatar-cortesia'),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'cliente_id': clienteId,
        'organizacao_id': organizacaoId,
        'loja_id': lojaId,
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> resgatarCortesiaProduto({
    required int clienteId,
    required int organizacaoId,
    required int lojaId,
    required int cardapioItemId,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/pagamentos/resgatar-cortesia-produto'),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'cliente_id': clienteId,
        'organizacao_id': organizacaoId,
        'loja_id': lojaId,
        'cardapioitem_id': cardapioItemId,
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<void> cadastrarCliente({
    required String nome,
    required String email,
    required String senha,
    String? telefone,
    required String cpf,
    String? endereco,
    String? numero,
    String? complemento,
    String? bairro,
    String? cep,
    String? cidade,
    String? uf,
  }) async {
    try {
      final body = {
        'nmcliente': nome,
        'emailcliente': email,
        'senhahashcli': senha,
        'nrtelcliente': telefone?.trim().isEmpty == true ? null : telefone,
        'nrcpfcliente': cpf,
        'endcliente': endereco?.trim().isEmpty == true ? null : endereco,
        'nrendcliente': numero?.trim().isEmpty == true ? null : numero,
        'complcliente': complemento?.trim().isEmpty == true
            ? null
            : complemento,
        'bairrocliente': bairro?.trim().isEmpty == true ? null : bairro,
        'cepcliente': cep?.trim().isEmpty == true ? null : cep,
        'cidadecliente': cidade?.trim().isEmpty == true ? null : cidade,
        'ufcliente': uf?.trim().isEmpty == true ? null : uf,
      };

      final response = await http.post(
        Uri.parse('$baseUrl/auth/register_cliente'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return;
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<void> esqueceuSenha({required String email}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/clientes/esqueci-senha'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return;
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<void> redefinirSenha({
    required String email,
    required String codigo,
    required String novaSenha,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/clientes/redefinir-senha'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'emailcliente': email,
          'codigo': codigo,
          'novasenha': novaSenha,
        }),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return;
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<void> alterarMinhaSenha({
    required String senhaAtual,
    required String novaSenha,
  }) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/clientes/me/alterar_senha'),
        headers: await _headersAutenticado(),
        body: jsonEncode({'senha_atual': senhaAtual, 'nova_senha': novaSenha}),
      );

      if (response.statusCode == 200) {
        return;
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<Map<String, dynamic>> buscarMeuPerfil() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/clientes/me'),
        headers: await _headersAutenticado(),
      );

      if (response.statusCode == 200) {
        final data = response.body.isNotEmpty
            ? jsonDecode(response.body)
            : null;
        return Map<String, dynamic>.from(data);
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<String> preencherCpfDoCadastro(String cpf) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/clientes/me/cpf'),
        headers: await _headersAutenticado(),
        body: jsonEncode({'nrcpfcliente': cpf}),
      );
      if (response.statusCode != 200) {
        throw Exception(_extrairMensagemHttp(response));
      }
      final dados = jsonDecode(response.body) as Map<String, dynamic>;
      return dados['nrcpfcliente'] as String;
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<bool> cortesiaEventoJaResgatada(int eventoId) async {
    final token = await AuthStorage().obterToken();
    if (token == null || token.isEmpty) {
      throw const SessaoCortesiaExpirada();
    }
    final response = await http.get(
      Uri.parse('$baseUrl/reservas-ingressos/eventos/$eventoId/cortesia/status'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
    if (response.statusCode == 401) throw const SessaoCortesiaExpirada();
    if (response.statusCode != 200) throw Exception(_extrairMensagemHttp(response));
    final dados = jsonDecode(response.body);
    if (dados is! Map || dados['resgatada'] is! bool) {
      throw Exception('Não foi possível verificar a cortesia.');
    }
    return dados['resgatada'] as bool;
  }

  Future<void> excluirMinhaConta({required String primeiroNome}) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/clientes/me'),
        headers: await _headersAutenticado(),
        body: jsonEncode({'primeiro_nome': primeiroNome}),
      );

      if (response.statusCode == 204) return;

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<List<Map<String, dynamic>>> listarEstados() async {
    final response = await http.get(Uri.parse('$baseUrl/localidades/estados'));
    if (response.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(response));
    }
    final dados = jsonDecode(response.body) as List;
    return dados.map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<List<Map<String, dynamic>>> listarCidadesPorEstado(
    int estadoId,
  ) async {
    final response = await http.get(
      Uri.parse('$baseUrl/localidades/estados/$estadoId/cidades'),
    );
    if (response.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(response));
    }
    final dados = jsonDecode(response.body) as List;
    return dados.map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<void> atualizarMeuPerfil({
    required String nome,
    String? telefone,
    required String cpf,
    String? endereco,
    String? numero,
    String? complemento,
    String? bairro,
    String? cep,
    String? cidade,
    String? uf,
    int? idCidadeIbge,
  }) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/clientes/me'),
        headers: await _headersAutenticado(),
        body: jsonEncode({
          'nmcliente': nome,
          'nrtelcliente': telefone?.trim().isEmpty == true ? null : telefone,
            'nrcpfcliente': cpf.trim().isEmpty ? null : cpf,
          'endcliente': endereco?.trim().isEmpty == true ? null : endereco,
          'nrendcliente': numero?.trim().isEmpty == true ? null : numero,
          'complcliente': complemento?.trim().isEmpty == true
              ? null
              : complemento,
          'bairrocliente': bairro?.trim().isEmpty == true ? null : bairro,
          'cepcliente': cep?.trim().isEmpty == true ? null : cep,
          'cidadecliente': cidade?.trim().isEmpty == true ? null : cidade,
          'ufcliente': uf?.trim().isEmpty == true ? null : uf,
          'idcidadeibge': idCidadeIbge,
        }),
      );

      if (response.statusCode == 200) {
        return;
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<void> salvarEnderecoCobranca({
    required String endereco,
    required String numero,
    String? complemento,
    required String bairro,
    required String cep,
    required String cidade,
    required String uf,
  }) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/clientes/me/endereco-cobranca'),
        headers: await _headersAutenticado(),
        body: jsonEncode({
          'endcliente': endereco.trim(),
          'nrendcliente': numero.trim(),
          'complcliente': complemento?.trim().isEmpty == true
              ? null
              : complemento,
          'bairrocliente': bairro.trim(),
          'cepcliente': cep.trim(),
          'cidadecliente': cidade.trim(),
          'ufcliente': uf.trim().toUpperCase(),
        }),
      );

      if (response.statusCode == 200) return;
      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<Map<String, dynamic>> pagarNovo({
    required int clienteId,
    required int organizacaoId,
    required int lojaId,
    required String dsmetodopag, // PIX, CREDIT_CARD ou DEBIT_CARD

    String? cardToken,
    String? paymentMethodId,
    String? issuerId,
    int installments = 1,
    String? deviceId,
    String? idempotencyKey,
  }) async {
    final url = Uri.parse('$baseUrl/pagamentos/pagar-novo');

    final body = <String, dynamic>{
      'cliente_id': clienteId,
      'organizacao_id': organizacaoId,
      'loja_id': lojaId,
      'dsmetodopag': dsmetodopag,
    };

    if (cardToken != null && cardToken.isNotEmpty) {
      body['card_token'] = cardToken;
    }

    if (paymentMethodId != null && paymentMethodId.isNotEmpty) {
      body['payment_method_id'] = paymentMethodId;
    }

    if (issuerId != null && issuerId.isNotEmpty) {
      body['issuer_id'] = issuerId;
    }

    if (dsmetodopag != 'PIX') {
      body['installments'] = installments;
    }

    if (deviceId != null && deviceId.isNotEmpty) {
      body['device_id'] = deviceId;
    }

    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      body['idempotency_key'] = idempotencyKey;
    }

    final response = await http.post(
      url,
      headers: await _headersAutenticado(),
      body: jsonEncode(body),
    );

    final data = jsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(data['detail'] ?? 'Erro ao gerar pagamento');
    }

    return Map<String, dynamic>.from(data);
  }

  Future<List<Map<String, dynamic>>> buscarCompras({
    required int clienteId,
  }) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/compras?cliente_id=$clienteId&incluir_itens=true'),
        headers: await _headersAutenticado(),
      );

      if (response.statusCode == 200) {
        final data = response.body.isNotEmpty
            ? jsonDecode(response.body)
            : null;

        if (data is List) {
          return data.map((e) => Map<String, dynamic>.from(e)).toList();
        }

        return [];
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<List<Map<String, dynamic>>> buscarLojasComCarrinho({
    required int clienteId,
  }) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/carrinho/lojas?cliente_id=$clienteId'),
        headers: await _headersAutenticado(),
      );

      if (response.statusCode == 200) {
        final data = response.body.isNotEmpty
            ? jsonDecode(response.body)
            : null;

        if (data is List) {
          return data.map((e) => Map<String, dynamic>.from(e)).toList();
        }

        return [];
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<int> buscarQuantidadeCarrinho({required int clienteId}) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/carrinho/qtde_itens_geral?cliente_id=$clienteId'),
        headers: await _headersAutenticado(),
      );

      if (response.statusCode == 200) {
        final data = response.body.isNotEmpty
            ? jsonDecode(response.body)
            : null;
        return int.tryParse('${data['qt_total'] ?? 0}') ?? 0;
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<int> buscarQuantidadeCarteira({required int clienteId}) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/entregas/get_carteira_qt?cliente_id=$clienteId'),
        headers: await _headersAutenticado(),
      );

      if (response.statusCode == 200) {
        final data = response.body.isNotEmpty
            ? jsonDecode(response.body)
            : null;
        return int.tryParse('${data['qt_total'] ?? 0}') ?? 0;
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<List<Map<String, dynamic>>> buscarPendentes({
    required int clienteId,
    int lojaId = 0,
  }) async {
    try {
      final response = await http.get(
        Uri.parse(
          '$baseUrl/entregas/pendentes?cliente_id=$clienteId&loja_id=$lojaId',
        ),
        headers: await _headersAutenticado(),
      );

      if (response.statusCode == 200) {
        final data = response.body.isNotEmpty
            ? jsonDecode(response.body)
            : null;

        if (data is List) {
          return data.map((e) => Map<String, dynamic>.from(e)).toList();
        }

        return [];
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<List<Evento>> buscarEventosComCortesiasDisponiveis() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/eventos/cortesias-disponiveis'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);
        final itens = data is List
            ? data
            : data is Map && data['items'] is List
            ? data['items'] as List
            : const [];

        return itens.map((item) {
          final evento = Evento.fromJson(Map<String, dynamic>.from(item));
          final banner = evento.bannerUrl.trim();
          final logoLoja = evento.logoLojaUrl.trim();
          return Evento(
            id: evento.id,
            titulo: evento.titulo,
            data: evento.data,
            local: evento.local,
            bannerUrl: banner.isEmpty
                ? ''
                : banner.startsWith('http')
                ? banner
                : '$baseUrl$banner',
            lojaId: evento.lojaId,
            organizacaoId: evento.organizacaoId,
            nomeLoja: evento.nomeLoja,
            logoLojaUrl: logoLoja.isEmpty
                ? ''
                : logoLoja.startsWith('http')
                ? logoLoja
                : '$baseUrl$logoLoja',
            totalVendasLoja: evento.totalVendasLoja,
            atracoes: evento.atracoes,
          );
        }).toList();
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<List<Evento>> buscarEventosPorLoja(int lojaId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/eventos/lojas/$lojaId/proximos'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);

        if (data is! List) {
          return [];
        }

        final eventos = data.map((e) => Evento.fromJson(e)).toList();

        return eventos.map((evento) {
          String banner = evento.bannerUrl.trim();

          if (banner.isNotEmpty && banner.startsWith('/')) {
            banner = '$baseUrl$banner';
          }

          if (banner.startsWith('http://')) {
            banner = banner.replaceFirst('http://', 'https://');
          }

          return Evento(
            id: evento.id,
            titulo: evento.titulo,
            data: evento.data,
            local: evento.local,
            bannerUrl: banner,
            lojaId: evento.lojaId,
            organizacaoId: evento.organizacaoId,
            nomeLoja: evento.nomeLoja,
            atracoes: evento.atracoes,
          );
        }).toList();
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<EventoDetalhe> buscarDetalheEvento(int eventoId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/eventos/$eventoId'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final evento = EventoDetalhe.fromJson(data);

        String banner = evento.bannerUrl;
        if (banner.isNotEmpty && banner.startsWith('/')) {
          banner = '$baseUrl$banner';
        }
        if (banner.startsWith('http://')) {
          banner = banner.replaceFirst('http://', 'https://');
        }

        final atracoes = evento.atracoes.map((atracao) {
          var bannerAtracao = atracao.bannerUrl.trim();
          if (bannerAtracao.isNotEmpty && bannerAtracao.startsWith('/')) {
            bannerAtracao = '$baseUrl$bannerAtracao';
          }
          if (bannerAtracao.startsWith('http://')) {
            bannerAtracao = bannerAtracao.replaceFirst('http://', 'https://');
          }
          return atracao.comBanner(bannerAtracao);
        }).toList();

        return EventoDetalhe(
          id: evento.id,
          titulo: evento.titulo,
          classificacaoEtaria: evento.classificacaoEtaria,
          descricao: evento.descricao,
          dataInicio: evento.dataInicio,
          dataFim: evento.dataFim,
          capacidadeTotal: evento.capacidadeTotal,
          local: evento.local,
          endereco: evento.endereco,
          numeroEndereco: evento.numeroEndereco,
          bannerUrl: banner,
          status: evento.status,
          nomeLoja: evento.nomeLoja,
          nomeCidade: evento.nomeCidade,
          sgEstado: evento.sgEstado,
          emailEvento: evento.emailEvento,
          whatsappEvento: evento.whatsappEvento,
          emailEstabelecimento: evento.emailEstabelecimento,
          whatsappEstabelecimento: evento.whatsappEstabelecimento,
          bairro: (data['dsbairroloja'] ?? '').toString(),
          atracoes: atracoes,
          politicaCancelamento: evento.politicaCancelamento,
          politicaLoja: evento.politicaLoja,
          orientacoesAcessoLoja: evento.orientacoesAcessoLoja,
        );
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<List<EventoLote>> buscarLotesDoEvento(int eventoId) async {
    try {
      final response = await http.get(
        // O cliente compra somente no lote comercial vigente. O endpoint
        // específico resolve a virada sequencial e nunca devolve os lotes
        // anteriores ou os próximos.
        Uri.parse('$baseUrl/eventos/$eventoId/lotes'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);

        if (data is! List) return [];

        final opcoes = <EventoLote>[];
        for (final bruto in data) {
          final lote = Map<String, dynamic>.from(bruto as Map);
          for (final p in (lote['precos'] as List? ?? const [])) {
            final preco = Map<String, dynamic>.from(p as Map);
            if ((preco['situacao'] ?? 'ATIVO').toString().toUpperCase() !=
                'ATIVO') {
              continue;
            }
            opcoes.add(
              EventoLote.fromJson({
                ...lote,
                ...preco,
                'nmlote': '${lote['nmlote']}',
                'tipoingresso': preco['tipopreco'],
                'vrprecolote': preco['vrpreco'],
              }),
            );
          }
        }
        return opcoes;
      }

      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<Map<String, dynamic>> consultarCheckoutAsaas({
    required String checkoutId,
  }) async {
    final url = Uri.parse('$baseUrl/pagamentos/asaas/status/$checkoutId');

    final response = await http.get(url, headers: await _headersAutenticado());

    final data = jsonDecode(response.body);

    if (response.statusCode >= 400) {
      throw Exception(data['detail'] ?? 'Erro ao consultar pagamento');
    }

    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> consultarProvedorPagamentoLoja({
    required int lojaId,
  }) async {
    final response = await http.get(
      Uri.parse('$baseUrl/pagamentos/lojas/$lojaId/provedor'),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Uri> iniciarApplePayStripePiloto({required int lojaId}) async {
    final response = await http.post(
      Uri.parse('$baseUrl/pagamentos/lojas/$lojaId/apple-pay/stripe-piloto'),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    final dados = jsonDecode(response.body) as Map<String, dynamic>;
    final url = Uri.tryParse(dados['url']?.toString() ?? '');
    if (url == null || url.scheme != 'https' || url.host.isEmpty) {
      throw Exception('O link de teste do Apple Pay está indisponível.');
    }
    return url;
  }

  Future<Map<String, dynamic>> googlePayCieloDisponibilidade(int lojaId) =>
      _consultarGooglePayCielo('lojas/$lojaId');

  Future<Map<String, dynamic>> googlePayCieloStatus(String pedido) =>
      _consultarGooglePayCielo('pedidos/${Uri.encodeComponent(pedido)}');

  Future<Map<String, dynamic>> _consultarGooglePayCielo(String recurso) async {
    final resposta = await http.get(
      Uri.parse('$baseUrl/pagamentos/cielo/google-pay/$recurso'),
      headers: await _headersAutenticado(),
    ).timeout(const Duration(seconds: 20));
    if (resposta.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(resposta));
    }
    return Map<String, dynamic>.from(jsonDecode(resposta.body));
  }

  Future<Map<String, dynamic>> pagarGooglePayCielo({
    required int lojaId,
    required int valorCentavos,
    required String token,
  }) async {
    final resposta = await http.post(
      Uri.parse('$baseUrl/pagamentos/cielo/google-pay'),
      headers: {...await _headersAutenticado(), 'Content-Type': 'application/json'},
      body: jsonEncode({
        'loja_id': lojaId,
        'valor_centavos': valorCentavos,
        'token': token,
      }),
    ).timeout(const Duration(seconds: 35));
    if (resposta.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(resposta));
    }
    return Map<String, dynamic>.from(jsonDecode(resposta.body));
  }

  Future<({Uri url, String? referencia})> iniciarApplePayStripe({
    required int lojaId,
    required int clienteId,
    required double valor,
    required double valorCashback,
    Map<String, String>? entrega,
    bool embutido = false,
  }) async {
    final resposta = await http.post(
      Uri.parse('$baseUrl/pagamentos/apple-pay/stripe/iniciar-compra'),
      headers: {...await _headersAutenticado(), 'Content-Type': 'application/json'},
      body: jsonEncode({
        'loja_id': lojaId,
        'cliente_id': clienteId,
        'valor_total_confirmado': valor.toStringAsFixed(2),
        if (valorCashback > 0) 'valor_cashback': valorCashback.toStringAsFixed(2),
        'entrega': ?entrega,
        if (embutido) 'embutido': true,
      }),
    );
    if (resposta.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(resposta));
    }
    final dados = jsonDecode(resposta.body) as Map<String, dynamic>;
    final url = Uri.tryParse(dados['url']?.toString() ?? '');
    if (url == null || url.scheme != 'https' || url.host.isEmpty) {
      throw Exception('Não foi possível abrir o Apple Pay via Stripe.');
    }
    return (url: url, referencia: dados['referencia'] as String?);
  }

  Future<Map<String, dynamic>> consultarSituacaoApplePayStripe({
    required String referencia,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/pagamentos/apple-pay/stripe/situacao-cliente',
    ).replace(queryParameters: {'referencia': referencia});
    final resposta = await http.get(uri, headers: await _headersAutenticado());
    if (resposta.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(resposta));
    }
    return jsonDecode(resposta.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> consultarRetornoApplePayStripe({
    required String referencia,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/pagamentos/apple-pay/stripe/retorno-cliente',
    ).replace(queryParameters: {'referencia': referencia});
    final resposta = await http.get(uri, headers: await _headersAutenticado());
    if (resposta.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(resposta));
    }
    return jsonDecode(resposta.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> consultarCheckoutMercadoPago({
    required String preferenceId,
  }) async {
    final response = await http.get(
      Uri.parse('$baseUrl/pagamentos/mercado-pago/status/$preferenceId'),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<void> cancelarPixMercadoPago({required String pagamentoId}) async {
    final response = await http.post(
      Uri.parse('$baseUrl/pagamentos/mercado-pago/pix/${Uri.encodeComponent(pagamentoId)}/cancelar'),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
  }

  Future<Map<String, dynamic>> consultarCheckoutMercadoPagoPorReferencia({
    required String referencia,
  }) async {
    final response = await http.get(
      Uri.parse(
        '$baseUrl/pagamentos/mercado-pago/status/referencia/${Uri.encodeComponent(referencia)}',
      ),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Loja> buscarDadosLoja(int lojaId) async {
    final response = await http.get(
      Uri.parse('$baseUrl/lojas/dados_loja/$lojaId'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    );

    final data = jsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(data['detail'] ?? 'Erro ao buscar dados da loja');
    }

    return Loja.fromJson(Map<String, dynamic>.from(data));
  }

  Future<Map<String, dynamic>> buscarConteudoPublicoLoja(int lojaId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/lojas/$lojaId/conteudo-publico'),
        headers: const {'Accept': 'application/json'},
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return Map<String, dynamic>.from(jsonDecode(response.body));
      }
      throw Exception(_extrairMensagemHttp(response));
    } catch (e) {
      throw Exception(mensagemErroAmigavel(e));
    }
  }

  Future<List<LojaHorario>> buscarHorariosLoja(int lojaId) async {
    final response = await http.get(
      Uri.parse('$baseUrl/lojas/$lojaId/horarios'),
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    );

    final data = response.body.isNotEmpty ? jsonDecode(response.body) : null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        data is Map && data['detail'] != null
            ? data['detail']
            : 'Erro ao buscar horários da loja',
      );
    }

    if (data is! List) return [];
    return data
        .map((item) => LojaHorario.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false);
  }

  Future<void> alterarParticipanteItVenda({
    required int itvendaId,
    required String nmparticipante,
    required String cpfparticipante,
    required bool confirmarMeiaEntrada,
  }) async {
    final response = await http.put(
      Uri.parse('$baseUrl/entregas/itvenda/$itvendaId/participante'),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'nmparticipante': nmparticipante,
        'cpfparticipante': cpfparticipante,
        'confirmar_meia_entrada': confirmarMeiaEntrada,
      }),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return;
    }

    final data = jsonDecode(response.body);

    throw Exception(data['detail'] ?? 'Erro ao alterar participante');
  }

  Future<Map<String, dynamic>> validarAlteracaoParticipanteItVenda({
    required int itvendaId,
  }) async {
    final response = await http.get(
      Uri.parse(
        '$baseUrl/entregas/itvenda/$itvendaId/participante/elegibilidade',
      ),
      headers: await _headersAutenticado(),
    );

    final data = response.body.trim().isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return Map<String, dynamic>.from(data as Map);
    }

    final detalhe = data is Map ? data['detail'] : null;
    throw Exception(
      detalhe is String && detalhe.trim().isNotEmpty
          ? detalhe
          : 'Não foi possível validar a alteração de participante',
    );
  }

  Future<Map<String, dynamic>> cancelarIngresso({
    required int itvendaId,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/entregas/itvenda/$itvendaId/cancelar-ingresso'),
      headers: await _headersAutenticado(),
    );
    final data = response.body.trim().isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return Map<String, dynamic>.from(data as Map);
    }

    final detalhe = data is Map ? data['detail'] : null;
    final mensagem = detalhe is String && detalhe.trim().isNotEmpty
        ? detalhe
        : detalhe is Map
        ? (detalhe['description'] ?? detalhe['message'] ?? '').toString()
        : 'Não foi possível cancelar o ingresso. Tente novamente.';
    throw Exception(
      mensagem.trim().isEmpty
          ? 'Não foi possível cancelar o ingresso. Tente novamente.'
          : mensagem,
    );
  }

  Future<Map<String, dynamic>> consultarCancelamentoProduto({required int itvendaId}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/entregas/itvenda/$itvendaId/cancelamento-produto'),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
  }

  Future<Map<String, dynamic>> cancelarProduto({required int itvendaId}) async {
    final response = await http.post(
      Uri.parse('$baseUrl/entregas/itvenda/$itvendaId/cancelar-produto'),
      headers: await _headersAutenticado(),
    );
    final data = response.body.trim().isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return Map<String, dynamic>.from(data as Map);
    }

    final detalhe = data is Map ? data['detail'] : null;
    final mensagem = detalhe is String && detalhe.trim().isNotEmpty
        ? detalhe
        : detalhe is Map
        ? (detalhe['description'] ?? detalhe['message'] ?? '').toString()
        : 'Não foi possível cancelar a compra. Tente novamente.';
    throw Exception(
      mensagem.trim().isEmpty
          ? 'Não foi possível cancelar a compra. Tente novamente.'
          : mensagem,
    );
  }

  Future<Map<String, dynamic>> cancelarTransacao({required int vendaId}) async {
    final response = await http.post(
      Uri.parse('$baseUrl/entregas/vendas/$vendaId/cancelar'),
      headers: await _headersAutenticado(),
    );
    final data = response.body.trim().isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return Map<String, dynamic>.from(data as Map);
    }

    final detalhe = data is Map ? data['detail'] : null;
    final mensagem = detalhe is String && detalhe.trim().isNotEmpty
        ? detalhe
        : detalhe is Map
        ? (detalhe['description'] ?? detalhe['message'] ?? '').toString()
        : 'Não foi possível cancelar a transação. Tente novamente.';
    throw Exception(
      mensagem.trim().isEmpty
          ? 'Não foi possível cancelar a transação. Tente novamente.'
          : mensagem,
    );
  }

  Future<Map<String, dynamic>> consultarCancelamentoTransacao({
    required int vendaId,
  }) async {
    final response = await http.get(
      Uri.parse('$baseUrl/entregas/vendas/$vendaId/cancelamento'),
      headers: await _headersAutenticado(),
    );
    final data = response.body.trim().isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return Map<String, dynamic>.from(data as Map);
    }

    final detalhe = data is Map ? data['detail'] : null;
    final mensagem = detalhe is String && detalhe.trim().isNotEmpty
        ? detalhe
        : 'Não foi possível consultar a transação.';
    throw Exception(mensagem);
  }

  Future<Map<String, dynamic>> consultarPixPorPagamentoId({
    required String pagamentoId,
  }) async {
    final response = await http.get(
      Uri.parse('$baseUrl/pagamentos/asaas/status/$pagamentoId'),
      headers: await _headersAutenticado(),
    );

    final data = jsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(data['detail'] ?? 'Erro ao consultar PIX');
    }

    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> reconciliarPagamentosPendentesAsaas() async {
    final response = await http.post(
      Uri.parse('$baseUrl/pagamentos/asaas/reconciliar-pendentes'),
      headers: await _headersAutenticado(),
    );
    final data = response.body.trim().isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>>
  reconciliarPagamentosPendentesMercadoPago() async {
    final response = await http.post(
      Uri.parse('$baseUrl/pagamentos/mercado-pago/reconciliar-pendentes'),
      headers: await _headersAutenticado(),
    );
    final data = response.body.trim().isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>?> campanhaDoacaoVigente({
    required int lojaId,
    int? reservaIngressoId,
  }) async {
    final parametros = <String, String>{'loja_id': '$lojaId'};
    if (reservaIngressoId != null) {
      parametros['reserva_ingresso_id'] = '$reservaIngressoId';
    }
    final uri = Uri.parse('$baseUrl/campanhas-doacao/vigente')
        .replace(queryParameters: parametros);
    final response = await http.get(uri, headers: await _headersAutenticado());
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    final data = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    final campanha = data['campanha'];
    return campanha is Map ? Map<String, dynamic>.from(campanha) : null;
  }

  Future<List<Map<String, dynamic>>> buscarCampanhasParticipantes() async {
    final response = await http.get(
      Uri.parse('$baseUrl/campanhas-doacao/participantes'),
      headers: const {'Accept': 'application/json'},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    final dados = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    final participantes = dados['participantes'];
    if (participantes is! List) return const [];
    String normalizarUrl(dynamic valor) {
      final url = '${valor ?? ''}'.trim();
      if (url.isEmpty || url.startsWith('http')) return url;
      return '$baseUrl$url';
    }

    return participantes
        .whereType<Map>()
        .map((item) {
          final campanha = Map<String, dynamic>.from(item);
          campanha['campanha_logo_url'] = normalizarUrl(
            campanha['campanha_logo_url'],
          );
          campanha['loja_logo_url'] = normalizarUrl(campanha['loja_logo_url']);
          return campanha;
        })
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> criarPixAsaas({
    required int clienteId,
    required int organizacaoId,
    required int lojaId,
    required double percentualTaxaIngresso,
    required double percentualTaxaProduto,
    bool usarCashback = false,
    double? valorCashback,
    Map<String, String>? entrega,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/pagamentos/pix'),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'cliente_id': clienteId,
        'organizacao_id': organizacaoId,
        'loja_id': lojaId,
        'dsmetodopag': 'PIX',
        'percentual_taxa_ingresso': percentualTaxaIngresso,
        'percentual_taxa_produto': percentualTaxaProduto,
        'usar_cashback': usarCashback,
        'valor_cashback': valorCashback,
        ...?(entrega == null ? null : {'entrega': entrega}),
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> pagarAsaas({
    required int clienteId,
    required int organizacaoId,
    required int lojaId,
    required double percentualTaxaIngresso,
    required double percentualTaxaProduto,
    bool usarCashback = false,
    double? valorCashback,
    Map<String, String>? entrega,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/pagamentos/pagar-asaas'),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'cliente_id': clienteId,
        'organizacao_id': organizacaoId,
        'loja_id': lojaId,
        'dsmetodopag': 'CREDIT_CARD',
        'percentual_taxa_ingresso': percentualTaxaIngresso,
        'percentual_taxa_produto': percentualTaxaProduto,
        'usar_cashback': usarCashback,
        'valor_cashback': valorCashback,
        ...?(entrega == null ? null : {'entrega': entrega}),
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }

    return jsonDecode(response.body);
  }

  Future<Map<String, dynamic>> pagarMercadoPago({
    bool applePayOrders = false,
    double? valorTotalConfirmado,
    required int clienteId,
    required int organizacaoId,
    required int lojaId,
    required String metodo,
    required double percentualTaxaIngresso,
    required double percentualTaxaProduto,
    bool usarCashback = false,
    double? valorCashback,
    Map<String, String>? entrega,
    String? cardToken,
    String? payerEmail,
    String? payerDocument,
    String? paymentMethodId,
    String? issuerId,
    int? installments,
    String? deviceId,
    bool usarCartaoSalvoTeste = false,
    bool usarCartaoSalvo = false,
    bool usarCartaoGlobal = false,
    String? cartaoSalvoId,
  }) async {
    final rota = applePayOrders ? 'apple-pay/orders' : 'pagar-mercado-pago';
    final response = await http.post(
      Uri.parse('$baseUrl/pagamentos/$rota'),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'cliente_id': clienteId,
        'organizacao_id': organizacaoId,
        'loja_id': lojaId,
        'dsmetodopag': metodo,
        if (valorTotalConfirmado != null)
          'valor_total_confirmado': valorTotalConfirmado.toStringAsFixed(2),
        if (usarCartaoSalvoTeste) 'usar_cartao_salvo_teste': true,
        if (usarCartaoSalvo) 'usar_cartao_salvo': true,
        if (usarCartaoGlobal) 'usar_cartao_global': true,
        if (cartaoSalvoId != null) 'cartao_salvo_id': cartaoSalvoId,
        'percentual_taxa_ingresso': percentualTaxaIngresso,
        'percentual_taxa_produto': percentualTaxaProduto,
        'usar_cashback': usarCashback,
        if (usarCashback) 'valor_cashback': valorCashback,
        ...?(cardToken == null ? null : {'card_token': cardToken}),
        ...?(payerEmail == null ? null : {'payer_email': payerEmail}),
        ...?(payerDocument == null ? null : {'payer_document': payerDocument}),
        ...?(paymentMethodId == null
            ? null
            : {'payment_method_id': paymentMethodId}),
        ...?(issuerId == null ? null : {'issuer_id': issuerId}),
        ...?(installments == null ? null : {'installments': installments}),
        ...?(deviceId == null ? null : {'device_id': deviceId}),
        ...?(entrega == null ? null : {'entrega': entrega}),
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> listarCartoesMercadoPagoTeste(int lojaId) async {
    final response = await http.get(
      Uri.parse('$baseUrl/pagamentos/mercado-pago/cartoes/lojas/$lojaId'),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> listarCartoesGlobais(int lojaId) async {
    final response = await http.get(
      Uri.parse('$baseUrl/pagamentos/mercado-pago/cartoes-globais/lojas/$lojaId'),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  static const _caminhoMeusCartoes =
      'pagamentos/mercado-pago/cartoes-globais/me';

  Future<List<CartaoSalvoPerfil>> listarMeusCartoes() async {
    final response = await http.get(
      Uri.parse('$baseUrl/$_caminhoMeusCartoes'),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(response));
    }
    final cartoes = (jsonDecode(response.body) as List)
        .cast<Map<String, dynamic>>();
    final quatroDigitos = RegExp(r'^[0-9]{4}$');
    return cartoes.map((cartao) {
      final finalCartao = cartao['final'] as String;
      return (
        id: cartao['id'] as String,
        finalCartao: quatroDigitos.hasMatch(finalCartao) ? finalCartao : '',
      );
    }).toList();
  }

  Future<void> excluirMeuCartao(String cartaoId) async {
    final response = await http.delete(
      Uri.parse(
        '$baseUrl/$_caminhoMeusCartoes/${Uri.encodeComponent(cartaoId)}',
      ),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode != 204) {
      throw Exception(_extrairMensagemHttp(response));
    }
  }

  Future<Map<String, dynamic>> salvarCartaoGlobal(
    int lojaId,
    String token, {
    Map<String, String>? dadosCartao,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/pagamentos/mercado-pago/cartoes-globais/lojas/$lojaId'),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'token': token,
        if (dadosCartao != null) 'dados_cartao': dadosCartao,
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final mensagem = _extrairMensagemHttp(response);
      if (response.statusCode == 409 &&
          mensagem == EmailNaoConfirmadoParaSalvarCartao.mensagem) {
        throw const EmailNaoConfirmadoParaSalvarCartao();
      }
      throw Exception(mensagem);
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<bool> confirmarEmailCliente({String? codigo}) async {
    final etapa = codigo == null ? '' : '/verificar';
    final response = await http.post(
      Uri.parse('$baseUrl/clientes/me/confirmacao-email$etapa'),
      headers: await _headersAutenticado(),
      body: codigo == null ? null : jsonEncode({'codigo': codigo}),
    );
    if (response.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return jsonDecode(response.body)['confirmado'] == true;
  }

  Future<Map<String, dynamic>> salvarCartaoMercadoPagoTeste(int lojaId, String token) async {
    final response = await http.post(
      Uri.parse('$baseUrl/pagamentos/mercado-pago/cartoes/lojas/$lojaId'),
      headers: await _headersAutenticado(),
      body: jsonEncode({'token': token}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> criarPedidoEntrega({
    required int clienteId,
    required int organizacaoId,
    required int lojaId,
    required String cep,
    required String endereco,
    required String numero,
    String? complemento,
    required String bairro,
    required String cidade,
    required String uf,
    String? observacao,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/pagamentos/pedido-entrega'),
      headers: await _headersAutenticado(),
      body: jsonEncode({
        'cliente_id': clienteId,
        'organizacao_id': organizacaoId,
        'loja_id': lojaId,
        'cep': cep,
        'endereco': endereco,
        'numero': numero,
        'complemento': complemento,
        'bairro': bairro,
        'cidade': cidade,
        'uf': uf,
        'observacao': observacao,
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> cashbackDisponivel({
    required int clienteId,
    required int lojaId,
    required double totalCompra,
  }) async {
    final response = await http.get(
      Uri.parse(
        '$baseUrl/cashback/disponivel?cliente_id=$clienteId&loja_id=$lojaId&total_compra=${totalCompra.toStringAsFixed(2)}',
      ),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> resumoCashback({
    required int clienteId,
    required int lojaId,
  }) async {
    final response = await http.get(
      Uri.parse(
        '$baseUrl/cashback/resumo?cliente_id=$clienteId&loja_id=$lojaId',
      ),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> carteiraCashback({
    required int clienteId,
  }) async {
    final response = await http.get(
      Uri.parse('$baseUrl/cashback/carteira?cliente_id=$clienteId'),
      headers: await _headersAutenticado(),
    );
    if (response.statusCode != 200) {
      throw Exception(_extrairMensagemHttp(response));
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> buscarProdutoCompartilhado({
    required int produtoId,
    required int lojaId,
  }) async {
    final response = await http.get(
      Uri.parse('$baseUrl/lojas/$lojaId/cardapio-publicado'),
      headers: const {'Accept': 'application/json'},
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }

    final cardapio = Map<String, dynamic>.from(jsonDecode(response.body));
    for (final categoria in cardapio['categorias'] as List? ?? const []) {
      for (final item in categoria['itens'] as List? ?? const []) {
        final produto = Map<String, dynamic>.from(item as Map);
        if (int.tryParse('${produto['produto_id']}') == produtoId) {
          produto['vendas_habilitadas'] =
              cardapio['vendas_habilitadas'] != false;
          return produto;
        }
      }
    }
    throw Exception(
      'Este produto não está disponível no cardápio publicado desta loja.',
    );
  }

  Future<Map<String, dynamic>> buscarQuantidadeVendidaLote({
    required int loteId,
  }) async {
    final response = await http.get(
      Uri.parse('$baseUrl/eventos/lotes/$loteId/quantidade-vendida'),
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extrairMensagemHttp(response));
    }

    return Map<String, dynamic>.from(jsonDecode(response.body));
  }
}
