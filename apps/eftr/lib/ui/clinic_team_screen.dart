import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../domain/models.dart';
import '../state/workspace.dart';

class ClinicTeamScreen extends StatefulWidget {
  const ClinicTeamScreen({super.key, required this.clinic});

  final Json clinic;

  @override
  State<ClinicTeamScreen> createState() => _ClinicTeamScreenState();
}

class _ClinicTeamScreenState extends State<ClinicTeamScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  late Future<List<Json>> _team;
  bool _busy = false;
  String? _error;

  bool get _isOwner => widget.clinic['is_owner'] == true;
  String get _route => '/v1/clinics/${widget.clinic['id']}';

  @override
  void initState() {
    super.initState();
    _team = _isOwner ? _loadTeam() : Future.value([]);
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<List<Json>> _loadTeam() async => records(
    await context.read<Workspace>().api.request('GET', '$_route/team'),
  );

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
      if (body != null) _email.clear();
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
                      : () => setState(() => _team = _loadTeam()),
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
                                'Davet ettiğiniz uzman giriş ekranındaki Uzman daveti bölümünde aynı e-posta adresini ve bu kodu kullanır. Kod 72 saat geçerlidir ve bir kez kullanılabilir.',
                            body: {'email': _email.text.trim()},
                          );
                        },
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: const Text('Uzman daveti oluştur'),
                ),
              ),
            ],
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
