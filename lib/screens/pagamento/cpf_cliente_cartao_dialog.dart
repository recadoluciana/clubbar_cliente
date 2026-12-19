import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/api_service.dart';
import '../../utils/cpf_utils.dart';

class CpfClienteCartaoDialog extends StatefulWidget {
  const CpfClienteCartaoDialog({super.key, required this.apiService});

  final ApiService apiService;

  @override
  State<CpfClienteCartaoDialog> createState() => _CpfClienteCartaoDialogState();
}

class _CpfClienteCartaoDialogState extends State<CpfClienteCartaoDialog> {
  final _campoCpf = GlobalKey<FormFieldState<String>>();
  bool _salvando = false;
  String? _erro;

  Future<void> _continuar() async {
    final campo = _campoCpf.currentState;
    if (_salvando || campo == null || !campo.validate()) return;

    final cpf = CpfUtils.somenteNumeros(campo.value);
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      final cpfCadastrado = await widget.apiService.preencherCpfDoCadastro(cpf);
      if (mounted) Navigator.of(context).pop(cpfCadastrado);
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _salvando = false;
        _erro = widget.apiService.mensagemErroAmigavel(erro);
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_salvando,
    child: AlertDialog(
      title: const Text('CPF do cliente'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Informe seu CPF para completar o cadastro. Se o cartão for de '
            'outra pessoa, informe o CPF do titular no formulário do cartão.',
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: _campoCpf,
            enabled: !_salvando,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(11),
            ],
            decoration: const InputDecoration(
              labelText: 'Seu CPF',
              border: OutlineInputBorder(),
            ),
            validator: (cpf) =>
                CpfUtils.validar(cpf) ? null : 'Informe um CPF válido',
            onFieldSubmitted: (_) => _continuar(),
          ),
          if (_erro case final erro?) ...[
            const SizedBox(height: 12),
            Text(
              erro,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _salvando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _salvando ? null : _continuar,
          child: Text(_salvando ? 'Salvando...' : 'Continuar'),
        ),
      ],
    ),
  );
}
