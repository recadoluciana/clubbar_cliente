import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_config.dart';
import '../../models/loja.dart';
import '../../models/loja_horario.dart';
import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../agenda/agenda_eventos_screen.dart';
import '../produtos_loja/produtos_loja_screen.dart';
import '../../services/main_navigation_controller.dart';
import '../../services/cart_badge_notifier.dart';
import '../../services/carteira_badge_notifier.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../widgets/clubbar_contact_links.dart';
import '../../utils/app_snackbar.dart';
import 'conteudo_loja_screen.dart';

class DetalheLojaScreen extends StatefulWidget {
  final Loja loja;

  const DetalheLojaScreen({super.key, required this.loja});

  @override
  State<DetalheLojaScreen> createState() => _DetalheLojaScreenState();
}

class _DetalheLojaScreenState extends State<DetalheLojaScreen> {
  final ApiService _apiService = ApiService();
  final AuthStorage _authStorage = AuthStorage();
  late final Future<List<LojaHorario>> _horariosFuture;
  bool? _temAgenda;
  bool? _temCardapio;
  String _emailContato = '';
  String _whatsappContato = '';
  Timer? _relogio;
  Loja get loja => widget.loja;

  @override
  void initState() {
    super.initState();
    _emailContato = loja.emailContato;
    _whatsappContato = loja.whatsapp;
    _carregarContatos();
    _horariosFuture = _apiService.buscarHorariosLoja(loja.id);
    _verificarAgenda();
    _verificarCardapio();
    _relogio = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    CartBadgeNotifier.atualizarItensDaLojaSelecionada(0);
    CarteiraBadgeNotifier.atualizarItensDaLojaSelecionada(0);
    _carregarQuantidadeCarrinhoLoja();
    _carregarQuantidadeCarteiraLoja();
  }

  Future<void> _carregarContatos() async {
    try {
      final dados = await _apiService.buscarDadosLoja(loja.id);
      if (!mounted) return;
      setState(() {
        if (dados.emailContato.trim().isNotEmpty) {
          _emailContato = dados.emailContato;
        }
        if (dados.whatsapp.trim().isNotEmpty) {
          _whatsappContato = dados.whatsapp;
        }
      });
    } catch (_) {
      // Mantém os contatos já recebidos quando a consulta falhar.
    }
  }

  Future<void> _verificarAgenda() async {
    var disponivel = true;
    try {
      disponivel = (await _apiService.buscarEventosPorLoja(loja.id)).isNotEmpty;
    } catch (_) {
      // Mantém o acesso à tela para que o cliente possa tentar novamente.
    }
    if (mounted) setState(() => _temAgenda = disponivel);
  }

