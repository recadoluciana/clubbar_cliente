import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/api_service.dart';
import '../../services/cep_service.dart';
import '../../utils/cpf_utils.dart';

enum DadosParaPagamento {
  pix('Pix'),
  cartao('cartão de crédito'),
  applePay('Apple Pay');

  const DadosParaPagamento(this.rotulo);

  final String rotulo;
}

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

enum _CampoCadastro {
  cpf('nrcpfcliente', 'CPF', 11),
  telefone('nrtelcliente', 'Telefone com DDD', 13),
  cep('cepcliente', 'CEP', 8),
  rua('endcliente', 'Rua', 150),
  numero('nrendcliente', 'Número', 20),
  bairro('bairrocliente', 'Bairro', 80),
  cidade('cidadecliente', 'Cidade', 100),
  uf('ufcliente', 'UF', 2);

  const _CampoCadastro(this.chave, this.rotulo, this.limite);

  final String chave;
  final String rotulo;
  final int limite;

  bool get ehEndereco => this != cpf && this != telefone;
  bool get somenteDigitos => this == cpf || this == telefone || this == cep;

  String normalizar(String? valor) {
    final texto = (valor ?? '').trim();
    return switch (this) {
      cpf || cep => CpfUtils.somenteNumeros(texto),
      telefone => _normalizarTelefone(texto),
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
      cpf => CpfUtils.validar(valor) ? null : 'Informe um CPF válido',
      telefone =>
        RegExp(r'^[1-9]{2}(?:[2-5][0-9]{7}|9[0-9]{8})$').hasMatch(texto)
            ? null
            : 'Informe um telefone válido com DDD',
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

String _normalizarTelefone(String valor) {
  final digitos = CpfUtils.somenteNumeros(valor);
  if (digitos.length > 11 && digitos.startsWith('55')) {
    return digitos.substring(2);
  }
  return digitos;
}

Iterable<_CampoCadastro> _camposPendentes(
  Map<String, dynamic> perfil,
  Iterable<_CampoCadastro> campos,
) => campos.where(
  (campo) => campo.validar(perfil[campo.chave]?.toString()) != null,
);

Iterable<_CampoCadastro> _camposObrigatorios(DadosParaPagamento metodo) =>
    metodo == DadosParaPagamento.pix
    ? const [_CampoCadastro.cpf]
    : _CampoCadastro.values;

bool dadosPagamentoCompletos(
  Map<String, dynamic> perfil,
  DadosParaPagamento metodo,
) => _camposPendentes(perfil, _camposObrigatorios(metodo)).isEmpty;

Future<Map<String, dynamic>?> completarDadosPagamento({
  required BuildContext context,
  required Map<String, dynamic> perfil,
  required ApiService apiService,
  required DadosParaPagamento metodo,
}) async {
  final campos = _camposPendentes(perfil, _camposObrigatorios(metodo)).toList();
  if (campos.isEmpty) return perfil;
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _DadosPagamentoForm(
      perfil: perfil,
      campos: campos,
      apiService: apiService,
      metodo: metodo,
    ),
  );
}

class _DadosPagamentoForm extends StatefulWidget {
  const _DadosPagamentoForm({
    required this.perfil,
    required this.campos,
    required this.apiService,
    required this.metodo,
  });

  final Map<String, dynamic> perfil;
  final List<_CampoCadastro> campos;
  final ApiService apiService;
  final DadosParaPagamento metodo;

  @override
  State<_DadosPagamentoForm> createState() => _DadosPagamentoFormState();
}

class _DadosPagamentoFormState extends State<_DadosPagamentoForm> {
  final _form = GlobalKey<FormState>();
  late final _controles = {
    for (final campo in widget.campos)
      campo: TextEditingController(
        text: campo.normalizar(widget.perfil[campo.chave]?.toString()),
      ),
  };
  final _preenchidosPeloCep = <_CampoCadastro, String>{};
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
    if (_CampoCadastro.cep.validar(cep) == null) {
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
    if (_CampoCadastro.cep.validar(cep) != null) return false;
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
        _CampoCadastro.rua: endereco.logradouro,
        _CampoCadastro.bairro: endereco.bairro,
        _CampoCadastro.cidade: endereco.cidade,
        _CampoCadastro.uf: endereco.uf,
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
      for (final campo in widget.campos)
        campo.chave: campo.normalizar(_controles[campo]!.text),
    };
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      if (_controles.containsKey(_CampoCadastro.cep) &&
          !await _consultarCep(perfil['cepcliente'] as String)) {
        return;
      }
      if (!mounted) return;
      await _salvarNoCadastro(perfil);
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

  Future<void> _salvarNoCadastro(Map<String, dynamic> perfil) async {
    String? valor(String chave) => perfil[chave]?.toString();
    final mudaCpf = widget.campos.contains(_CampoCadastro.cpf);
    final mudaEndereco = widget.campos.any((campo) => campo.ehEndereco);
    final mudaTelefone = widget.campos.contains(_CampoCadastro.telefone);
    final cpfAnterior = widget.perfil['nrcpfcliente']?.toString().trim() ?? '';
    final cpf = _CampoCadastro.cpf.normalizar(valor('nrcpfcliente'));

    if (mudaTelefone || (mudaCpf && (mudaEndereco || cpfAnterior.isNotEmpty))) {
      await widget.apiService.atualizarMeuPerfil(
        nome: valor('nmcliente') ?? '',
        telefone: valor('nrtelcliente'),
        cpf: cpf,
        endereco: valor('endcliente'),
        numero: valor('nrendcliente'),
        complemento: valor('complcliente'),
        bairro: valor('bairrocliente'),
        cep: valor('cepcliente'),
        cidade: valor('cidadecliente'),
        uf: valor('ufcliente'),
        idCidadeIbge: int.tryParse(valor('idcidadeibge') ?? ''),
      );
    } else if (mudaCpf) {
      perfil['nrcpfcliente'] = await widget.apiService.preencherCpfDoCadastro(
        cpf,
      );
    } else {
      String endereco(_CampoCadastro campo) =>
          campo.normalizar(valor(campo.chave));
      await widget.apiService.salvarEnderecoCobranca(
        cep: endereco(_CampoCadastro.cep),
        endereco: endereco(_CampoCadastro.rua),
        numero: endereco(_CampoCadastro.numero),
        complemento: valor('complcliente'),
        bairro: endereco(_CampoCadastro.bairro),
        cidade: endereco(_CampoCadastro.cidade),
        uf: endereco(_CampoCadastro.uf),
      );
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
    return PopScope(
      canPop: !_salvando,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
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
                  'Dados para ${widget.metodo.rotulo}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Preencha os dados que faltam no seu cadastro para continuar.',
                ),
                for (final campo in widget.campos) ...[
                  const SizedBox(height: 9),
                  TextFormField(
                    controller: _controles[campo],
                    autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                    enabled: !_salvando,
                    keyboardType: campo == _CampoCadastro.telefone
                        ? TextInputType.phone
                        : campo.somenteDigitos
                        ? TextInputType.number
                        : TextInputType.streetAddress,
                    textCapitalization: campo == _CampoCadastro.uf
                        ? TextCapitalization.characters
                        : TextCapitalization.words,
                    inputFormatters: [
                      if (campo.somenteDigitos)
                        FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(campo.limite),
                    ],
                    decoration: InputDecoration(
                      labelText: campo.rotulo,
                      border: const OutlineInputBorder(),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      suffixIcon: campo != _CampoCadastro.cep
                          ? null
                          : _consultandoCep
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : IconButton(
                              tooltip: 'Buscar CEP',
                              onPressed: _salvando
                                  ? null
                                  : () => _consultarCep(
                                      _controles[_CampoCadastro.cep]!.text,
                                    ),
                              icon: const Icon(Icons.search_rounded),
                            ),
                    ),
                    validator: campo.validar,
                    onChanged: (valor) {
                      if (campo == _CampoCadastro.cep) {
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
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _salvando || _consultandoCep ? null : _salvar,
                  child: Text(_salvando ? 'Salvando…' : 'Salvar e continuar'),
                ),
                TextButton(
                  onPressed: _salvando ? null : () => Navigator.pop(context),
                  child: const Text('Agora não'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
