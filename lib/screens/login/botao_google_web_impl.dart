import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as google;

Widget botaoGoogleWeb() => SizedBox(
  height: 52,
  child: google.renderButton(configuration: google.GSIButtonConfiguration(
    size: google.GSIButtonSize.large,
    theme: google.GSIButtonTheme.outline,
    text: google.GSIButtonText.signin,
    locale: 'pt_BR',
  )),
);
