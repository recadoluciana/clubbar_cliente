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

  static bool get googlePayCieloSandbox =>
      isDev && apiBaseUrl == _apiDesenvolvimento;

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
    return usarOrdersApplePay(api: servidor) &&
        pagina.host == 'app.clubbar.com.br' &&
        merchant == 'merchant.br.com.clubbar';
  }

  static bool usarOrdersApplePay({String? api}) {
    final servidor = api ?? apiBaseUrl;
    return servidor == _apiDesenvolvimento ||
        servidor == _apiProducao ||
        servidor == _apiProducaoRailway;
  }

  static bool applePayWebPermitido({
    required double valor,
    required bool ingresso,
    required bool produtosHabilitados,
    String? api,
  }) {
    if (!valor.isFinite || valor < 0.01) return false;
    return usarOrdersApplePay(api: api) && !ingresso && produtosHabilitados;
  }

  static String _removerBarraFinal(String valor) {
    var resultado = valor;
    while (resultado.endsWith('/')) {
      resultado = resultado.substring(0, resultado.length - 1);
    }
    return resultado;
  }
}
