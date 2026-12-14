import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/loja.dart';
import '../../services/api_service.dart';
import '../../utils/cpf_utils.dart';
import '../../widgets/clubbar_app_bar.dart';

/// Solicita o CPF antes de criar a cobrança, mantendo os demais dados do perfil.
class PixCpfScreen extends StatefulWidget {
  const PixCpfScreen({super.key, required this.loja, required this.apiService});

  final Loja loja;
  final ApiService apiService;

  @override
  State<PixCpfScreen> createState() => _PixCpfScreenState();
}

class _PixCpfScreenState extends State<PixCpfScreen> {
  final _cpf = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _salvando = false;
  String? _erro;

  @override
  void dispose() {
    _cpf.dispose();
    super.dispose();
  }

  Future<void> _continuar() async {
    if (_salvando || !_form.currentState!.validate()) return;
    setState(() { _salvando = true; _erro = null; });
    try {
      final perfil = await widget.apiService.buscarMeuPerfil();
      String campo(String nome) => (perfil[nome] ?? '').toString();
      await widget.apiService.atualizarMeuPerfil(
        nome: campo('nmcliente'),
        telefone: campo('nrtelcliente'),
        cpf: CpfUtils.somenteNumeros(_cpf.text),
        endereco: campo('endcliente'),
        numero: campo('nrendcliente'),
        complemento: campo('complcliente'),
        bairro: campo('bairrocliente'),
        cep: campo('cepcliente'),
        cidade: campo('cidadecliente'),
        uf: campo('ufcliente'),
        idCidadeIbge: int.tryParse(campo('idcidadeibge')),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _erro = widget.apiService.mensagemErroAmigavel(e));
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_salvando,
    child: Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      appBar: ClubbarAppBar(
        titulo: widget.loja.nome,
        mostrarVoltar: !_salvando,
        mostrarSessao: false,
        onVoltar: () => Navigator.of(context).pop(false),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Pagamento via Pix', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              const Text('Para gerar o Pix, informe seu CPF. Ele ficará salvo para as próximas compras.'),
              const SizedBox(height: 20),
              TextFormField(
                controller: _cpf,
                enabled: !_salvando,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(11)],
                decoration: const InputDecoration(labelText: 'CPF', border: OutlineInputBorder()),
                validator: (valor) => CpfUtils.validar(valor) ? null : 'Informe um CPF válido',
                onFieldSubmitted: (_) => _continuar(),
              ),
              if (_erro != null) ...[
                const SizedBox(height: 12),
                Text(_erro!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _salvando ? null : _continuar,
                child: Text(_salvando ? 'Salvando...' : 'Gerar Pix'),
              ),
            ]),
          ),
          ),
        ),
      ),
    ),
  );
}
