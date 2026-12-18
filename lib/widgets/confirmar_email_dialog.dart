import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';

class ConfirmarEmailDialog extends StatefulWidget {
  const ConfirmarEmailDialog({super.key});

  static Future<bool> abrir(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (_) => const ConfirmarEmailDialog(),
      ) ??
      false;

  @override
  State<ConfirmarEmailDialog> createState() => _ConfirmarEmailDialogState();
}

class _ConfirmarEmailDialogState extends State<ConfirmarEmailDialog> {
  final _api = ApiService();
  bool _enviado = false;
  bool _ocupado = false;
  String _codigo = '';
  String? _erro;

  Future<void> _enviar({String? codigo}) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final confirmado = await _api.confirmarEmailCliente(codigo: codigo);
      if (!mounted) return;
      if (confirmado) {
        if (ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop(true);
        }
        return;
      }
      setState(() => _enviado = true);
    } catch (erro) {
      if (mounted) setState(() => _erro = _api.mensagemErroAmigavel(erro));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Confirmar e-mail'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _enviado
              ? 'Digite o código de 8 dígitos enviado ao e-mail do seu cadastro.'
              : 'Enviaremos um código ao e-mail do seu cadastro.',
        ),
        if (_enviado) ...[
          const SizedBox(height: 12),
          TextField(
            autofocus: true,
            enabled: !_ocupado,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ],
            decoration: const InputDecoration(
              labelText: 'Código de confirmação',
            ),
            onChanged: (codigo) => setState(() => _codigo = codigo),
          ),
        ],
        if (_erro case final erro?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              erro,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_ocupado)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Fechar'),
      ),
      if (_enviado)
        TextButton(
          onPressed: _ocupado ? null : () => _enviar(),
          child: const Text('Reenviar código'),
        ),
      FilledButton(
        onPressed: _ocupado || (_enviado && _codigo.length != 8)
            ? null
            : () => _enviar(codigo: _enviado ? _codigo : null),
        child: Text(_enviado ? 'Confirmar código' : 'Enviar código'),
      ),
    ],
  );
}
