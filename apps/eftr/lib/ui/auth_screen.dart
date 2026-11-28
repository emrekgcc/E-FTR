import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/demo_accounts.dart';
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
  bool obscure = true, manualLogin = false;
  String? signingEmail;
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

  Future<void> chooseAccount(DemoAccount account) async {
    setState(() => signingEmail = account.email);
    await context.read<Workspace>().signIn(account.email, account.password);
    if (mounted) setState(() => signingEmail = null);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<Workspace>();
    final demoPicker = state.isDemo && !manualLogin && mode == 'login';
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: line)),
              ),
              child: Row(
                children: [
                  const Brand(size: 20),
                  const Spacer(),
                  if (state.isDemo)
                    const StatusTag('ÖRNEK ORTAM', color: accent),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: demoPicker ? 840 : 360,
                    ),
                    child: demoPicker ? _scenarios(state) : _form(state),
                  ),
                ),
              ),
            ),
            if (!state.isDemo)
              const Padding(
                padding: EdgeInsets.all(16),
                child: StatusTag('Geliştirme sürümü · Yalnızca örnek veriler'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _scenarios(Workspace state) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Örnek senaryolar',
        style: Theme.of(context).textTheme.headlineLarge,
      ),
      const SizedBox(height: 26),
      LayoutBuilder(
        builder: (context, size) {
          final narrow = size.maxWidth < 620;
          return Wrap(
            spacing: 20,
            runSpacing: 20,
            children: state.scenarios
                .asMap()
                .entries
                .map(
                  (entry) => SizedBox(
                    width: narrow ? size.maxWidth : (size.maxWidth - 20) / 2,
                    child: _scenario(entry.value, entry.key, state),
                  ),
                )
                .toList(),
          );
        },
      ),
      if (state.error != null)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            state.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      const SizedBox(height: 20),
      TextButton.icon(
        onPressed: state.busy ? null : () => setState(() => manualLogin = true),
        icon: const Icon(Icons.login, size: 16),
        label: const Text('E-posta ile giriş'),
      ),
    ],
  );

  Widget _scenario(DemoScenario scenario, int index, Workspace state) => Panel(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    index == 0
                        ? Icons.accessibility_new
                        : Icons.restaurant_outlined,
                    size: 22,
                    color: accent,
                  ),
                  const Spacer(),
                  Text(
                    '0${index + 1}',
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                scenario.title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(scenario.summary, style: const TextStyle(color: muted)),
            ],
          ),
        ),
        const Divider(height: 1),
        ...scenario.accounts.map(
          (account) => Material(
            color: Colors.transparent,
            child: InkWell(
              key: ValueKey('demo-${account.email}'),
              onTap: state.busy ? null : () => chooseAccount(account),
              child: Semantics(
                button: true,
                enabled: !state.busy,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  child: Row(
                    children: [
                      Avatar(account.name, size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              account.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              account.role,
                              style: const TextStyle(
                                color: muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (state.busy && signingEmail == account.email)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        const Icon(Icons.arrow_forward, size: 17, color: muted),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _form(Workspace state) => Form(
    key: form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.isDemo)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: state.busy
                  ? null
                  : () => setState(() {
                      manualLogin = false;
                      mode = 'login';
                    }),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Senaryolar'),
            ),
          ),
        Text(
          mode == 'login'
              ? 'Giriş'
              : mode == 'register'
              ? 'Hasta hesabı'
              : 'Uzman hesabı',
          style: Theme.of(context).textTheme.headlineLarge,
        ),
        const SizedBox(height: 30),
        if (mode != 'login') ...[
          TextFormField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Ad soyad'),
            validator: (value) => (value?.trim().length ?? 0) < 2
                ? 'Adınızı ve soyadınızı girin.'
                : null,
          ),
          const SizedBox(height: 18),
        ],
        TextFormField(
          controller: email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(labelText: 'E-posta'),
          validator: (value) => !(value?.contains('@') ?? false)
              ? 'Geçerli bir e-posta girin.'
              : null,
        ),
        const SizedBox(height: 18),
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
            helperText: mode == 'login' ? null : 'En az 12 karakter',
            suffixIcon: IconButton(
              tooltip: obscure ? 'Parolayı göster' : 'Parolayı gizle',
              onPressed: () => setState(() => obscure = !obscure),
              icon: Icon(
                obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 20,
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
          const SizedBox(height: 18),
          TextFormField(
            controller: invitation,
            decoration: const InputDecoration(labelText: 'Uzman daveti'),
            validator: (value) => (value?.trim().length ?? 0) < 20
                ? 'Size iletilen daveti girin.'
                : null,
          ),
        ],
        if (state.error != null) ...[
          const SizedBox(height: 18),
          Text(
            state.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: state.busy ? null : submit,
          child: state.busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  mode == 'login'
                      ? 'Giriş yap'
                      : mode == 'register'
                      ? 'Hasta hesabı oluştur'
                      : 'Hesabı etkinleştir',
                ),
        ),
        const SizedBox(height: 20),
        TextButton(
          onPressed: state.busy
              ? null
              : () => changeMode(mode == 'login' ? 'register' : 'login'),
          child: Text(mode == 'login' ? 'Hasta hesabı oluştur' : 'Girişe dön'),
        ),
        if (mode == 'login')
          TextButton(
            onPressed: state.busy ? null : () => changeMode('activate'),
            child: const Text('Uzman davetim var'),
          ),
      ],
    ),
  );
}
