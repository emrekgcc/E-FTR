import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/workspace.dart';
import 'theme.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  final invitation = TextEditingController();
  String mode = 'login';
  bool obscure = true;
  @override
  void dispose() {
    for (final controller in [email, password, name, invitation]) {
      controller.dispose();
    }
    super.dispose();
  }

  void submit() {
    if (!form.currentState!.validate()) return;
    context.read<Workspace>().signIn(
      email.text,
      password.text,
      name: mode == 'login' ? null : name.text,
      invitation: mode == 'activate' ? invitation.text : null,
    );
  }

  void changeMode(String value) {
    setState(() {
      mode = value;
      password.clear();
    });
    context.read<Workspace>().clearError();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<Workspace>();
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 950;
            final login = Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(wide ? 48 : 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Form(
                    key: form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!wide) ...[
                          const Text(
                            'E–FTR',
                            style: TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                              color: teal,
                            ),
                          ),
                          const SizedBox(height: 44),
                        ],
                        Text(
                          mode == 'login'
                              ? 'Tekrar hoş geldiniz.'
                              : mode == 'register'
                              ? 'Takibiniz burada başlasın.'
                              : 'Kliniğinize hoş geldiniz.',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          mode == 'login'
                              ? 'Hesabınıza girin, kaldığınız yerden devam edin.'
                              : mode == 'register'
                              ? 'Hasta hesabınızı oluşturduktan sonra uzmanınızın koduyla katılım isteği gönderebilirsiniz.'
                              : 'Size iletilen uzman davetiyle hesabınızı etkinleştirin.',
                          style: const TextStyle(color: muted),
                        ),
                        const SizedBox(height: 30),
                        if (mode != 'login') ...[
                          TextFormField(
                            controller: name,
                            decoration: const InputDecoration(
                              labelText: 'Ad soyad',
                            ),
                            textCapitalization: TextCapitalization.words,
                            validator: (value) =>
                                (value?.trim().length ?? 0) < 2
                                ? 'Adınızı ve soyadınızı girin.'
                                : null,
                          ),
                          const SizedBox(height: 16),
                        ],
                        TextFormField(
                          controller: email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(
                            labelText: 'E-posta',
                          ),
                          validator: (value) => !(value?.contains('@') ?? false)
                              ? 'Geçerli bir e-posta girin.'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: password,
                          obscureText: obscure,
                          enableSuggestions: false,
                          autocorrect: false,
                          autofillHints: mode == 'login'
                              ? const [AutofillHints.password]
                              : const [AutofillHints.newPassword],
                          decoration: InputDecoration(
                            labelText: 'Parola',
                            helperText: mode == 'login'
                                ? null
                                : 'En az 12 karakter.',
                            suffixIcon: IconButton(
                              tooltip: obscure
                                  ? 'Parolayı göster'
                                  : 'Parolayı gizle',
                              onPressed: () =>
                                  setState(() => obscure = !obscure),
                              icon: Icon(
                                obscure
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          validator: (value) =>
                              (value?.length ?? 0) < (mode == 'login' ? 1 : 12)
                              ? 'Parolanızı kontrol edin.'
                              : null,
                          onFieldSubmitted: (_) => state.busy ? null : submit(),
                        ),
                        if (mode == 'activate') ...[
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: invitation,
                            decoration: const InputDecoration(
                              labelText: 'Uzman aktivasyon daveti',
                            ),
                            validator: (value) =>
                                (value?.trim().length ?? 0) < 20
                                ? 'Size iletilen daveti girin.'
                                : null,
                          ),
                        ],
                        if (state.error != null) ...[
                          const SizedBox(height: 18),
                          Text(
                            state.error!,
                            style: const TextStyle(color: Color(0xffa33a32)),
                          ),
                        ],
                        const SizedBox(height: 26),
                        FilledButton(
                          onPressed: state.busy ? null : submit,
                          child: state.busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  mode == 'login'
                                      ? 'Giriş yap'
                                      : mode == 'register'
                                      ? 'Hasta hesabı oluştur'
                                      : 'Uzman hesabını etkinleştir',
                                ),
                        ),
                        const SizedBox(height: 20),
                        TextButton(
                          onPressed: state.busy
                              ? null
                              : () => changeMode(
                                  mode == 'login' ? 'register' : 'login',
                                ),
                          child: Text(
                            mode == 'login'
                                ? 'Hasta hesabı oluştur'
                                : 'Zaten hesabım var',
                          ),
                        ),
                        if (mode == 'login')
                          TextButton(
                            onPressed: state.busy
                                ? null
                                : () => changeMode('activate'),
                            child: const Text('Uzman davetim var'),
                          ),
                        const SizedBox(height: 34),
                        const Text(
                          'Geliştirme sürümü · Gerçek hasta verisi girmeyin.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            if (!wide) return login;
            return Row(
              children: [
                Expanded(
                  child: Container(
                    color: const Color(0xff173f38),
                    padding: const EdgeInsets.all(64),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'E–FTR',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            letterSpacing: -1,
                          ),
                        ),
                        const Spacer(),
                        const Icon(
                          Icons.spa_outlined,
                          color: Color(0xffbedbbf),
                          size: 72,
                        ),
                        const SizedBox(height: 32),
                        const Text(
                          'Bakımın devamı,\naynı yerde.',
                          style: TextStyle(
                            fontSize: 48,
                            height: 1.1,
                            letterSpacing: -1.7,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'Muayeneden ev programına.\nHer adım, kendi takip ekibinizle.',
                          style: TextStyle(
                            color: Color(0xffc2d8cf),
                            fontSize: 18,
                            height: 1.6,
                          ),
                        ),
                        const Spacer(),
                        const Text(
                          'Uzmanınızla aranızdaki takip,\ndiğer kliniklerden ayrı tutulur.',
                          style: TextStyle(
                            color: Color(0xffc2d8cf),
                            height: 1.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(child: login),
              ],
            );
          },
        ),
      ),
    );
  }
}
