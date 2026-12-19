import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/app_config.dart';

const _channel = MethodChannel('clubbar/apple_pay');
const _merchantDev = 'merchant.br.com.clubbar.desenvolvimento';
const _apiDev = 'https://apiclubbar-desenvolvimento.up.railway.app';

bool _disponivel = false;

/// Synchronous compatibility with the web API. Refresh asynchronously first.
bool applePayDisponivelNoDispositivo() => _disponivel;

/// Checks the native bridge and caches the result for the synchronous getter.
Future<bool> verificarApplePayDisponivelNoDispositivo() async {
  _disponivel = false;
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS ||
      !AppConfig.isDev || AppConfig.apiBaseUrl != _apiDev) {
    return false;
  }
  try {
    _disponivel = await _channel.invokeMethod<bool>('isAvailable') ?? false;
  } on PlatformException {
    _disponivel = false;
  } on MissingPluginException {
    _disponivel = false;
  }
  return _disponivel;
}

class ApplePayCheckoutScreen extends StatefulWidget {
  const ApplePayCheckoutScreen({
    super.key,
    required this.publicKey,
    required this.amount,
    required this.merchantId,
    required this.certificateId,
    required this.domainName,
    required this.onToken,
    this.aoReiniciar,
    this.prepararPagamento,
    this.desabilitado = false,
  });

  final String publicKey;
  final double amount;
  final String merchantId;
  // These web-specific parameters are retained for the shared screen contract.
  final String certificateId;
  final String domainName;
  final ValueChanged<String>? aoReiniciar;
  final Future<bool>? Function()? prepararPagamento;
  final bool desabilitado;
  final Future<bool> Function(String token, String paymentMethodId, String? deviceId) onToken;

  @override
  State<ApplePayCheckoutScreen> createState() => _ApplePayCheckoutScreenState();
}

class _ApplePayCheckoutScreenState extends State<ApplePayCheckoutScreen> {
  bool _checking = true;
  bool _available = false;
  bool _processing = false;
  bool _finished = false;
  String _status = 'Verificando Apple Pay...';

  @override
  void initState() {
    super.initState();
    _checkAvailability();
  }

  Future<void> _checkAvailability() async {
    final valid = widget.publicKey.trim().isNotEmpty &&
        widget.merchantId == _merchantDev &&
        widget.amount.isFinite &&
        widget.amount >= 0.01;
    final available = valid && await verificarApplePayDisponivelNoDispositivo();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _available = available;
      _status = available
          ? 'Pague com Apple Pay.'
          : 'Apple Pay indisponível neste dispositivo ou ambiente.';
    });
  }

  Future<void> _start() async {
    if (!_available || _processing || _finished) return;
    setState(() {
      _processing = true;
      _status = 'Aguardando autorização...';
    });

    Map<Object?, Object?>? data;
    try {
      data = await _channel.invokeMapMethod<Object?, Object?>('start', {
        'publicKey': widget.publicKey.trim(),
        'merchantId': widget.merchantId,
        'amount': widget.amount.toStringAsFixed(2),
        'label': 'Clubbar',
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _processing = false;
        _status = error.code == 'cancelled'
            ? 'Pagamento cancelado.'
            : 'Não foi possível iniciar o Apple Pay. Tente novamente.';
      });
      return;
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _processing = false;
        _available = false;
        _status = 'Apple Pay indisponível neste ambiente.';
      });
      return;
    }

    final session = data?['sessionId'];
    final token = data?['token'];
    final method = data?['paymentMethodId'];
    if (session is! String || session.isEmpty) {
      if (!mounted) return;
      setState(() {
        _processing = false;
        _finished = true;
        _status = 'Não foi possível concluir a autorização.';
      });
      return;
    }

    var approved = false;
    final validToken = token is String && token.isNotEmpty;
    final validMethod = method is String && method.isNotEmpty;
    if (validToken && validMethod && mounted) {
      setState(() => _status = 'Confirmando pagamento...');
      try {
        approved = await widget.onToken(token, method, null).timeout(
              const Duration(seconds: 20),
            );
      } catch (_) {
        // The backend may have received the request even if its reply failed.
      }
    }

    var acknowledged = false;
    try {
      await _channel.invokeMethod<void>('complete', {
        'sessionId': session,
        'success': approved,
      });
      acknowledged = true;
    } on PlatformException {
      // The native session may have expired while the backend was working.
    } on MissingPluginException {
      // The backend result must still be reconciled before another attempt.
    }
    if (!mounted) return;
    setState(() {
      _processing = false;
      _finished = true;
      if (!validToken || !validMethod) {
        _status = 'Não foi possível identificar o método de pagamento.';
      } else if (approved && acknowledged) {
        _status = 'Pagamento confirmado.';
      } else {
        _status = 'Pagamento não confirmado. Verifique o resultado antes de tentar novamente.';
      }
    });
    if (approved && acknowledged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop(true);
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_processing,
        child: Scaffold(
          appBar: AppBar(title: const Text('Apple Pay')),
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(_status),
                const SizedBox(height: 16),
                if (_available && !_finished)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _checking || _processing ? null : _start,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.black,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.apple),
                      label: const Text('Pagar com Apple Pay'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}
