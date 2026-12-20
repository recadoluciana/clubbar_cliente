import 'package:material_ui/material_ui.dart';

import '../../services/api_service.dart';
import '../../utils/app_snackbar.dart';
import '../../widgets/clubbar_app_bar.dart';

class MeiosDePagamentoScreen extends StatefulWidget {
  const MeiosDePagamentoScreen({super.key});

  @override
  State<MeiosDePagamentoScreen> createState() => _MeiosDePagamentoScreenState();
}

class _MeiosDePagamentoScreenState extends State<MeiosDePagamentoScreen> {
  final _api = ApiService();
  late Future<List<CartaoSalvoPerfil>> _consulta = _api.listarMeusCartoes();
  String? _cartaoEmExclusao;

  Future<void> _excluir(
    CartaoSalvoPerfil cartao,
    List<CartaoSalvoPerfil> cartoes,
  ) async {
    if (_cartaoEmExclusao != null) return;
    setState(() => _cartaoEmExclusao = cartao.id);
    try {
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (contextoDialogo) => AlertDialog(
          title: const Text('Excluir cartão?'),
          content: Text(
            cartao.finalCartao.isEmpty
                ? 'Este cartão será removido dos seus meios de pagamento.'
                : 'O cartão final ${cartao.finalCartao} será removido dos seus meios de pagamento.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(contextoDialogo, false),
              child: const Text('Cancelar'),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(contextoDialogo).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(contextoDialogo, true),
              child: const Text('Excluir cartão'),
            ),
          ],
        ),
      );
      if (confirmar != true || !mounted) return;

      await _api.excluirMeuCartao(cartao.id);
      if (!mounted) return;
      setState(() {
        _consulta = Future.value(
          cartoes.where((item) => item.id != cartao.id).toList(),
        );
      });
      AppSnackBar.sucesso(context, 'Cartão excluído.');
    } catch (erro) {
      if (mounted) AppSnackBar.erro(context, _api.mensagemErroAmigavel(erro));
    } finally {
      if (mounted) setState(() => _cartaoEmExclusao = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF6F6F6),
    appBar: const ClubbarAppBar(
      titulo: 'Meios de pagamento',
      tituloAlinhadoEsquerda: true,
      iconeTitulo: Icons.credit_card_rounded,
      corIconeTitulo: Colors.amber,
      mostrarVoltar: true,
      mostrarSessao: false,
    ),
    body: FutureBuilder<List<CartaoSalvoPerfil>>(
      future: _consulta,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Carregando cartões salvos',
            ),
          );
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Não foi possível carregar os cartões salvos.'),
                TextButton(
                  onPressed: () {
                    setState(() => _consulta = _api.listarMeusCartoes());
                  },
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          );
        }
        final cartoes = snapshot.requireData;
        if (cartoes.isEmpty) {
          return const Center(child: Text('Nenhum cartão salvo.'));
        }

        return ListView.separated(
          padding: const EdgeInsets.all(20),
          itemCount: cartoes.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final cartao = cartoes[index];
            return Card(
              margin: EdgeInsets.zero,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: ListTile(
                leading: const Icon(Icons.credit_card_rounded),
                title: const Text('Cartão salvo'),
                subtitle: Text(
                  cartao.finalCartao.isEmpty
                      ? 'Final indisponível'
                      : '•••• ${cartao.finalCartao}',
                ),
                trailing: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                    minimumSize: const Size(64, 48),
                  ),
                  onPressed: _cartaoEmExclusao == null
                      ? () => _excluir(cartao, cartoes)
                      : null,
                  child: Text(
                    _cartaoEmExclusao == cartao.id ? 'Excluindo…' : 'Excluir',
                  ),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}
