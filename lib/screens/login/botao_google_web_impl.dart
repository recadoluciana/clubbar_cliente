import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as google;

Widget botaoGoogleWeb({required double largura}) => SizedBox(
  height: 40,
  child: google.renderButton(
    configuration: google.GSIButtonConfiguration(
      size: largura < 200
          ? google.GSIButtonSize.medium
          : google.GSIButtonSize.large,
      theme: google.GSIButtonTheme.outline,
      text: largura < 200
          ? google.GSIButtonText.signin
          : google.GSIButtonText.signinWith,
      shape: google.GSIButtonShape.rectangular,
      logoAlignment: google.GSIButtonLogoAlignment.center,
      minimumWidth: largura,
      locale: 'pt_BR',
    ),
  ),
);
