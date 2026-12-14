import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/workspace.dart';

Future<bool?> showAccountEmailDialog(
  BuildContext context, {
  required String email,
  required bool resetPassword,
}) {
  final state = context.read<Workspace>();
  return showDialog<bool>(
    context: context,
    builder: (_) => _AccountEmailDialog(
      state: state,
      email: email,
      resetPassword: resetPassword,
    ),
  );
}

class _AccountEmailDialog extends StatefulWidget {
  const _AccountEmailDialog({
    required this.state,
    required this.email,
    required this.resetPassword,
  });
  final Workspace state;
  final String email;
  final bool resetPassword;

  @override
  State<_AccountEmailDialog> createState() => _AccountEmailDialogState();
}

class _AccountEmailDialogState extends State<_AccountEmailDialog> {
  final form = GlobalKey<FormState>();
  late final email = TextEditingController(text: widget.email);
  final code = TextEditingController();
  final password = TextEditingController();
  final repeatedPassword = TextEditingController();
  bool sent = false;
  bool busy = false;
  String? error;

  String get endpoint => widget.resetPassword
      ? '/v1/auth/password-reset'
      : '/v1/auth/email-verification';

  @override
  void dispose() {
    for (final controller in [email, code, password, repeatedPassword]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> submit({required bool requestCode}) async {
    if (busy || (!requestCode && !form.currentState!.validate())) return;
    if (requestCode && !sent && !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    final token = widget.state.api.token;
    try {
      await widget.state.api.request(
        'POST',
        requestCode ? '$endpoint/request' : '$endpoint/confirm',
        body: requestCode
            ? widget.resetPassword
                  ? {'email': email.text.trim()}
                  : null
            : {
                'code': code.text.trim(),
                if (widget.resetPassword) 'password': password.text,
              },
      );
      if (!mounted) return;
      if (widget.state.api.token != token) {
        Navigator.pop(context);
      } else if (requestCode) {
        code.clear();
        setState(() => sent = true);
      } else {
        Navigator.pop(context, true);
      }
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.resetPassword ? 'Parola sıfırla' : 'E-postayı doğrula'),
    content: SizedBox(
      width: 400,
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.resetPassword)
              TextFormField(
                controller: email,
                readOnly: sent,
                enabled: !busy,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'Hesap e-postası'),
                validator: (value) => value?.contains('@') == true
                    ? null
                    : 'Geçerli bir e-posta girin.',
              )
            else
              Text(widget.email),
            if (sent) ...[
              const SizedBox(height: 12),
              Text(
                widget.resetPassword
                    ? 'Bu adres bir hesaba bağlıysa gelen kutusuna bir kod gönderilir.'
                    : 'Gelen kutunuzdaki kodu girin.',
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: code,
                enabled: !busy,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: const [AutofillHints.oneTimeCode],
                decoration: const InputDecoration(labelText: 'E-posta kodu'),
                validator: (value) => (value?.trim().length ?? 0) < 32
                    ? 'E-postadaki kodu girin.'
                    : null,
              ),
              if (widget.resetPassword) ...[
                const SizedBox(height: 14),
                TextFormField(
                  controller: password,
                  enabled: !busy,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const [AutofillHints.newPassword],
                  decoration: const InputDecoration(
                    labelText: 'Yeni parola',
                    helperText: 'En az 12 karakter',
                  ),
                  validator: (value) => (value?.length ?? 0) < 12
                      ? 'En az 12 karakter girin.'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: repeatedPassword,
                  enabled: !busy,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'Parolayı tekrar gir',
                  ),
                  validator: (value) =>
                      value != password.text ? 'Parolalar eşleşmiyor.' : null,
                ),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: busy ? null : () => submit(requestCode: true),
                  child: const Text('Yeni kod iste'),
                ),
              ),
            ],
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Kapat'),
      ),
      FilledButton(
        onPressed: busy ? null : () => submit(requestCode: !sent),
        child: Text(
          !sent
              ? 'Kod gönder'
              : widget.resetPassword
              ? 'Parolayı değiştir'
              : 'Doğrula',
        ),
      ),
    ],
  );
}