  Future<void> _verificarCardapio() async {
    var disponivel = true;
    try {
      final cardapio = await _apiService.buscarCardapioPublicado(
        loja.id,
        somenteDisponibilidade: true,
      );
      final respostaRapida = cardapio['disponivel'];
      if (respostaRapida is bool) {
        disponivel = respostaRapida;
      } else {
        // Compatibilidade temporária com versões anteriores da API.
        final categorias = cardapio['categorias'];
        disponivel =
            categorias is List &&
            categorias.any((categoria) {
              if (categoria is! Map || categoria['itens'] is! List) return false;
              return (categoria['itens'] as List).any(
                (item) =>
                    item is Map &&
                    '${item['sitproduto'] ?? ''}'.toUpperCase() == 'ATIVO',
              );
            });
      }
    } catch (e) {
      if (e.toString().toLowerCase().contains('nenhum cardápio publicado')) {
        disponivel = false;
      }
    }
    if (mounted) setState(() => _temCardapio = disponivel);
  }

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
  }

  Future<void> _carregarQuantidadeCarrinhoLoja() async {
    try {
      final clienteId = await _authStorage.obterClienteId();
      if (clienteId == null || clienteId == 0) {
        CartBadgeNotifier.atualizarItensDaLojaSelecionada(0);
        return;
      }

      final carrinho = await _apiService.buscarCarrinho(
        clienteId: clienteId,
        organizacaoId: loja.organizacaoId,
        lojaId: loja.id,
      );
      final itens = carrinho['itens'];
      final quantidade = itens is List
          ? itens.fold<int>(
              0,
              (total, item) => total + (int.tryParse('${item['qt']}') ?? 1),
            )
          : 0;

      if (mounted) {
        CartBadgeNotifier.atualizarItensDaLojaSelecionada(quantidade);
      }
    } catch (_) {
      if (mounted) CartBadgeNotifier.atualizarItensDaLojaSelecionada(0);
    }
  }

  Future<void> _carregarQuantidadeCarteiraLoja() async {
    try {
      final clienteId = await _authStorage.obterClienteId();
      if (clienteId == null || clienteId == 0) {
        CarteiraBadgeNotifier.atualizarItensDaLojaSelecionada(0);
        return;
      }

      final itens = await _apiService.buscarPendentes(
        clienteId: clienteId,
        lojaId: loja.id,
      );
      final quantidade = itens.fold<int>(
        0,
        (total, item) =>
            total + (int.tryParse('${item['qtitvenda'] ?? 0}') ?? 0),
      );

      if (mounted) {
        CarteiraBadgeNotifier.atualizarItensDaLojaSelecionada(quantidade);
      }
    } catch (_) {
      if (mounted) {
        CarteiraBadgeNotifier.atualizarItensDaLojaSelecionada(0);
      }
    }
  }

  Future<void> abrirInstagram(BuildContext context) async {
    final handle = loja.instagram.replaceAll('@', '').trim();

    if (handle.isEmpty) {
      AppSnackBar.aviso(context, 'Instagram não informado');
      return;
    }

    final uriApp = Uri.parse('instagram://user?username=$handle');
    final uriWeb = Uri.parse('https://instagram.com/$handle');

    if (await canLaunchUrl(uriApp)) {
      await launchUrl(uriApp, mode: LaunchMode.externalApplication);
      return;
    }

    if (await canLaunchUrl(uriWeb)) {
      await launchUrl(uriWeb, mode: LaunchMode.externalApplication);
      return;
    }

    if (context.mounted) {
      AppSnackBar.erro(context, 'Não foi possível abrir o Instagram.');
    }
  }

  Future<void> _compartilharLoja(BuildContext botaoContext) async {
    final cidadeEstado = loja.sgEstado.isNotEmpty
        ? '${loja.cidade} - ${loja.sgEstado}'
        : loja.cidade;
    final endereco = [
      loja.endereco.trim(),
      loja.numero.trim(),
    ].where((texto) => texto.isNotEmpty).join(', ');

    final texto =
        '''
🍻 ${loja.nome}

📍 $endereco
${loja.bairro}
$cidadeEstado

🍺 Conheça esta casa pelo Clubbar

${AppConfig.appWebUrl}/?loja_id=${loja.id}
''';

    final convite = texto.trim();
    final caixa = botaoContext.findRenderObject();
    final origem = caixa is RenderBox && caixa.hasSize
        ? caixa.localToGlobal(Offset.zero) & caixa.size
        : null;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            const Expanded(child: Text('Compartilhar estabelecimento')),
            IconButton(
              tooltip: 'Fechar',
              onPressed: () => Navigator.pop(dialogContext),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        content: const Text('Escolha como deseja enviar o convite.'),
        actions: [
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: () async {
                    try {
                      await Clipboard.setData(ClipboardData(text: convite));
                      if (!dialogContext.mounted || !mounted) return;
                      Navigator.pop(dialogContext);
                      AppSnackBar.sucesso(
                        context,
                        'Convite copiado. Agora é só colar onde desejar.',
                      );
                    } catch (_) {
                      if (mounted) {
                        AppSnackBar.erro(
                          context,
                          'Não foi possível copiar o convite.',
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.copy),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Copiar convite', maxLines: 1),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    try {
                      final abriu = await launchUrl(
                        Uri.https('wa.me', '/', {'text': convite}),
                        mode: LaunchMode.externalApplication,
                      );
                      if (!dialogContext.mounted || !mounted) return;
                      if (abriu) {
                        Navigator.pop(dialogContext);
                      } else {
                        AppSnackBar.erro(
                          context,
                          'Não foi possível abrir o WhatsApp. Você pode copiar o convite.',
                        );
                      }
                    } catch (_) {
                      if (mounted) {
                        AppSnackBar.erro(
                          context,
                          'Não foi possível abrir o WhatsApp. Você pode copiar o convite.',
                        );
                      }
                    }
                  },
                  icon: const FaIcon(FontAwesomeIcons.whatsapp),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('WhatsApp', maxLines: 1),
                  ),
                ),
              ),
            ],
          ),
          if (!kIsWeb)
            TextButton.icon(
              onPressed: () async {
                Navigator.pop(dialogContext);
                try {
                  await Share.share(
                    convite,
                    subject: 'Conheça ${loja.nome} no Clubbar',
                    sharePositionOrigin: origem,
                  );
                } catch (_) {
                  if (mounted) {
                    AppSnackBar.erro(
                      context,
                      'Não foi possível compartilhar esta loja.',
                    );
                  }
                }
              },
              icon: const Icon(Icons.ios_share_rounded),
              label: const Text('Mais opções'),
            ),
        ],
      ),
    );
  }

  Widget _imagemRede({
    required String url,
    required BoxFit fit,
    required IconData fallbackIcon,
  }) {
    if (url.trim().isEmpty) {
      return Container(
        color: Colors.grey.shade300,
        alignment: Alignment.center,
        child: Icon(fallbackIcon, size: 48, color: Colors.grey.shade600),
      );
    }

    return Image.network(
      url,
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, _, _) => Container(
        color: Colors.grey.shade300,
        alignment: Alignment.center,
        child: Icon(fallbackIcon, size: 48, color: Colors.grey.shade600),
      ),
    );
  }

  Widget _cabecalhoImagens() {
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 700),
      tween: Tween<double>(begin: 0.95, end: 1.0),
      curve: Curves.easeOut,
      builder: (context, scale, child) {
        return Opacity(
          opacity: scale,
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: SizedBox(
        height: 260,
        width: double.infinity,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Positioned.fill(
              bottom: 46,
              child: _imagemRede(
                url: loja.fachadaUrl,
                fit: BoxFit.cover,
                fallbackIcon: Icons.storefront_rounded,
              ),
            ),
            Positioned(
              left: 20,
              bottom: 0,
              child: Container(
                width: 98,
                height: 98,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .18),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: _imagemRede(
                    url: loja.imagemUrl,
                    fit: BoxFit.cover,
                    fallbackIcon: Icons.local_bar_rounded,
                  ),
                ),
              ),
            ),
            Positioned(
              right: 20,
              bottom: 0,
              child: Builder(
                builder: (shareContext) => TextButton.icon(
                  onPressed: () => _compartilharLoja(shareContext),
                  icon: const Icon(Icons.ios_share_rounded),
                  label: const Text('Compartilhar'),
                  style: TextButton.styleFrom(foregroundColor: Colors.blue.shade700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _enderecoCompleto() {
    String endereco = '';

    if (loja.endereco.trim().isNotEmpty) {
      endereco += loja.endereco.trim();
    }

    if (loja.numero.trim().isNotEmpty) {
      endereco += endereco.isEmpty
          ? loja.numero.trim()
          : ', ${loja.numero.trim()}';
    }

    if (loja.bairro.trim().isNotEmpty) {
      if (endereco.isNotEmpty) endereco += ' - ';
      endereco += loja.bairro.trim();
    }

    final cidadeEstado = [
      if (loja.cidade.trim().isNotEmpty) loja.cidade.trim(),
      if (loja.sgEstado.trim().isNotEmpty) loja.sgEstado.trim(),
    ].join(' - ');

    if (cidadeEstado.isNotEmpty) {
      endereco += '\n$cidadeEstado';
    }

    if (endereco.isEmpty) {
      return 'Endereço não informado';
    }

    return endereco;
  }

  String _telefoneFormatado() {
    var numeros = loja.nrtelloja.replaceAll(RegExp(r'\D'), '');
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
    return loja.nrtelloja.trim();
  }

  Future<void> _mostrarHorarios(
    BuildContext context,
    List<LojaHorario> horarios,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Horários de ${loja.nome}',
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              if (loja.aberto24x7)
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.schedule_rounded, color: Colors.blue),
                  title: Text('Aberto 24 horas'),
                  subtitle: Text('Todos os dias da semana'),
                )
              else if (horarios.isEmpty)
                const Text('Horário de atendimento não definido.')
              else
                ...horarios.map(
                  (item) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.nomeDia),
                    trailing: Text(
                      item.fechado
                          ? 'Fechado'
                          : '${item.horaAbertura ?? '--:--'} às '
                                '${item.horaFechamento ?? '--:--'}'
                                '${item.fechaDiaSeguinte ? ' (+1 dia)' : ''}',
                      style: TextStyle(
                        color: item.fechado
                            ? Colors.grey
                            : Colors.blue.shade700,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _horarioAtendimento(BuildContext context) {
    if (loja.aberto24x7) {
      return const Row(
        children: [
          Icon(Icons.access_time),
          SizedBox(width: 8),
          Expanded(child: Text('Aberto 24 horas, todos os dias da semana')),
        ],
      );
    }
    return FutureBuilder<List<LojaHorario>>(
      future: _horariosFuture,
      builder: (context, snapshot) {
        final horarios = snapshot.data ?? const <LojaHorario>[];
        final carregando = snapshot.connectionState == ConnectionState.waiting;
        return TextButton.icon(
          onPressed: carregando || snapshot.hasError
              ? null
              : () => _mostrarHorarios(context, horarios),
          icon: const Icon(Icons.access_time),
          label: Text(snapshot.hasError
              ? 'Não foi possível carregar os horários'
              : carregando ? 'Carregando horários...' : 'Horário de funcionamento'),
        );
      },
    );
  }

  Widget _indicadoresLoja() {
    return FutureBuilder<List<LojaHorario>>(
      future: _horariosFuture,
      builder: (context, snapshot) {
        final bool? aberta = loja.aberto24x7
            ? true
            : snapshot.hasData
            ? lojaAbertaAgora(snapshot.data!, DateTime.now())
            : null;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _indicador(
              aberta == null
                  ? snapshot.connectionState == ConnectionState.waiting
                        ? 'Consultando horário'
                        : 'Horário indisponível'
                  : aberta
                  ? 'Aberto agora'
                  : 'Fechado agora',
              aberta == null
                  ? Icons.schedule
                  : aberta
                  ? Icons.check_circle_outline
                  : Icons.access_time,
              aberta == null
                  ? Colors.grey
                  : aberta
                  ? Colors.green
                  : Colors.red,
            ),
            _indicador(
              loja.permiteEntrega ? 'Possui delivery' : 'Não possui delivery',
              Icons.delivery_dining,
              loja.permiteEntrega ? Colors.blue : Colors.grey,
            ),
          ],
        );
      },
    );
  }

  Widget _indicador(String texto, IconData icone, MaterialColor cor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cor.shade50,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 16, color: cor.shade700),
          const SizedBox(width: 5),
          Text(
            texto,
            style: TextStyle(color: cor.shade700, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),

      appBar: ClubbarAppBar(
        titulo: loja.nome,
        mostrarVoltar: true,
        onVoltar: MainNavigationController.irParaHome,
        mostrarSessao: false,
        mostrarCarrinho: false,
      ),

      // 🔥 BODY SEM PADDING GLOBAL
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _cabecalhoImagens(),

          // 🔥 CONTEÚDO COM PADDING
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _indicadoresLoja(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_enderecoCompleto())),
                  ],
                ),

                const SizedBox(height: 8),

                InkWell(
                  onTap: () => abrirInstagram(context),
                  child: Row(
                    children: [
                      const Icon(Icons.alternate_email),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          loja.instagram.isEmpty
                              ? 'Instagram não informado'
                              : loja.instagram,
                          style: TextStyle(
                            color: loja.instagram.isEmpty
                                ? Colors.grey
                                : Colors.blue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                if (loja.nrtelloja.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.phone_outlined),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_telefoneFormatado())),
                    ],
                  ),
                ],

                const SizedBox(height: 8),

                _horarioAtendimento(context),
                const SizedBox(height: 12),

                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      MainNavigationController.abrirTela(
                        ConteudoLojaScreen(loja: loja),
                      );
                    },
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text('Sobre ${loja.nome}'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.blue.shade700,
                      side: BorderSide(color: Colors.blue.shade600),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),

                if (_temAgenda == true || _temCardapio == true) ...[
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      if (_temAgenda == true)
                        Expanded(
                          child: _menuCard(
                            titulo: 'Agenda',
                            icone: Icons.confirmation_number_rounded,
                            cor: Colors.blue,
                            onTap: () {
                              MainNavigationController.abrirTela(
                                AgendaEventosScreen(loja: loja),
                              );
                            },
                          ),
                        ),
                      if (_temAgenda == true && _temCardapio == true)
                        const SizedBox(width: 14),
                      if (_temCardapio == true)
                        Expanded(
                          child: _menuCard(
                            titulo: 'Cardápio',
                            icone: Icons.local_drink_rounded,
                            cor: Colors.amber,
                            onTap: () {
                              MainNavigationController.abrirTela(
                                ProdutosLojaScreen(loja: loja),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ],
                if ((_temAgenda == true || _temCardapio == true) &&
                    (_emailContato.trim().isNotEmpty || _whatsappContato.trim().isNotEmpty))
                  const SizedBox(height: 12),
                ClubbarContactLinks(
                  emailEstabelecimento: _emailContato,
                  whatsappEstabelecimento: _whatsappContato,
                  centralizado: true,
                  cor: Theme.of(context).colorScheme.primary,
                  titulo: 'Precisa de ajuda? Fale com o estabelecimento.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _menuCard({
    required String titulo,
    required IconData icone,
    required Color cor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: 76,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icone, color: cor, size: 28),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
