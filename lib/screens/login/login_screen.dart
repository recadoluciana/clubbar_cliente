import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../config/app_config.dart';
import '../../models/auth_response.dart';
import '../../services/api_service.dart';
import '../../services/auth_storage.dart';
import '../cadastro/cadastro_screen.dart';
import '../esqueceu_senha/esqueceu_senha_screen.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../services/main_navigation_controller.dart';
import '../main/main_navigation_screen.dart';
import '../../utils/app_snackbar.dart';
import 'termos_uso_screen.dart';
import '../pagamento/politica_compra_screen.dart';
import 'botao_google_web.dart';

@visibleForTesting
bool loginAppleCanceladoNoNavegador(SignInWithAppleCredentialsException erro) =>
    erro.message == 'Authentication failed with popup_closed_by_user';

class LoginScreen extends StatefulWidget {
  final bool mostrarVoltar;
  final bool retornarAoConcluir;

  const LoginScreen({super.key, this.mostrarVoltar = true, this.retornarAoConcluir = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final emailController = TextEditingController();
  final senhaController = TextEditingController();
  final senhaFocusNode = FocusNode();

  final apiService = ApiService();
  final authStorage = AuthStorage();

  bool carregando = false;
  bool obscureSenha = true;
  bool corujaOlhoFechado = false;
  bool carregandoSocial = false;
  bool _preparandoGoogleWeb = false;
  bool _googleWebPronto = false;
  GoogleSignIn? _googleWeb;
  StreamSubscription<GoogleSignInAccount?>? _assinaturaGoogle;

  Timer? _timerCoruja;

  void _liberarFocoSenha() {
    FocusManager.instance.primaryFocus?.unfocus();
    senhaFocusNode.unfocus();
  }

  void _preservarCredenciais(String email, String senha) {
    emailController.value = TextEditingValue(
      text: email,
      selection: TextSelection.collapsed(offset: email.length),
    );
    senhaController.value = TextEditingValue(
      text: senha,
      selection: TextSelection.collapsed(offset: senha.length),
    );
  }

  @override
  void initState() {
    super.initState();
    if (kIsWeb) unawaited(_prepararGoogleWeb());

    _timerCoruja = Timer.periodic(const Duration(milliseconds: 1800), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      setState(() {
        corujaOlhoFechado = true;
      });

      Future.delayed(const Duration(milliseconds: 180), () {
        if (!mounted) return;

        setState(() {
          corujaOlhoFechado = false;
        });
      });
    });
  }

  @override
  void dispose() {
    _assinaturaGoogle?.cancel();
    _timerCoruja?.cancel();
    emailController.dispose();
    senhaController.dispose();
    senhaFocusNode.dispose();
    super.dispose();
  }

  Future<void> _prepararGoogleWeb() async {
    if (_preparandoGoogleWeb) return;
    setState(() {
      _preparandoGoogleWeb = true;
      _googleWebPronto = false;
    });
    try {
      final clientId = (await apiService.obterGoogleOAuthClientId()
              .timeout(const Duration(seconds: 10)))?.trim() ??
          AppConfig.googleOAuthClientId.trim();
      if (clientId.isEmpty) throw Exception('Login Google indisponível.');
      final google = _googleWeb ??= GoogleSignIn(clientId: clientId, scopes: const ['email']);
      _assinaturaGoogle ??= google.onCurrentUserChanged.listen((conta) {
        if (conta != null && mounted) unawaited(_entrarGoogleWeb(conta));
      });
      await google.isSignedIn().timeout(const Duration(seconds: 15));
      if (mounted) setState(() => _googleWebPronto = true);
    } catch (_) {
      if (mounted) setState(() => _googleWebPronto = false);
    } finally {
      if (mounted) setState(() => _preparandoGoogleWeb = false);
    }
  }

  Future<void> _entrarGoogleWeb(GoogleSignInAccount conta) async {
    if (carregando || carregandoSocial) return;
    setState(() => carregandoSocial = true);
    try {
      final autenticacao = await conta.authentication.timeout(const Duration(seconds: 15));
      final idToken = autenticacao.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw Exception('Não foi possível confirmar sua conta Google.');
      }
      final resposta = await apiService.loginSocial(provedor: 'google', idToken: idToken)
          .timeout(const Duration(seconds: 25));
      await _concluirLogin(resposta);
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(context, erro is TimeoutException
            ? 'O login demorou para responder. Tente novamente.'
            : traduzirErro(erro.toString(), preservarMensagem: true));
      }
      try {
        await _googleWeb?.signOut().timeout(const Duration(seconds: 3));
      } catch (_) {}
    } finally {
      if (mounted) setState(() => carregandoSocial = false);
    }
  }

  String traduzirErro(String erro, {bool preservarMensagem = false}) {
    final mensagem = erro.replaceFirst('Exception: ', '').trim();
    if (preservarMensagem) {
      return mensagem.isEmpty
          ? 'Não foi possível concluir o login. Tente novamente.'
          : mensagem;
    }

    final msg = erro.toLowerCase();

    if (msg.contains('login com google') ||
        msg.contains('login com apple') ||
        msg.contains('conta google') ||
        msg.contains('conta apple') ||
        msg.contains('cadastro no clubbar') ||
        msg.contains('conta social')) {
      return erro.replaceFirst('Exception: ', '');
    }

    if (msg.contains('e-mail digitado não encontrado') ||
        msg.contains('email digitado não encontrado')) {
      return 'E-mail digitado não encontrado. Verifique o e-mail informado.';
    }

    if (msg.contains('senha não está correta') ||
        msg.contains('senha nao esta correta')) {
      return 'Senha não está correta. Verifique e tente novamente.';
    }

    if (msg.contains('invalid credentials')) {
      return 'E-mail digitado não encontrado. Verifique o e-mail informado.';
    }

    if (msg.contains('senha')) {
      return 'Senha não está correta. Verifique e tente novamente.';
    }

    if (msg.contains('email') || msg.contains('e-mail')) {
      return 'E-mail digitado não encontrado. Verifique o e-mail informado.';
    }

    if (msg.contains('connection') ||
        msg.contains('socket') ||
        msg.contains('failed host lookup')) {
      return 'Erro de conexão com o servidor.';
    }

    return 'Não foi possível fazer login. Tente novamente.';
  }

  Future<void> fazerLogin() async {
    final email = emailController.text.trim();
    final senha = senhaController.text;

    if (email.isEmpty) {
      AppSnackBar.erro(context, 'Informe o e-mail para realizar o login.');
      return;
    }

    if (!email.contains('@') || !email.contains('.')) {
      AppSnackBar.erro(context, 'Informe um e-mail válido.');
      return;
    }

    if (senha.isEmpty) {
      AppSnackBar.erro(context, 'Informe a senha para realizar o login.');
      return;
    }

    if (senha.length < 6) {
      AppSnackBar.erro(context, 'A senha deve ter pelo menos 6 caracteres.');
      return;
    }

    setState(() {
      carregando = true;
    });

    try {
      final response = await apiService.login(email: email, senha: senha);

      await _concluirLogin(response);
    } catch (e) {
      if (!mounted) return;

      _preservarCredenciais(email, senha);
      AppSnackBar.erro(context, traduzirErro(e.toString()));
    } finally {
      if (mounted) {
        setState(() {
          carregando = false;
        });
      }
    }
  }

  Future<void> _concluirLogin(AuthResponse response) async {
    await authStorage.salvarLogin(
      token: response.accessToken,
      clienteId: response.clienteId ?? 0,
      nomeCliente: response.nmcliente ?? '',
    );

    if (!mounted) return;

    AppSnackBar.sucesso(context, 'Login realizado com sucesso!');
    if (widget.retornarAoConcluir && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
      return;
    }
    MainNavigationController.irParaHome();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      (_) => false,
    );
  }

  Future<void> fazerLoginSocial(String provedor) async {
    if (carregando || carregandoSocial) return;

    setState(() => carregandoSocial = true);
    try {
      late final String idToken;
      String? accessToken;
      String? authorizationCode;

      if (provedor == 'google') {
        final googleOAuthClientId =
            !kIsWeb && defaultTargetPlatform == TargetPlatform.android
                ? '495413135257-5seomcf9qirheq60iojbf4k5k16bnb9s.apps.googleusercontent.com'
                : (await apiService.obterGoogleOAuthClientId())?.trim() ??
                    AppConfig.googleOAuthClientId.trim();
        if (googleOAuthClientId.isEmpty) {
          throw Exception('O login com Google ainda não está configurado.');
        }

        final google = GoogleSignIn(
          scopes: const ['email'],
          // No iOS o identificador específico do app vem do Info.plist;
          // o ID web identifica o servidor que valida o token.
          clientId: !kIsWeb
              ? null
              : googleOAuthClientId,
          // O backend valida o idToken; informar explicitamente o client ID
          // do servidor evita que o fluxo web retorne somente o perfil.
          serverClientId: kIsWeb ? null : googleOAuthClientId,
        );
        final conta = await google.signIn();
        if (conta == null) return;

        final autenticacao = await conta.authentication;
        idToken = autenticacao.idToken ?? '';
        accessToken = autenticacao.accessToken;
        if (idToken.isEmpty && (accessToken == null || accessToken.isEmpty)) {
          throw Exception('Não foi possível confirmar sua conta Google.');
        }
      } else {
        final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
        final random = Random.secure();
        String gerarAleatorio() => base64UrlEncode(
              List<int>.generate(32, (_) => random.nextInt(256)),
            ).replaceAll('=', '');
        final state = android ? gerarAleatorio() : null;
        final nonce = android ? gerarAleatorio() : null;
        if (kIsWeb &&
            (AppConfig.appleServiceId.trim().isEmpty ||
                AppConfig.appleRedirectUri.trim().isEmpty)) {
          throw Exception('O login com Apple ainda não está configurado.');
        }

        final credencial = await SignInWithApple.getAppleIDCredential(
          scopes: const [AppleIDAuthorizationScopes.email],
          state: state,
          nonce: nonce,
          webAuthenticationOptions: android
              ? WebAuthenticationOptions(
                  clientId: 'br.com.clubbar.login.web',
                  redirectUri: Uri.parse('https://api.clubbar.com.br/auth/apple/android/callback'),
                )
              : kIsWeb
              ? WebAuthenticationOptions(
                  clientId: AppConfig.appleServiceId,
                  redirectUri: Uri.parse(AppConfig.appleRedirectUri),
                )
              : null,
        );
        idToken = credencial.identityToken ?? '';
        if (android) {
          if (credencial.state != state || idToken.isEmpty) {
            throw Exception('Não foi possível confirmar o login Apple. Tente novamente.');
          }
          final partes = idToken.split('.');
          if (partes.length != 3) {
            throw Exception('Resposta Apple inválida.');
          }
          final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(partes[1]))));
          if (payload is! Map || payload['nonce'] != nonce) {
            throw Exception('Não foi possível confirmar o login Apple. Tente novamente.');
          }
        }
        authorizationCode = credencial.authorizationCode;
        if (idToken.isEmpty) {
          throw Exception('Não foi possível confirmar sua conta Apple.');
        }
      }

      final response = await apiService.loginSocial(
        provedor: provedor,
        idToken: idToken.isEmpty ? null : idToken,
        accessToken: accessToken,
        authorizationCode: authorizationCode,
      );
      await _concluirLogin(response);
    } on SignInWithAppleAuthorizationException catch (erro) {
      if (erro.code != AuthorizationErrorCode.canceled && mounted) {
        AppSnackBar.erro(context, 'Não foi possível entrar com a Apple.');
      }
    } on SignInWithAppleCredentialsException catch (erro) {
      if (!loginAppleCanceladoNoNavegador(erro) && mounted) {
        AppSnackBar.erro(context, 'Não foi possível entrar com a Apple.');
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          traduzirErro(erro.toString(), preservarMensagem: true),
        );
      }
    } finally {
      if (mounted) setState(() => carregandoSocial = false);
    }
  }

  InputDecoration campoDecoracao({
    required String label,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.amber, width: 1.8),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: ClubbarAppBar(
        mostrarVoltar: true,
        mostrarSessao: false,
        onVoltar: () {
          if (widget.retornarAoConcluir && Navigator.of(context).canPop()) {
            Navigator.of(context).pop(false);
            return;
          }
          MainNavigationController.irParaHome();
          Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
            (_) => false,
          );
        },
      ),
      extendBodyBehindAppBar: true,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(color: Color(0xFFF7F7F7)),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Column(
                  children: [
                    Image.asset(
                      corujaOlhoFechado
                          ? 'assets/images/corujao_piscando.png'
                          : 'assets/images/corujao.png',
                      height: 100,
                    ),
                    const SizedBox(height: 24),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.16),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Login',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey.shade900,
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            TextField(
                              controller: emailController,
                              keyboardType: TextInputType.emailAddress,
                              decoration: campoDecoracao(
                                label: 'E-mail',
                                icon: Icons.email_outlined,
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: senhaController,
                              focusNode: senhaFocusNode,
                              obscureText: obscureSenha,
                              decoration: campoDecoracao(
                                label: 'Senha',
                                icon: Icons.lock_outline,
                                suffixIcon: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (senhaController.text.isNotEmpty)
                                      IconButton(
                                        tooltip: 'Limpar senha',
                                        onPressed: () {
                                          senhaController.clear();
                                          setState(() {});
                                          senhaFocusNode.requestFocus();
                                        },
                                        icon: const Icon(Icons.clear_rounded),
                                      ),
                                    IconButton(
                                      tooltip: obscureSenha
                                          ? 'Mostrar senha'
                                          : 'Ocultar senha',
                                      onPressed: () {
                                        setState(() {
                                          obscureSenha = !obscureSenha;
                                        });
                                      },
                                      icon: Icon(
                                        obscureSenha
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              onChanged: (_) {
                                setState(() {});
                              },
                              onSubmitted: (_) => fazerLogin(),
                            ),
                            const SizedBox(height: 18),
                            SizedBox(
                              width: double.infinity,
                              height: 54,
                              child: ElevatedButton(
                                onPressed: carregando ? null : fazerLogin,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.amber,
                                  foregroundColor: Colors.black,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                ),
                                child: carregando
                                    ? const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.6,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                Colors.black,
                                              ),
                                        ),
                                      )
                                    : const Text(
                                        'Entrar',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                Expanded(
                                  child: Divider(color: Colors.grey.shade300),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text(
                                    'ou entre com',
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Divider(color: Colors.grey.shade300),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: kIsWeb
                                      ? _googleWebPronto
                                          ? IgnorePointer(
                                              ignoring: carregandoSocial || carregando,
                                              child: botaoGoogleWeb(),
                                            )
                                          : OutlinedButton(
                                              onPressed: _preparandoGoogleWeb ? null : _prepararGoogleWeb,
                                              child: Text(_preparandoGoogleWeb
                                                  ? 'Preparando Google...'
                                                  : 'Tentar Google novamente'),
                                            )
                                      : OutlinedButton.icon(
                                    onPressed: carregandoSocial || carregando
                                        ? null
                                        : () => fazerLoginSocial('google'),
                                    icon: ShaderMask(
                                      blendMode: BlendMode.srcIn,
                                      shaderCallback: (bounds) =>
                                          const SweepGradient(
                                            colors: [
                                              Color(0xFF4285F4),
                                              Color(0xFF34A853),
                                              Color(0xFFFBBC05),
                                              Color(0xFFEA4335),
                                              Color(0xFF4285F4),
                                            ],
                                          ).createShader(bounds),
                                      child: const Text(
                                        'G',
                                        style: TextStyle(
                                          fontSize: 25,
                                          fontWeight: FontWeight.w900,
                                          height: 1,
                                        ),
                                      ),
                                    ),
                                    label: const Text(
                                      'Conta Google',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 52),
                                      backgroundColor: Colors.white,
                                      foregroundColor: Colors.grey.shade800,
                                      side: BorderSide(
                                        color: Colors.grey.shade300,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: carregandoSocial || carregando
                                        ? null
                                        : () => fazerLoginSocial('apple'),
                                    icon: const Icon(
                                      Icons.apple,
                                      size: 27,
                                      color: Colors.black,
                                    ),
                                    label: const Text(
                                      'Conta Apple',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 52),
                                      backgroundColor: Colors.white,
                                      foregroundColor: Colors.black,
                                      side: BorderSide(
                                        color: Colors.grey.shade300,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                TextButton(
                                  onPressed: () async {
                                    _liberarFocoSenha();
                                    final ok = await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const CadastroClienteScreen(),
                                      ),
                                    );

                                    if (!context.mounted) return;
                                    _liberarFocoSenha();
                                    if (ok == true) {
                                      AppSnackBar.aviso(
                                        context,
                                        'Agora faça login para continuar.',
                                      );
                                    }
                                  },
                                  child: const Text('Cadastre-se aqui'),
                                ),
                                const Text(' | '),
                                TextButton(
                                  onPressed: carregando
                                      ? null
                                      : () async {
                                          _liberarFocoSenha();
                                          await Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  const EsqueceuSenhaScreen(),
                                            ),
                                          );
                                          if (!context.mounted) return;
                                          _liberarFocoSenha();
                                        },
                                  child: const Text('Esqueceu a senha?'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Consulte os ',
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 13,
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const TermosUsoScreen(),
                            ),
                          ),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Termos de Uso',
                            style: TextStyle(
                              fontSize: 13,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                        Text(
                          ' e a ',
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 13,
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const PoliticaCompraScreen(
                                tipo: 'PRIVACIDADE',
                              ),
                            ),
                          ),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Política de Privacidade',
                            style: TextStyle(
                              fontSize: 13,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                        Text(
                          ' do Clubbar.',
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
