import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:pay/pay.dart';

class GooglePayCieloButton extends StatelessWidget {
  const GooglePayCieloButton({
    super.key,
    required this.merchantId,
    required this.valorCentavos,
    required this.onToken,
    required this.onError,
  });

  final String merchantId;
  final int valorCentavos;
  final ValueChanged<String> onToken;
  final VoidCallback onError;

  @override
  Widget build(BuildContext context) => GooglePayButton(
    paymentConfiguration: PaymentConfiguration.fromJsonString(
      jsonEncode({
        'provider': 'google_pay',
        'data': {
          'environment': 'TEST',
          'apiVersion': 2,
          'apiVersionMinor': 0,
          'allowedPaymentMethods': [
            {
              'type': 'CARD',
              'parameters': {
                'allowedAuthMethods': ['PAN_ONLY', 'CRYPTOGRAM_3DS'],
                'allowedCardNetworks': ['VISA', 'MASTERCARD'],
                'allowCreditCards': true,
              },
              'tokenizationSpecification': {
                'type': 'PAYMENT_GATEWAY',
                'parameters': {
                  'gateway': 'cielo',
                  'gatewayMerchantId': merchantId,
                },
              },
            },
          ],
          'merchantInfo': {'merchantName': 'Clubbar Homologação'},
          'transactionInfo': {'countryCode': 'BR', 'currencyCode': 'BRL'},
        },
      }),
    ),
    paymentItems: [
      PaymentItem(
        label: 'Total',
        amount: (valorCentavos / 100).toStringAsFixed(2),
        status: PaymentItemStatus.final_price,
      ),
    ],
    width: double.infinity,
    height: 56,
    type: GooglePayButtonType.pay,
    onError: (_) => onError(),
    onPaymentResult: (result) {
      final metodo = result['paymentMethodData'];
      final tokenizacao = metodo is Map ? metodo['tokenizationData'] : null;
      final token = tokenizacao is Map ? tokenizacao['token'] : null;
      if (token is String && token.isNotEmpty) {
        onToken(token);
      } else {
        onError();
      }
    },
  );
}
