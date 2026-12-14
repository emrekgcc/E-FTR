import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../domain/models.dart';
import '../state/workspace.dart';
import 'clinic_departure_dialog.dart';
import 'editors.dart';
import 'theme.dart';

class ClinicTeamScreen extends StatefulWidget {
  const ClinicTeamScreen({super.key, required this.clinic});

  final Json clinic;

  @override
  State<ClinicTeamScreen> createState() => _ClinicTeamScreenState();
}

class _ClinicTeamScreenState extends State<ClinicTeamScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _revokeRetry = RetryIdentity();
  final _departureRetry = RetryIdentity();
  late Future<List<Json>> _team;
  late Future<List<Json>> _pending;
  bool _busy = false;
  String? _error;

  bool get _isOwner => widget.clinic['is_owner'] == true;
  String get _route => '/v1/clinics/${widget.clinic['id']}';

  @override
  void initState() {
    super.initState();
    _team = _isOwner ? _loadTeam() : Future.value([]);
    _pending = _isOwner ? _loadPending() : Future.value([]);
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<List<Json>> _loadTeam() async => records(
    await context.read<Workspace>().api.request('GET', '$_route/team'),
  );

  Future<void> _removeMember(String expertId, String expertName) async {
    final state = context.read<Workspace>();
    final leaving = state.account?.id == expertId;
    final reason = await requestClinicDeparture(
      context,
      expertName: expertName,
      leaving: leaving,
    );
    if (!mounted || _busy || reason == null) return;
    final body = <String, dynamic>{'expert_id': expertId, 'reason': reason};
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await state.write(
      'POST',
      '$_route/team/remove',
      body,
      key: _departureRetry.key(body),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = ok ? null : state.error ?? 'Klinik üyeliği kaldırılamadı.';
      if (ok && _isOwner) _team = _loadTeam();
    });
    if (ok && leaving) {
      Navigator.pop(context);
    }
  }

  Future<List<Json>> _loadPending() async => records(
    await context.read<Workspace>().api.request(
      'GET',
      '$_route/team/invitations',
    ),
  );

  Future<void> _revokeInvite(Json invite) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Davet iptal edilsin mi?'),
        content: Text(
          '${invite['email']} için gönderilen kod geçersiz olacak.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Daveti iptal et'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final body = <String, dynamic>{
      'email': invite['email'],
      'expires_at': invite['expires_at'],
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<Workspace>().api.request(
        'POST',
        '$_route/team/invitations/revoke',
        body: body,
        key: _revokeRetry.key(body),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _pending = _loadPending();
        });
      }
    }
  }

  Future<void> _showCode(String title, String code, String instruction) =>
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(instruction),
              const SizedBox(height: 16),
              SelectableText(code),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Kapat'),
            ),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (!dialogContext.mounted) return;
                Navigator.pop(dialogContext);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Kod kopyalandı.')),
                );
              },
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Kopyala'),
            ),
          ],
        ),
      );

  Future<void> _generateCode({
    required String path,
    required String title,
    required String instruction,
    Json? body,
  }) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await context.read<Workspace>().api.request(
        'POST',
        '$_route/$path',
        body: body,
      );
      if (!mounted) return;
      if (body != null) {
        _email.clear();
        setState(() => _pending = _loadPending());
      }
      if (ModalRoute.of(context)?.isCurrent == true) {
        await _showCode(title, result['code'] as String, instruction);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rotateCode() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hasta katılım kodu oluştur'),
        content: const Text(
          'Varsa önceki kod geçersiz olur. Açılmış takipler ve bekleyen istekler korunur.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yeni kod oluştur'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _generateCode(
      path: 'join-code',
      title: 'Hasta katılım kodu',
      instruction:
          'Bu kodu hastanıza verin. Gönderdiği takip isteği size gelir.',
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.clinic['name'] as String)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Hasta katılımı',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Hastaların doğrudan size takip isteği göndermesi için bir kod oluşturun.',
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _rotateCode,
                icon: const Icon(Icons.key_outlined),
                label: const Text('Katılım kodu oluştur'),
              ),
            ),
            if (_isOwner) ...[
              const Divider(height: 40),
              Text(
                'Klinik ekibi',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              FutureBuilder<List<Json>>(
                future: _team,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (snapshot.hasError) {
                    return const Text('Ekip listesi yüklenemedi.');
                  }
                  final members = snapshot.data ?? [];
                  if (members.isEmpty) {
                    return const Text('Henüz ekip üyesi yok.');
                  }
                  return Column(
                    children: [
                      for (final member in members)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(member['name'] as String),
                          subtitle: Text(member['email'] as String),
                          trailing: IconButton(
                            tooltip: 'Ekip üyeliğini kaldır',
                            onPressed: _busy
                                ? null
                                : () => _removeMember(
                                    member['id'] as String,
                                    member['name'] as String,
                                  ),
                            icon: const Icon(Icons.person_remove_outlined),
                          ),
                        ),
                    ],
                  );
                },
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _team = _loadTeam();
                          _pending = _loadPending();
                        }),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Ekibi yenile'),
                ),
              ),
              const SizedBox(height: 12),
              Form(
                key: _form,
                child: TextFormField(
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Davet edilecek uzmanın e-posta adresi',
                  ),
                  validator: (value) => (value?.trim() ?? '').contains('@')
                      ? null
                      : 'E-posta adresini kontrol edin.',
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () {
                          if (!_form.currentState!.validate()) return;
                          _generateCode(
                            path: 'team/invitations',
                            title: 'Uzman davet kodu',
                            instruction:
                                'Uzman, mevcut hesabıyla Profil’den klinik davetini kabul edebilir. Yeni hesap için giriş ekranındaki Uzman daveti bölümünü kullanır. Kod davet edilen e-postaya bağlıdır, 72 saat geçerlidir ve bir kez kullanılabilir.',
                            body: {'email': _email.text.trim()},
                          );
                        },
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: const Text('Uzman daveti oluştur'),
                ),
              ),
              const Divider(height: 40),
              Text(
                'Bekleyen davetler',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              FutureBuilder<List<Json>>(
                future: _pending,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (snapshot.hasError) {
                    return const Text('Bekleyen davetler yüklenemedi.');
                  }
                  final invitations = snapshot.data ?? [];
                  if (invitations.isEmpty) {
                    return const Text('Bekleyen uzman daveti yok.');
                  }
                  return Column(
                    children: [
                      for (final invite in invitations)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(invite['email'] as String),
                          subtitle: Text(
                            'Son gün: ${dayLabel(invite['expires_at'])}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Daveti iptal et',
                            onPressed: _busy
                                ? null
                                : () => _revokeInvite(invite),
                            icon: const Icon(Icons.cancel_outlined),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
            if (context.watch<Workspace>().account case final account?
                when !_isOwner)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _removeMember(account.id, account.name),
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('Klinikten ayrıl'),
                ),
              ),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

Future<void> showExistingExpertInvite(BuildContext context) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => const _ExistingExpertInviteDialog(),
);

class _ExistingExpertInviteDialog extends StatefulWidget {
  const _ExistingExpertInviteDialog();

  @override
  State<_ExistingExpertInviteDialog> createState() =>
      _ExistingExpertInviteDialogState();
}

class _ExistingExpertInviteDialogState
    extends State<_ExistingExpertInviteDialog> {
  final _form = GlobalKey<FormState>();
  final _retry = RetryIdentity();
  String _code = '';
  String? _error;
  bool _saving = false;

  Future<void> _accept() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = <String, dynamic>{'invitation': _code.trim()};
    final state = context.read<Workspace>();
    final ok = await state.write(
      'POST',
      '/v1/clinics/team/accept',
      body,
      key: _retry.key(body),
    );
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Klinik ekibine katıldınız.')),
      );
      Navigator.pop(context);
    } else {
      setState(() {
        _saving = false;
        _error = state.error ?? 'Davet kabul edilemedi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('Klinik davetini kabul et'),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Davetin ${context.read<Workspace>().account?.email ?? 'hesabınızın e-posta adresine'} gönderilmiş olması gerekir.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                autofocus: true,
                enabled: !_saving,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Uzman davet kodu',
                ),
                onChanged: (value) => _code = value,
                validator: (value) => (value?.trim().length ?? 0) < 20
                    ? 'Davet kodunu kontrol edin.'
                    : null,
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _saving ? null : _accept,
          child: Text(_saving ? 'Kabul ediliyor…' : 'Daveti kabul et'),
        ),
      ],
    ),
  );
}
