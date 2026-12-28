import 'dart:async';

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
  late final _controles = {
    for (final campo in widget.campos)
      campo: TextEditingController(
        text: campo.normalizar(widget.perfil[campo.chave]?.toString()),
      ),
  };
  final _preenchidosPeloCep = <_CampoEndereco, String>{};
  int _buscaCep = 0;
  String? _cepConfirmado;
  bool _consultandoCep = false;
  bool _salvando = false;
  String? _erro;

  void _alterarCep(String cep) {
    for (final preenchido in _preenchidosPeloCep.entries) {
      final controle = _controles[preenchido.key]!;
      if (controle.text == preenchido.value) controle.clear();
    }
    _preenchidosPeloCep.clear();
    _cepConfirmado = null;
    if (_CampoEndereco.cep.validar(cep) == null) {
      unawaited(_consultarCep(cep));
    } else {
      _buscaCep++;
      setState(() {
        _consultandoCep = false;
        _erro = null;
      });
    }
  }

  Future<bool> _consultarCep(String cep) async {
    if (_CampoEndereco.cep.validar(cep) != null) return false;
    if (cep == _cepConfirmado) return true;
    final busca = ++_buscaCep;
    final valoresAnteriores = {
      for (final entry in _controles.entries) entry.key: entry.value.text,
    };
    setState(() {
      _consultandoCep = true;
      _erro = null;
    });
    try {
      final endereco = await CepService().buscar(cep);
      if (!mounted || busca != _buscaCep) return false;
      if (endereco.cidade.isEmpty || !_ufs.contains(endereco.uf)) {
        throw Exception('CEP não encontrado.');
      }

      final camposCep = {
        _CampoEndereco.rua: endereco.logradouro,
        _CampoEndereco.bairro: endereco.bairro,
        _CampoEndereco.cidade: endereco.cidade,
        _CampoEndereco.uf: endereco.uf,
      };
      for (final campo in camposCep.entries) {
        final controle = _controles[campo.key];
        if (controle == null ||
            controle.text != valoresAnteriores[campo.key] ||
            campo.key.validar(controle.text) == null ||
            campo.key.validar(campo.value) != null) {
          continue;
        }
        controle.text = campo.value;
        _preenchidosPeloCep[campo.key] = campo.value;
      }
      _cepConfirmado = cep;
      return true;
    } catch (erro) {
      if (mounted && busca == _buscaCep) {
        _erro = widget.apiService.mensagemErroAmigavel(erro);
      }
      return false;
    } finally {
      if (mounted && busca == _buscaCep) {
        setState(() => _consultandoCep = false);
      }
    }
  }

  Future<void> _salvar() async {
    if (_salvando || _consultandoCep || !_form.currentState!.validate()) {
      return;
    }
    final perfil = <String, dynamic>{
      ...widget.perfil,
      for (final campo in _CampoEndereco.values)
        campo.chave: campo.normalizar(
          _controles[campo]?.text ?? widget.perfil[campo.chave]?.toString(),
        ),
    };
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      if (_controles.containsKey(_CampoEndereco.cep) &&
          !await _consultarCep(perfil['cepcliente'] as String)) {
        return;
      }
      if (!mounted) return;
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
        _erro = widget.apiService.mensagemErroAmigavel(erro);
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  void dispose() {
    for (final controle in _controles.values) {
      controle.dispose();
    }
    super.dispose();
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
                  controller: _controles[campo],
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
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
                    suffixIcon: campo != _CampoEndereco.cep
                        ? null
                        : _consultandoCep
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : IconButton(
                            tooltip: 'Buscar CEP',
                            onPressed: _salvando
                                ? null
                                : () => _consultarCep(
                                    _controles[_CampoEndereco.cep]!.text,
                                  ),
                            icon: const Icon(Icons.search_rounded),
                          ),
                  ),
                  validator: campo.validar,
                  onChanged: (valor) {
                    if (campo == _CampoEndereco.cep) {
                      _alterarCep(valor);
                    } else {
                      _preenchidosPeloCep.remove(campo);
                    }
                  },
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
                onPressed: _salvando || _consultandoCep ? null : _salvar,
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
