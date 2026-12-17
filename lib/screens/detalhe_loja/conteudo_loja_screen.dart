import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_config.dart';
import '../../models/loja.dart';
import '../../services/api_service.dart';
import '../../utils/app_snackbar.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../widgets/clubbar_page_header.dart';

class ConteudoLojaScreen extends StatefulWidget {
  final Loja loja;

  const ConteudoLojaScreen({super.key, required this.loja});

  @override
  State<ConteudoLojaScreen> createState() => _ConteudoLojaScreenState();
}

class _ConteudoLojaScreenState extends State<ConteudoLojaScreen> {
  final _api = ApiService();
  bool _carregando = true;
  String? _erro;
  Map<String, dynamic> _conteudo = const {};
  Loja? _dadosLoja;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  List<Map<String, dynamic>> _lista(String chave) =>
      (_conteudo[chave] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

  String _url(dynamic valor) {
    final caminho = (valor ?? '').toString().trim();
    if (caminho.isEmpty || caminho.startsWith('http')) return caminho;
    return '${AppConfig.apiBaseUrl}${caminho.startsWith('/') ? '' : '/'}$caminho';
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final resultados = await Future.wait([
        _api.buscarConteudoPublicoLoja(widget.loja.id),
        _api.buscarDadosLoja(widget.loja.id),
      ]);
      if (!mounted) return;
      setState(() {
        _conteudo = resultados[0] as Map<String, dynamic>;
        _dadosLoja = resultados[1] as Loja;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _erro = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _abrirLink(String link) async {
    final uri = Uri.tryParse(link);
    if (uri == null ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) AppSnackBar.erro(context, 'Não foi possível abrir o vídeo.');
    }
  }

  void _abrirFoto(String url) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: SizedBox(
                width: double.infinity,
                height: MediaQuery.sizeOf(context).height * .75,
                child: Image.network(url, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              right: 6,
              top: 6,
              child: IconButton.filled(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _titulo(String texto, IconData icone) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Icon(icone, color: Colors.blue.shade700),
        const SizedBox(width: 8),
        Text(
          texto,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
        ),
      ],
    ),
  );

  Widget _card({required Widget child}) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.grey.shade200),
    ),
    child: child,
  );

  String _telefoneFormatado(String telefone) {
    var numeros = telefone.replaceAll(RegExp(r'\D'), '');
    if (numeros.length > 11 && numeros.startsWith('55')) {
      numeros = numeros.substring(2);
    }
    if (numeros.length == 11) {
      return '(${numeros.substring(0, 2)}) '
          '${numeros.substring(2, 7)}-${numeros.substring(7)}';
    }
    if (numeros.length == 10) {
      return '(${numeros.substring(0, 2)}) '
          '${numeros.substring(2, 6)}-${numeros.substring(6)}';
    }
    return telefone.trim();
  }

  String _enderecoCompleto(Loja loja) {
    final linhaEndereco = [
      loja.endereco.trim(),
      loja.numero.trim(),
      loja.complemento.trim(),
    ].where((texto) => texto.isNotEmpty).join(', ');
    final localidade = [
      loja.bairro.trim(),
      loja.cidade.trim(),
      loja.sgEstado.trim(),
    ].where((texto) => texto.isNotEmpty).join(' - ');
    return [
      linhaEndereco,
      localidade,
    ].where((texto) => texto.isNotEmpty).join(' • ');
  }

