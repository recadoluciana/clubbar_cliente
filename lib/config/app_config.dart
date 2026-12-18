import 'package:flutter/services.dart';

class AppConfig {
  static const String _apiDesenvolvimento =
      'https://apiclubbar-desenvolvimento.up.railway.app';
  static const String _apiProducao = 'https://api.clubbar.com.br';
  static const String _apiProducaoRailway =
      'https://apiclubbar-production.up.railway.app';

  static String get ambiente {
    switch (appFlavor) {
      case 'dev':
        return 'DESENVOLVIMENTO';
      case 'prod':
        return 'PRODUCAO';
      default:
        return 'NAO DEFINIDO';
    }
  }

  static bool get isDev => appFlavor == 'dev';
  static bool get isProd => appFlavor == 'prod';

  static String get apiBaseUrl {
    const urlInformada = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: '',
    );

    if (urlInformada.trim().isNotEmpty) {
      return _removerBarraFinal(urlInformada.trim());
    }

    switch (appFlavor) {
      case 'dev':
        return _apiDesenvolvimento;
      case 'prod':
        return _apiProducao;
      default:
        // Mantem producao como fallback em plataformas sem flavor, como Web.
        return _apiProducao;
    }
  }

  /// Endereço público do Clubbar Client para links compartilhados.
  static String get appWebUrl {
    const urlInformada = String.fromEnvironment(
      'APP_WEB_URL',
      defaultValue: '',
    );
    if (urlInformada.trim().isNotEmpty) {
      return _removerBarraFinal(urlInformada.trim());
    }
    return isDev
        ? 'https://clubbarclient-desenvolvimento.up.railway.app'
        : 'https://app.clubbar.com.br';
  }

  static const String siteUrl = String.fromEnvironment(
    'SITE_URL',
    defaultValue: 'https://clubbar.com.br',
  );

  /// Client ID Web do OAuth criado no Google Cloud. Nunca contém segredo.
  static const String googleOAuthClientId = String.fromEnvironment(
    'GOOGLE_OAUTH_CLIENT_ID',
    defaultValue: '',
  );

  /// Service ID e URL de retorno cadastrados em Sign in with Apple.
  static const String appleServiceId = String.fromEnvironment(
    'APPLE_SERVICE_ID',
    defaultValue: '',
  );

  static const String appleRedirectUri = String.fromEnvironment(
    'APPLE_REDIRECT_URI',
    defaultValue: '',
  );

  // Identificadores públicos. Os certificados ficam com o Mercado Pago.
  static const String applePayCertificateId = String.fromEnvironment(
    'APPLE_PAY_CERTIFICATE_ID',
    defaultValue: '',
  );
  static const String applePayMerchantId = String.fromEnvironment(
    'APPLE_PAY_MERCHANT_ID',
    defaultValue: 'merchant.br.com.clubbar.desenvolvimento',
  );

  static bool _pilotoApplePay = false;
  static bool get pilotoApplePay => _pilotoApplePay;

  static void iniciarApplePayWeb(Uri pagina) {
    // O roteador pode alterar a URL durante a navegação até o carrinho.
    _pilotoApplePay = pagina.queryParameters['applePay'] == '1';
  }

  static bool applePayWebDisponivel(
    Uri pagina, {
    String? api,
    String merchant = applePayMerchantId,
    String certificado = applePayCertificateId,
  }) {
    if (pagina.scheme != 'https' ||
        pagina.port != 443 ||
        certificado.trim().isEmpty) {
      return false;
    }
    final servidor = api ?? apiBaseUrl;
    if (servidor == _apiDesenvolvimento) {
      return pagina.host == 'dev-app.clubbar.com.br' &&
          merchant == 'merchant.br.com.clubbar.desenvolvimento';
    }
    return _pilotoApplePay &&
        (servidor == _apiProducao || servidor == _apiProducaoRailway) &&
        pagina.host == 'app.clubbar.com.br' &&
        merchant == 'merchant.br.com.clubbar';
  }

  static bool valorApplePayPermitido(double valor, {String? api}) =>
      valor.isFinite &&
      valor > 0 &&
      ((api ?? apiBaseUrl) == _apiDesenvolvimento || valor == 10.0);

  // Exclusivo do callback do Apple Pay web, após validar domínio e piloto.
  static bool usarOrdersApplePay({
    required int lojaId,
    required double valor,
    required bool ingresso,
    String? api,
  }) {
    final servidor = api ?? apiBaseUrl;
    return _pilotoApplePay &&
        (servidor == _apiProducao || servidor == _apiProducaoRailway) &&
        lojaId == 2 &&
        !ingresso &&
        valor == 10.0;
  }

  static String _removerBarraFinal(String valor) {
    var resultado = valor;
    while (resultado.endsWith('/')) {
      resultado = resultado.substring(0, resultado.length - 1);
    }
    return resultado;
  }
}
