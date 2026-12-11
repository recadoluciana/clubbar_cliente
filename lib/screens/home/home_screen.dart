import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:audioplayers/audioplayers.dart';

import '../../models/evento.dart';
import '../../models/evento_lote.dart';
import '../../models/loja.dart';
import '../../models/loja_horario.dart';
import '../../models/produto.dart';
import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../cortesias/cortesias_disponiveis_screen.dart';
import '../detalhe_evento/detalhe_evento_screen.dart';
import '../detalhe_loja/detalhe_loja_screen.dart';
import '../login/login_screen.dart';
import '../produtos_loja/produto_compartilhado_screen.dart';
import '../../services/main_navigation_controller.dart';
import '../../utils/app_snackbar.dart';
import '../../utils/horario_brasil.dart';
import 'indicacao_ingressos_evento.dart';
import 'controle_audio_carrossel.dart';
import 'reprodutor_web.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin, WidgetsBindingObserver {
  final authStorage = AuthStorage();
  final apiService = ApiService();

  final PageController _pageController = PageController(viewportFraction: 1);
  final TextEditingController _buscaCtrl = TextEditingController();

  Timer? _timer;
  Timer? _timerHorarios;
  final Map<int, Future<List<LojaHorario>>> _horariosLojas = {};
  final Map<int, Future<List<EventoLote>>> _lotesEventos = {};
  bool _abrindoLoja = false;
  late final AnimationController _animacaoCortesias;
  late final Animation<double> _opacidadeCortesias;
  int _paginaAtual = 0;
  final AudioPlayer _reprodutor = AudioPlayer();
  final AudioPlayer _vozEvento = AudioPlayer();
  final ReprodutorWeb? _reprodutorWeb = criarReprodutorWeb();
  StreamSubscription<void>? _fimNarracao;
  bool _narrando = false;
  late final ControleAudioCarrossel _controleAudio = ControleAudioCarrossel(
    tocar: (url) => _reprodutorWeb?.tocarMusica(url) ?? _reprodutor.play(UrlSource(url)),
    parar: () => _reprodutorWeb?.pararMusica() ?? _reprodutor.stop(),
    definirVolume: (valor) => _reprodutorWeb?.definirVolume(valor) ?? _reprodutor.setVolume(valor),
    pararNarracao: () async {
      _narrando = false;
      if (_reprodutorWeb != null) {
        await _reprodutorWeb.pararVoz();
        return;
      }
      await _fimNarracao?.cancel();
      _fimNarracao = null;
      await _vozEvento.stop();
    },
    tocarNarracao: (url, terminou) async {
      _narrando = true;
      if (_reprodutorWeb != null) {
        try {
          await _reprodutorWeb.tocarVoz(url, () {
            _narrando = false;
            terminou();
          });
        } catch (_) {
          _narrando = false;
          rethrow;
        }
        return;
      }
      _fimNarracao = _vozEvento.onPlayerComplete.listen((_) {
        _narrando = false;
        terminou();
      });
      try {
        await _vozEvento.play(UrlSource(url));
      } catch (_) {
        _narrando = false;
        await _fimNarracao?.cancel();
        _fimNarracao = null;
        rethrow;
      }
    },
  );
  bool _somAtivo = false;

  bool carregando = true;
  bool logado = false;
  String? erro;
  String? erroEventos;
  String? erroLojas;
  String? erroProdutos;
  String nomeCliente = '';
  String termoBusca = '';

  List<Evento> eventos = [];
  List<Evento> eventosCarrossel = [];
  List<Evento> eventosComCortesias = [];
  List<Loja> lojasComCortesias = [];
  List<Loja> lojas = [];
  List<Produto> produtosMaisVendidos = [];
  List<Map<String, dynamic>> campanhasParticipantes = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MainNavigationController.telaInterna.addListener(_verificarNavegacao);
    MainNavigationController.abaIndex.addListener(_verificarNavegacao);
    _timerHorarios = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() { _lotesEventos.clear(); });
    });
    _animacaoCortesias = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacidadeCortesias = Tween<double>(begin: .58, end: 1).animate(
      CurvedAnimation(parent: _animacaoCortesias, curve: Curves.easeInOut),
    );
    carregarHome();
  }

  Future<void> carregarHome() async {
    setState(() {
      _horariosLojas.clear();
      _lotesEventos.clear();
      carregando = true;
      erro = null;
      erroEventos = null;
      erroLojas = null;
      erroProdutos = null;
    });

    try {
      final token = await authStorage.obterToken();
      final nome = await authStorage.obterNmcliente();
      logado = token != null && token.isNotEmpty;
      nomeCliente = nome ?? '';

      final lojasFuture = apiService.buscarLojas();
      final eventosFuture = apiService.buscarEventos();
      final cortesiasFuture = apiService.buscarEventosComCortesiasDisponiveis();
      final produtosFuture = apiService.buscarProdutosMaisVendidos(limite: 10);
      final campanhasFuture = apiService.buscarCampanhasParticipantes();

      try {
        lojas = await lojasFuture;
      } catch (e) {
        lojas = [];
        erroLojas = apiService.mensagemErroAmigavel(e);
      }

      try {
        eventos = await eventosFuture;
        eventosCarrossel = List.unmodifiable(eventos);
      } catch (e) {
        eventos = [];
        eventosCarrossel = [];
        erroEventos = apiService.mensagemErroAmigavel(e);
      }

      try {
        eventosComCortesias = await cortesiasFuture;
      } catch (_) {
        eventosComCortesias = [];
      }

      final clienteId = logado ? await authStorage.obterClienteId() : null;
      final lojasDisponiveis = <Loja>[];
      for (var inicio = 0; inicio < lojas.length; inicio += 8) {
        final lote = lojas.skip(inicio).take(8);
        final resultados = await Future.wait(
          lote.map((loja) async {
            try {
              final ofertas = await apiService.beneficiosProdutosAtivos(
                lojaId: loja.id,
                clienteId: clienteId,
              );
              return ofertas.any(
                    (oferta) =>
                        oferta['tipo'] == 'CORTESIA' &&
                        oferta['disponivel_para_cliente'] != false,
                  )
                  ? loja
                  : null;
            } catch (_) {
              return null;
            }
          }),
        );
        lojasDisponiveis.addAll(resultados.whereType<Loja>());
      }
      lojasComCortesias = lojasDisponiveis;

      try {
        produtosMaisVendidos = await produtosFuture;
      } catch (e) {
        produtosMaisVendidos = [];
        erroProdutos = apiService.mensagemErroAmigavel(e);
      }

      try {
        campanhasParticipantes = await campanhasFuture;
      } catch (_) {
        campanhasParticipantes = [];
      }

      _paginaAtual = 0;
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (_pageController.hasClients) {
            _pageController.jumpToPage(0);
          }
          iniciarCarousel();
        });
      }
    } catch (e) {
      erro = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) {
        setState(() {
          carregando = false;
        });
      }
    }
  }

  String _normalizar(String texto) {
    return texto
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[áàâãä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[íìîï]'), 'i')
        .replaceAll(RegExp(r'[óòôõö]'), 'o')
        .replaceAll(RegExp(r'[úùûü]'), 'u')
        .replaceAll('ç', 'c');
  }

  List<Evento> get eventosFiltrados {
    if (termoBusca.trim().isEmpty) return eventos;

    final q = _normalizar(termoBusca);

    return eventos.where((evento) {
      final titulo = _normalizar(evento.titulo);
      final local = _normalizar(evento.local);
      final data = _normalizar(evento.data);
      final atracoes = evento.atracoes
          .map((atracao) => _normalizar(atracao.nome))
          .join(' ');

      return titulo.contains(q) ||
          local.contains(q) ||
          data.contains(q) ||
          atracoes.contains(q);
    }).toList();
  }

  List<Evento> get destaquesFiltrados {
    if (termoBusca.trim().isEmpty) return eventosCarrossel;
    return eventosFiltrados;
  }

  List<Loja> get lojasFiltradas {
    if (termoBusca.trim().isEmpty) return lojas;

    final q = _normalizar(termoBusca);

    return lojas.where((loja) {
      final nome = _normalizar(loja.nome);
      final endereco = _normalizar(loja.endereco);
      final bairro = _normalizar(loja.bairro);
      final cidade = _normalizar(loja.cidade);
      final instagram = _normalizar(loja.instagram);
      final estilosMusicais = _normalizar(
        loja.estilosMusicais.isNotEmpty
            ? loja.estilosMusicais.join(' ')
            : loja.dsestiloloja,
      );

      return nome.contains(q) ||
          endereco.contains(q) ||
          bairro.contains(q) ||
          cidade.contains(q) ||
          instagram.contains(q) ||
          estilosMusicais.contains(q);
    }).toList();
  }

  void iniciarCarousel() {
    _timer?.cancel();

    if (destaquesFiltrados.length <= 1) return;

    _timer = Timer.periodic(Duration(seconds: _somAtivo ? 15 : 4), (_) {
      if (!mounted) return;
      if (destaquesFiltrados.length <= 1) return;
      if (!_pageController.hasClients) return;
      if (_narrando) return;

      _paginaAtual = (_paginaAtual + 1) % destaquesFiltrados.length;

      _pageController.animateToPage(
        _paginaAtual,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  void _moverCarrossel(int direcao) {
    final total = destaquesFiltrados.length;
    if (total <= 1 || !_pageController.hasClients) return;

    final proximaPagina = (_paginaAtual + direcao + total) % total;
    _pageController.animateToPage(
      proximaPagina,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  Widget _setaCarrossel({
    required IconData icone,
    required String descricao,
    required VoidCallback onPressed,
  }) => Material(
    color: Colors.black.withValues(alpha: .5),
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onPressed,
      child: Semantics(
        button: true,
        label: descricao,
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(icone, color: Colors.white, size: 24),
        ),
      ),
    ),
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    MainNavigationController.telaInterna.removeListener(_verificarNavegacao);
    MainNavigationController.abaIndex.removeListener(_verificarNavegacao);
    _controleAudio.encerrar().whenComplete(() async {
      await _reprodutor.dispose();
      await _vozEvento.dispose();
      await _reprodutorWeb?.encerrar();
    }).catchError((Object _) {});
    _timer?.cancel();
    _timerHorarios?.cancel();
    _animacaoCortesias.dispose();
    _pageController.dispose();
    _buscaCtrl.dispose();
    super.dispose();
  }

  void _verificarNavegacao() {
    if (MainNavigationController.telaInterna.value != null ||
        MainNavigationController.abaIndex.value != 0) {
      _silenciar();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _silenciar();
  }

  void _silenciar() {
    _controleAudio.silenciar().catchError((Object _) {});
    if (_somAtivo && mounted) {
      setState(() => _somAtivo = false);
      iniciarCarousel();
    }
  }

  Future<void> _tocarEventoAtual() {
    final itens = destaquesFiltrados;
    final url = _paginaAtual < itens.length ? itens[_paginaAtual].audioUrl : '';
    final narracao = _paginaAtual < itens.length ? itens[_paginaAtual].narracaoUrl : '';
    return _controleAudio.selecionar(url, narracao: narracao).catchError((Object _) {
        if (mounted && _somAtivo) {
          AppSnackBar.erro(context, 'Não foi possível reproduzir o áudio deste evento. O som continua ativado.');
        }
    });
  }

  Widget _statusFuncionamento(Loja loja) {
    return FutureBuilder<List<LojaHorario>>(
      future: loja.aberto24x7
          ? null
          : _horariosLojas.putIfAbsent(
              loja.id,
              () => apiService.buscarHorariosLoja(loja.id),
            ),
      builder: (context, snapshot) {
        final bool? aberto = loja.aberto24x7
            ? true
            : snapshot.hasData
            ? lojaAbertaAgora(snapshot.data!, DateTime.now())
            : null;
        final cor = aberto == null
            ? Colors.grey
            : aberto
            ? Colors.green
            : Colors.red;
        final texto = loja.aberto24x7
            ? 'Aberto 24 horas (seg-dom)'
            : aberto == null
            ? snapshot.connectionState == ConnectionState.waiting
                  ? 'Consultando horário'
                  : 'Horário indisponível'
            : aberto
            ? 'Aberto agora'
            : 'Fechado agora';
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: cor.shade50,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            texto,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: cor.shade700,
              fontSize: 11,
              fontWeight: loja.aberto24x7 ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        );
      },
    );
  }

  Future<void> sair() async {
    await authStorage.limparToken();

    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const LoginScreen(mostrarVoltar: false),
      ),
      (_) => false,
    );
  }

  String formatarDataEvento(String valor) {
    if (valor.trim().isEmpty) return 'Data não informada';

    try {
      final data = HorarioBrasil.deTextoBrasil(valor);
      if (data == null) return valor;
      return DateFormat('dd/MM/yyyy - HH:mm').format(data);
    } catch (_) {
      return valor;
    }
  }

  Widget _imagemSegura({
    required String url,
    required double width,
    required double height,
    required IconData fallbackIcon,
    BoxFit fit = BoxFit.cover,
    double borderRadius = 0,
  }) {
    if (url.isEmpty) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Colors.grey.shade300,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        alignment: Alignment.center,
        child: Icon(fallbackIcon, size: 40),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, error) {
          debugPrint('ERRO AO CARREGAR IMAGEM: $error');
          debugPrint('URL DA IMAGEM: $url');
          return Container(
            width: width,
            height: height,
            color: Colors.grey.shade300,
            alignment: Alignment.center,
            child: Icon(fallbackIcon, size: 40),
          );
        },
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Container(
            width: width,
            height: height,
            color: Colors.grey.shade200,
            alignment: Alignment.center,
            child: const CircularProgressIndicator(strokeWidth: 2),
          );
        },
      ),
    );
  }

  Widget _atracoesDoEvento(Evento evento) {
    final atracoesVisiveis = evento.atracoes
        .where((atracao) => atracao.nome.isNotEmpty)
        .take(3)
        .toList();
    if (atracoesVisiveis.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final atracao in atracoesVisiveis) ...[
            Container(
              constraints: const BoxConstraints(maxWidth: 138),
              padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.68),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipOval(
                    child: _imagemSegura(
                      url: atracao.imagemUrl,
                      width: 27,
                      height: 27,
                      fallbackIcon: Icons.music_note_rounded,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      atracao.nome,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (evento.atracoes.length > atracoesVisiveis.length)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.68),
                shape: BoxShape.circle,
              ),
              child: Text(
                '+${evento.atracoes.length - atracoesVisiveis.length}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _secaoTitulo(String titulo, IconData icone) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Icon(icone, size: 20),
          const SizedBox(width: 7),
          Text(
            titulo,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Future<void> _abrirLoja(Loja loja) async {
    if (_abrindoLoja) return;
    _abrindoLoja = true;
    try {
      if (!loja.permiteEntrega) {
        MainNavigationController.abrirTela(DetalheLojaScreen(loja: loja));
        return;
      }
      bool? aberto = loja.aberto24x7 ? true : null;
      if (!loja.aberto24x7) {
        try {
          final horarios = await _horariosLojas.putIfAbsent(
            loja.id,
            () => apiService.buscarHorariosLoja(loja.id),
          );
          aberto = lojaAbertaAgora(horarios, DateTime.now());
        } catch (_) {
          // Não presumir que a loja está fechada se a consulta falhar.
        }
      }
      if (!mounted) return;
      if (aberto == false) {
        final continuar = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Estabelecimento fechado'),
            content: Text('${loja.nome} está fechado agora. Deseja continuar?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Continuar'),
              ),
            ],
          ),
        );
        if (!mounted || continuar != true) return;
      }
      MainNavigationController.abrirTela(DetalheLojaScreen(loja: loja));
    } finally {
      _abrindoLoja = false;
    }
  }

  void _abrirLojaParticipante(int lojaId) {
    for (final loja in lojas) {
      if (loja.id == lojaId) {
        _abrirLoja(loja);
        return;
      }
    }
  }

  Widget _listaCampanhasParticipantes() {
    return SizedBox(
      height: 144,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: campanhasParticipantes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final campanha = campanhasParticipantes[index];
          final logo = '${campanha['campanha_logo_url'] ?? ''}';
          final nomeCampanha = '${campanha['campanha_nome'] ?? ''}'.trim();
          final loja = '${campanha['loja_nome'] ?? ''}'.trim();
          final percentual =
              double.tryParse('${campanha['percentual_doacao'] ?? 0}') ?? 0;
          final lojaId = int.tryParse('${campanha['loja_id'] ?? ''}') ?? 0;
          final percentualTexto = percentual.toStringAsFixed(
            percentual % 1 == 0 ? 0 : 2,
          );

          return SizedBox(
            width: 258,
            child: Material(
              color: const Color(0xFFFFF8E1),
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: lojaId > 0 ? () => _abrirLojaParticipante(lojaId) : null,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _imagemSegura(
                            url: logo,
                            width: 48,
                            height: 48,
                            borderRadius: 24,
                            fallbackIcon: Icons.volunteer_activism_rounded,
                            fit: BoxFit.cover,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              nomeCampanha.isEmpty
                                  ? 'Campanha solidária'
                                  : nomeCampanha,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        loja.isEmpty ? 'Estabelecimento participante' : loja,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          const Icon(
                            Icons.favorite_rounded,
                            color: Color(0xFFB27600),
                            size: 15,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$percentualTexto% destinado à campanha',
                            style: const TextStyle(
                              color: Color(0xFF7A5700),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _tituloEventosEmDestaque(List<Evento> eventos) {
    final evento = eventos.isEmpty
        ? null
        : eventos[_paginaAtual.clamp(0, eventos.length - 1)];
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 7),
      child: Row(
        children: [
          const Icon(Icons.celebration_outlined, size: 20),
          const SizedBox(width: 7),
          const Expanded(
            child: Text(
              'Eventos em destaque',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          if (evento != null && evento.nomeLoja.isNotEmpty)
            Container(
              constraints: const BoxConstraints(maxWidth: 160),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      evento.nomeLoja,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _cardVazio(String texto) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          texto,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
        ),
      ),
    );
  }

  Loja? _lojaDoEvento(Evento evento) {
    for (final loja in lojas) {
      if (loja.id == evento.lojaId) return loja;
    }
    return null;
  }

  String _enderecoCompleto(Loja loja) {
    final rua = loja.endereco.trim().isEmpty ? '' : loja.endereco.trim();
    final ruaNumero = [
      if (rua.isNotEmpty) rua,
      if (loja.numero.trim().isNotEmpty) loja.numero.trim(),
    ].join(', ');
    final localidade = [
      if (loja.bairro.trim().isNotEmpty) loja.bairro.trim(),
      if (loja.cidade.trim().isNotEmpty) loja.cidade.trim(),
      if (loja.sgEstado.trim().isNotEmpty) loja.sgEstado.trim(),
    ].join(' - ');

    if (ruaNumero.isEmpty && localidade.isEmpty) {
      return 'Localização não informada';
    }
    if (ruaNumero.isEmpty) return localidade;
    if (localidade.isEmpty) return ruaNumero;
    return '$ruaNumero. $localidade';
  }

  String _telefoneFormatado(String telefone) {
    var numeros = telefone.replaceAll(RegExp(r'\D'), '');
    var prefixoPais = '';

    if ((numeros.length == 12 || numeros.length == 13) &&
        numeros.startsWith('55')) {
      numeros = numeros.substring(2);
      prefixoPais = '+55 ';
    }

    if (numeros.length == 11) {
      return '$prefixoPais(${numeros.substring(0, 2)}) '
          '${numeros.substring(2, 7)}-${numeros.substring(7)}';
    }
    if (numeros.length == 10) {
      return '$prefixoPais(${numeros.substring(0, 2)}) '
          '${numeros.substring(2, 6)}-${numeros.substring(6)}';
    }

    return telefone.trim();
  }

  bool _lojaNova(Loja loja) {
    final data = loja.dataCriacao;
    if (data == null) return false;
    final agora = HorarioBrasil.agora();
    final anoMesAnterior = agora.month == 1 ? agora.year - 1 : agora.year;
    final mesAnterior = agora.month == 1 ? 12 : agora.month - 1;
    final diaLimite = min(
      agora.day,
      DateUtils.getDaysInMonth(anoMesAnterior, mesAnterior),
    );
    final limite = DateTime(
      anoMesAnterior,
      mesAnterior,
      diaLimite,
      agora.hour,
      agora.minute,
      agora.second,
    );
    return !data.isAfter(agora) && !data.isBefore(limite);
  }

  Widget _listaProdutosMaisVendidos() {
    if (erroProdutos != null) {
      return _cardErro(erroProdutos!, carregarHome);
    }
    if (produtosMaisVendidos.isEmpty) {
      return _cardVazio('Ainda não há produtos vendidos para destacar.');
    }

    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        itemCount: produtosMaisVendidos.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final produto = produtosMaisVendidos[index];
          return SizedBox(
            width: 96,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(15),
              elevation: 2,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => MainNavigationController.abrirTela(
                  ProdutoCompartilhadoScreen(
                    produtoId: produto.produtoId,
                    lojaId: produto.lojaId,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                      child: _imagemSegura(
                        url: produto.urlfotoproduto ?? '',
                        width: 80,
                        height: 48,
                        fit: BoxFit.contain,
                        borderRadius: 11,
                        fallbackIcon: Icons.local_bar_outlined,
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 5, 8, 7),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              produto.nmproduto,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Icon(
                                  Icons.storefront_rounded,
                                  color: Colors.blue,
                                  size: 11,
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    produto.nmloja,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.blue,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _abrirEvento(Evento evento, Loja? lojaConhecida) async {
    try {
      final loja =
          lojaConhecida ?? await apiService.buscarDadosLoja(evento.lojaId);
      if (!mounted) return;
      MainNavigationController.abrirTela(
        DetalheEventoScreen(eventoId: evento.id, loja: loja),
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.erro(
        context,
        'Não foi possível carregar os dados do estabelecimento.',
      );
    }
  }

  Widget _cardErro(String texto, VoidCallback tentarNovamente) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            const Icon(Icons.cloud_off_outlined, size: 36),
            const SizedBox(height: 10),
            Text(texto, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: tentarNovamente,
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _campoBusca() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 7, 16, 0),
      child: TextField(
        controller: _buscaCtrl,
        style: const TextStyle(fontSize: 14.5),
        onChanged: (value) {
          setState(() {
            termoBusca = value;
            _paginaAtual = 0;
          });

          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_pageController.hasClients) {
              _pageController.jumpToPage(0);
            }
          });

          iniciarCarousel();
        },
        decoration: InputDecoration(
          hintText: 'bar, casa noturna, evento, atração, cidade, bairro',
          hintStyle: TextStyle(fontSize: 14, color: Colors.grey.shade500),
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: termoBusca.isEmpty
              ? null
              : IconButton(
                  onPressed: () {
                    _buscaCtrl.clear();
                    setState(() {
                      termoBusca = '';
                      _paginaAtual = 0;
                    });

                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (_pageController.hasClients) {
                        _pageController.jumpToPage(0);
                      }
                    });

                    iniciarCarousel();
                  },
                  icon: const Icon(Icons.close),
                ),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Colors.amber, width: 1.6),
          ),
        ),
      ),
    );
  }

  Widget _indicadorCortesias() {
    return FadeTransition(
      opacity: _opacidadeCortesias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Material(
          color: const Color(0xFFE5F6E9),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => MainNavigationController.abrirTela(
              CortesiasDisponiveisScreen(
                eventos: eventosComCortesias,
                lojas: lojasComCortesias,
              ),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF4CAF50)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.card_giftcard_rounded,
                    color: Color(0xFF168B3A),
                    size: 25,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Cortesias disponíveis',
                      style: TextStyle(
                        color: Color(0xFF168B3A),
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Color(0xFF168B3A),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      appBar: const ClubbarAppBar.inicio(),
      body: RefreshIndicator(
        onRefresh: carregarHome,
        child: carregando
            ? const Center(child: CircularProgressIndicator())
            : erro != null
            ? ListView(
                children: [
                  const SizedBox(height: 120),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          const Icon(Icons.cloud_off, size: 60),
                          const SizedBox(height: 16),
                          Text(
                            erro!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 18),
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton(
                            onPressed: carregarHome,
                            child: const Text('Tentar novamente'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
                children: [
                  _campoBusca(),
                  if (termoBusca.trim().isEmpty &&
                      (eventosComCortesias.isNotEmpty ||
                          lojasComCortesias.isNotEmpty))
                    _indicadorCortesias(),
                  const SizedBox(height: 15),

                  if (destaquesFiltrados.isNotEmpty) ...[
                    _tituloEventosEmDestaque(destaquesFiltrados),
                    const SizedBox(height: 4),

                    if (erroEventos != null)
                      _cardErro(erroEventos!, carregarHome)
                    else
                      Center(
                        child: SizedBox(
                          width: min(MediaQuery.sizeOf(context).width, 734),
                          child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInOut,
                        height:
                            (min(MediaQuery.sizeOf(context).width, 734) - 14) * 9 / 16 +
                            112,
                        child: Stack(
                          children: [
                            PageView.builder(
                              controller: _pageController,
                              itemCount: destaquesFiltrados.length,
                              onPageChanged: (index) {
                                setState(() {
                                  _paginaAtual = index;
                                });
                                if (_somAtivo) _tocarEventoAtual();
                              },
                              itemBuilder: (context, index) {
                                final evento = destaquesFiltrados[index];

                                final loja = _lojaDoEvento(evento);
                                return GestureDetector(
                                  onTap: () => _abrirEvento(evento, loja),
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black,
                                      borderRadius: BorderRadius.circular(21),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.14,
                                          ),
                                          blurRadius: 14,
                                          offset: const Offset(0, 7),
                                        ),
                                      ],
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(21),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          AspectRatio(
                                            aspectRatio: 16 / 9,
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                Opacity(
                                                  opacity: 0.25,
                                                  child: _imagemSegura(
                                                    url: evento.bannerUrl,
                                                    width: double.infinity,
                                                    height: double.infinity,
                                                    fallbackIcon: Icons
                                                        .image_not_supported,
                                                    fit: BoxFit.cover,
                                                  ),
                                                ),
                                                _imagemSegura(
                                                  url: evento.bannerUrl,
                                                  width: double.infinity,
                                                  height: double.infinity,
                                                  fallbackIcon:
                                                      Icons.image_not_supported,
                                                  fit: BoxFit.contain,
                                                ),
                                                if (evento.atracoes.isNotEmpty)
                                                  Positioned(
                                                    top: 10,
                                                    left: 10,
                                                    right: 10,
                                                    child: _atracoesDoEvento(
                                                      evento,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          Expanded(
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                    15,
                                                    8,
                                                    15,
                                                    8,
                                                  ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    evento.titulo,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 19,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 5),
                                                  Row(
                                                    children: [
                                                      const Icon(
                                                        Icons.calendar_month,
                                                        color: Colors.white,
                                                        size: 16,
                                                      ),
                                                      const SizedBox(width: 5),
                                                      Expanded(
                                                        child: Text(
                                                          formatarDataEvento(
                                                            evento.data,
                                                          ),
                                                          style: TextStyle(
                                                            color: Colors
                                                                .grey
                                                                .shade200,
                                                            fontSize: 12,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Row(
                                                    children: [
                                                      const Icon(
                                                        Icons
                                                            .location_on_outlined,
                                                        color: Colors.white,
                                                        size: 16,
                                                      ),
                                                      const SizedBox(width: 5),
                                                      Expanded(
                                                        child: Text(
                                                          evento.local.isEmpty
                                                              ? 'Local não informado'
                                                              : evento.local,
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: TextStyle(
                                                            color: Colors
                                                                .grey
                                                                .shade300,
                                                            fontSize: 12,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 4),
                                                  FutureBuilder<List<EventoLote>>(
                                                    future: _lotesEventos.putIfAbsent(
                                                      evento.id,
                                                      () => apiService.buscarLotesDoEvento(evento.id),
                                                    ),
                                                    builder: (context, snapshot) {
                                                      if (snapshot.connectionState != ConnectionState.done || !snapshot.hasData || snapshot.hasError) return const SizedBox.shrink();
                                                      final texto = indicacaoIngressosEvento(snapshot.data!, HorarioBrasil.agora());
                                                      return Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis,
                                                        style: TextStyle(
                                                          color: texto == indicacaoIngressoGratuito
                                                              ? const Color(0xFF66D88A)
                                                              : Colors.white,
                                                          fontSize: 12,
                                                          fontWeight: FontWeight.w700,
                                                        ),
                                                      );
                                                    },
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            if (destaquesFiltrados.any((evento) => evento.audioUrl.isNotEmpty || evento.narracaoUrl.isNotEmpty))
                              Positioned(
                                right: 16,
                                top: 12,
                                child: Material(
                                  color: Colors.black54,
                                  shape: const CircleBorder(),
                                  child: IconButton(
                                    tooltip: _somAtivo ? 'Desativar som' : 'Ativar som dos eventos',
                                    icon: Icon(_somAtivo ? Icons.volume_up : Icons.volume_off, color: Colors.white),
                                    onPressed: () {
                                      if (_somAtivo) {
                                        _silenciar();
                                      } else {
                                        _reprodutorWeb?.ativar();
                                        setState(() => _somAtivo = true);
                                        iniciarCarousel();
                                        _tocarEventoAtual();
                                      }
                                    },
                                  ),
                                ),
                              ),
                            if (_somAtivo && _paginaAtual < destaquesFiltrados.length &&
                                destaquesFiltrados[_paginaAtual].narracaoUrl.isNotEmpty)
                              Positioned(
                                right: 60, top: 20,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(8)),
                                  child: const Text('Voz gerada por IA', style: TextStyle(color: Colors.white, fontSize: 10)),
                                ),
                              ),
                            if (destaquesFiltrados.length > 1) ...[
                              Positioned(
                                left: 12,
                                top: 0,
                                bottom: 0,
                                child: Center(
                                  child: _setaCarrossel(
                                    icone: Icons.chevron_left_rounded,
                                    descricao: 'Evento anterior',
                                    onPressed: () => _moverCarrossel(-1),
                                  ),
                                ),
                              ),
                              Positioned(
                                right: 12,
                                top: 0,
                                bottom: 0,
                                child: Center(
                                  child: _setaCarrossel(
                                    icone: Icons.chevron_right_rounded,
                                    descricao: 'Próximo evento',
                                    onPressed: () => _moverCarrossel(1),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                          ),
                        ),
                      ),

                    if (destaquesFiltrados.length > 1) ...[
                      const SizedBox(height: 9),
                      Text(
                        '${_paginaAtual + 1} de ${destaquesFiltrados.length}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                  if (termoBusca.trim().isEmpty &&
                      campanhasParticipantes.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _secaoTitulo(
                      'Campanhas',
                      Icons.volunteer_activism_outlined,
                    ),
                    const SizedBox(height: 5),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'Estabelecimentos que fazem a diferença',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _listaCampanhasParticipantes(),
                    const SizedBox(height: 20),
                  ],
                  if (termoBusca.trim().isEmpty &&
                      produtosMaisVendidos.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _secaoTitulo(
                      'Top 10 produtos',
                      Icons.local_fire_department_outlined,
                    ),
                    const SizedBox(height: 10),
                    _listaProdutosMaisVendidos(),
                    const SizedBox(height: 20),
                  ],

                  if (termoBusca.trim().isEmpty && produtosMaisVendidos.isEmpty)
                    const SizedBox(height: 20),

                  _secaoTitulo(
                    'Bares e Casas Noturnas',
                    Icons.storefront_outlined,
                  ),
                  const SizedBox(height: 10),

                  if (erroLojas != null)
                    _cardErro(erroLojas!, carregarHome)
                  else if (lojasFiltradas.isEmpty)
                    _cardVazio('Nenhum bar ou casa noturna encontrado.')
                  else
                    ListView.builder(
                      itemCount: lojasFiltradas.length,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemBuilder: (context, index) {
                        final loja = lojasFiltradas[index];

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            elevation: 2,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () => _abrirLoja(loja),
                              child: Padding(
                                padding: const EdgeInsets.all(11),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _imagemSegura(
                                      url: loja.imagemUrl,
                                      width: 64,
                                      height: 64,
                                      borderRadius: 32,
                                      fallbackIcon: Icons.storefront,
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  loja.nome,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                              if (_lojaNova(loja)) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 7,
                                                        vertical: 3,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.green,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          20,
                                                        ),
                                                  ),
                                                  child: const Text(
                                                    'NOVO',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 9,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 5),
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Icon(
                                                Icons.location_on_outlined,
                                                size: 16,
                                              ),
                                              const SizedBox(width: 5),
                                              Expanded(
                                                child: Text(
                                                  _enderecoCompleto(loja),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: Colors.grey.shade700,
                                                    fontSize: 11,
                                                    height: 1.2,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              if (loja.nrtelloja
                                                  .trim()
                                                  .isNotEmpty)
                                                Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    const Icon(
                                                      Icons.phone_outlined,
                                                      size: 14,
                                                    ),
                                                    const SizedBox(width: 5),
                                                    Text(
                                                      _telefoneFormatado(
                                                        loja.nrtelloja,
                                                      ),
                                                      style: TextStyle(
                                                        color: Colors
                                                            .grey
                                                            .shade700,
                                                        fontSize: 11,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              _statusFuncionamento(loja),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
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
    );
  }
}