  Widget _informacaoContato({
    required String titulo,
    required String valor,
    required IconData icone,
    required Color cor,
  }) {
    final informado = valor.trim().isNotEmpty;
    final corDestaque = informado ? cor : Colors.grey.shade600;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .85),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: corDestaque.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icone, size: 18, color: corDestaque),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  informado ? valor.trim() : 'Não informado',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.3,
                    fontWeight: informado ? FontWeight.w600 : FontWeight.w400,
                    color: informado ? Colors.black87 : Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _contatosLoja(Loja loja) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: LayoutBuilder(
      builder: (context, constraints) {
        const espaco = 10.0;
        final largura = constraints.maxWidth;
        final duasColunas = largura >= 400;
        final larguraContato = duasColunas ? (largura - espaco) / 2 : largura;
        final larguraDetalhe = largura >= 720 ? larguraContato : largura;

        return Wrap(
          spacing: espaco,
          runSpacing: espaco,
          children: [
            SizedBox(
              width: larguraContato,
              child: _informacaoContato(
                titulo: 'WhatsApp',
                valor: _telefoneFormatado(loja.nrtelloja),
                icone: Icons.chat_bubble_outline_rounded,
                cor: Colors.green.shade700,
              ),
            ),
            SizedBox(
              width: larguraContato,
              child: _informacaoContato(
                titulo: 'Instagram',
                valor: loja.instagram,
                icone: Icons.camera_alt_outlined,
                cor: Colors.blue.shade700,
              ),
            ),
            SizedBox(
              width: larguraDetalhe,
              child: _informacaoContato(
                titulo: 'E-mail',
                valor: loja.emailContato,
                icone: Icons.mail_outline_rounded,
                cor: Colors.blue.shade700,
              ),
            ),
            SizedBox(
              width: larguraDetalhe,
              child: _informacaoContato(
                titulo: 'Endereço',
                valor: _enderecoCompleto(loja),
                icone: Icons.location_on_outlined,
                cor: Colors.blue.shade700,
              ),
            ),
          ],
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final loja = _dadosLoja ?? widget.loja;
    final descricao = (_conteudo['dsdetalhadaloja'] ?? '').toString().trim();
    final fotos = _lista('fotos');
    final videos = _lista('videos');
    final vazio = descricao.isEmpty && fotos.isEmpty && videos.isEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      appBar: ClubbarAppBar(
        titulo: 'Conteúdo do estabelecimento',
        tituloAlinhadoEsquerda: true,
        mostrarVoltar: true,
        mostrarSessao: false,
      ),
      body: Column(
        children: [
          ClubbarPageHeader(
            titulo: loja.nome,
            subtitulo: '',
            imagemAvatarUrl: loja.imagemUrl,
            icone: Icons.storefront_rounded,
            tamanhoAvatar: 52,
            maxLinhasTitulo: 2,
          ),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : _erro != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_erro!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: _carregar,
                            child: const Text('Tentar novamente'),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _carregar,
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        _contatosLoja(loja),
                        if (vazio)
                          _card(
                            child: const Column(
                              children: [
                                Icon(Icons.photo_library_outlined, size: 48),
                                SizedBox(height: 10),
                                Text(
                                  'O estabelecimento ainda não adicionou conteúdo.',
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        if (descricao.isNotEmpty)
                          _card(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _titulo('Sobre', Icons.storefront_rounded),
                                Text(
                                  descricao,
                                  style: const TextStyle(height: 1.45),
                                ),
                              ],
                            ),
                          ),
                        if (fotos.isNotEmpty)
                          _card(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _titulo(
                                  'Galeria de fotos',
                                  Icons.photo_library_rounded,
                                ),
                                GridView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: fotos.length,
                                  gridDelegate:
                                      const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 3,
                                        crossAxisSpacing: 8,
                                        mainAxisSpacing: 8,
                                      ),
                                  itemBuilder: (context, index) {
                                    final foto = fotos[index];
                                    final url = _url(foto['url']);
                                    return InkWell(
                                      onTap: () => _abrirFoto(url),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: Image.network(
                                          url,
                                          fit: BoxFit.cover,
                                          errorBuilder:
                                              (
                                                context,
                                                error,
                                                stackTrace,
                                              ) => const ColoredBox(
                                                color: Color(0xFFEEEEEE),
                                                child: Icon(
                                                  Icons.broken_image_outlined,
                                                ),
                                              ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        if (videos.isNotEmpty)
                          _card(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _titulo('Vídeos', Icons.play_circle_rounded),
                                ...videos.map(
                                  (video) => ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const CircleAvatar(
                                      child: Icon(Icons.play_arrow_rounded),
                                    ),
                                    title: Text(
                                      '${video['titulo'] ?? 'Vídeo do estabelecimento'}',
                                    ),
                                    subtitle: Text(
                                      '${video['url'] ?? ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: const Icon(
                                      Icons.open_in_new_rounded,
                                    ),
                                    onTap: () =>
                                        _abrirLink('${video['url'] ?? ''}'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
