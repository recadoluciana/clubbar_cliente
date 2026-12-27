import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/api_service.dart';
import '../../services/cep_service.dart';

const _ufs = {
  'AC',
  'AL',
  'AP',
  'AM',
  'BA',
  'CE',
  'DF',
  'ES',
  'GO',
  'MA',
  'MT',
  'MS',
  'MG',
  'PA',
  'PB',
  'PR',
  'PE',
  'PI',
  'RJ',
  'RN',
  'RS',
  'RO',
  'RR',
  'SC',
  'SP',
  'SE',
  'TO',
};

enum _CampoEndereco {
  cep('cepcliente', 'CEP', 8),
  rua('endcliente', 'Rua', 150),
  numero('nrendcliente', 'Número', 20),
  bairro('bairrocliente', 'Bairro', 80),
  cidade('cidadecliente', 'Cidade', 100),
  uf('ufcliente', 'UF', 2);

  const _CampoEndereco(this.chave, this.rotulo, this.limite);

  final String chave;
  final String rotulo;
  final int limite;

  String normalizar(String? valor) {
    final texto = (valor ?? '').trim();
    return switch (this) {
      cep => texto.replaceAll(RegExp(r'[^0-9]'), ''),
      numero =>
        const {'SN', 'S/N'}.contains(texto.toUpperCase().replaceAll(' ', ''))
            ? 'S/N'
            : texto,
      uf => texto.toUpperCase(),
      _ => texto,
    };
  }

  String? validar(String? valor) {
    final texto = normalizar(valor);
    return switch (this) {
      cep =>
        RegExp(r'^[0-9]{5}-?[0-9]{3}$').hasMatch((valor ?? '').trim()) &&
                texto != '00000000'
            ? null
            : 'Informe um CEP válido',
      numero =>
        RegExp(r'^(?:[0-9]{1,10}|S/N)$').hasMatch(texto)
            ? null
            : 'Informe um número ou S/N',
      uf => _ufs.contains(texto) ? null : 'Informe uma UF válida',
      _ =>
        texto.length >= 2 &&
                texto.length <= limite &&
                RegExp(r'\p{L}', unicode: true).hasMatch(texto)
            ? null
            : 'Informe um valor válido',
    };
  }
}

Iterable<_CampoEndereco> _camposPendentes(Map<String, dynamic> perfil) =>
    _CampoEndereco.values.where(
      (campo) => campo.validar(perfil[campo.chave]?.toString()) != null,
    );

bool enderecoApplePayCompleto(Map<String, dynamic> perfil) =>
    _camposPendentes(perfil).isEmpty;

Future<Map<String, dynamic>?> completarEnderecoApplePay({
  required BuildContext context,
  required Map<String, dynamic> perfil,
  required ApiService apiService,
}) async {
  final campos = _camposPendentes(perfil).toList();
  if (campos.isEmpty) return perfil;
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _EnderecoApplePayForm(
      perfil: perfil,
      campos: campos,
      apiService: apiService,
    ),
  );
}

class _EnderecoApplePayForm extends StatefulWidget {
  const _EnderecoApplePayForm({
    required this.perfil,
    required this.campos,
    required this.apiService,
  });

  final Map<String, dynamic> perfil;
  final List<_CampoEndereco> campos;
  final ApiService apiService;

  @override
  State<_EnderecoApplePayForm> createState() => _EnderecoApplePayFormState();
}

class _EnderecoApplePayFormState extends State<_EnderecoApplePayForm> {
  final _form = GlobalKey<FormState>();
  final _preenchidos = <_CampoEndereco, String>{};
  bool _salvando = false;
  String? _erro;

  Future<void> _salvar() async {
    if (_salvando || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    final perfil = <String, dynamic>{
      ...widget.perfil,
      for (final campo in _CampoEndereco.values)
        campo.chave:
            _preenchidos[campo] ??
            campo.normalizar(widget.perfil[campo.chave]?.toString()),
    };
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      if (widget.campos.contains(_CampoEndereco.cep)) {
        final endereco = await CepService().buscar(
          perfil['cepcliente'] as String,
        );
        if (endereco.cidade.isEmpty || !_ufs.contains(endereco.uf)) {
          throw Exception('CEP não encontrado.');
        }
      }
      await widget.apiService.salvarEnderecoCobranca(
        cep: perfil['cepcliente'] as String,
        endereco: perfil['endcliente'] as String,
        numero: perfil['nrendcliente'] as String,
        complemento: perfil['complcliente']?.toString(),
        bairro: perfil['bairrocliente'] as String,
        cidade: perfil['cidadecliente'] as String,
        uf: perfil['ufcliente'] as String,
      );
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, perfil);
      }
    } catch (erro) {
      if (mounted) {
        setState(() {
          _salvando = false;
          _erro = widget.apiService.mensagemErroAmigavel(erro);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Endereço para Apple Pay',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Complete os campos abaixo para salvar o endereço no cadastro.',
              ),
              for (final campo in widget.campos) ...[
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: campo.normalizar(
                    widget.perfil[campo.chave]?.toString(),
                  ),
                  enabled: !_salvando,
                  keyboardType: campo == _CampoEndereco.cep
                      ? TextInputType.number
                      : TextInputType.streetAddress,
                  textCapitalization: campo == _CampoEndereco.uf
                      ? TextCapitalization.characters
                      : TextCapitalization.words,
                  inputFormatters: [
                    if (campo == _CampoEndereco.cep)
                      FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(campo.limite),
                  ],
                  decoration: InputDecoration(
                    labelText: campo.rotulo,
                    border: const OutlineInputBorder(),
                  ),
                  validator: campo.validar,
                  onSaved: (valor) =>
                      _preenchidos[campo] = campo.normalizar(valor),
                ),
              ],
              if (_erro != null) ...[
                const SizedBox(height: 12),
                Text(
                  _erro!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _salvando ? null : _salvar,
                child: Text(_salvando ? 'Salvando…' : 'Salvar endereço'),
              ),
              TextButton(
                onPressed: _salvando ? null : () => Navigator.pop(context),
                child: const Text('Agora não'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
