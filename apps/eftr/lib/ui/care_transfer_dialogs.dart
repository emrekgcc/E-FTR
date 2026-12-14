import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../domain/models.dart';
import '../state/workspace.dart';
import 'editors.dart';
import 'theme.dart';

Future<void> showTransferStart(BuildContext context, Care care) => showDialog(
  context: context,
  builder: (_) => _TransferStart(care: care),
);

Future<void> showTransferInbox(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _TransferInbox());

class _TransferStart extends StatefulWidget {
  const _TransferStart({required this.care});

  final Care care;

  @override
  State<_TransferStart> createState() => _TransferStartState();
}

class _TransferStartState extends State<_TransferStart> {
  final _retry = RetryIdentity();
  late final Future<dynamic> _targets;
  String? _target;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _targets = context.read<Workspace>().api.request(
      'GET',
      '/v1/relationships/${widget.care.id}/transfer-targets',
    );
  }

  Future<void> _send() async {
    final target = _target;
    if (target == null || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final state = context.read<Workspace>();
    final body = <String, dynamic>{'target_id': target};
    final success = await state.write(
      'POST',
      '/v1/relationships/${widget.care.id}/transfers',
      body,
      key: _retry.key(body),
    );
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Devir isteği hasta onayına gönderildi.')),
      );
      Navigator.pop(context);
    } else {
      setState(() {
        _saving = false;
        _error = state.error ?? 'Devir isteği gönderilemedi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(
        widget.care.closed ? 'Kapalı takibi devret' : 'Hasta devri başlat',
      ),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: FutureBuilder<dynamic>(
          future: _targets,
          builder: (context, snapshot) {
            if (snapshot.hasError) return Text(snapshot.error.toString());
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            final targets = records(snapshot.data);
            if (targets.isEmpty) {
              return const Text(
                'Klinikte devri üstlenebilecek başka uzman yok.',
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Yeni uzman ancak hasta ve kendisi onay verdikten sonra paylaşılan takip kayıtlarına erişebilir.',
                ),
                if (widget.care.closed)
                  const Text(
                    'Takip kapalı kalır ve yeni klinik kayıt eklenemez.',
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _target,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Yeni uzman'),
                  items: targets
                      .map(
                        (target) => DropdownMenuItem(
                          value: target['id'] as String,
                          child: Text(
                            target['name'] as String,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _saving
                      ? null
                      : (id) => setState(() => _target = id),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _target != null && !_saving ? _send : null,
          child: Text(_saving ? 'Gönderiliyor…' : 'Devir isteği gönder'),
        ),
      ],
    ),
  );
}

class _TransferInbox extends StatefulWidget {
  const _TransferInbox();

  @override
  State<_TransferInbox> createState() => _TransferInboxState();
}

class _TransferInboxState extends State<_TransferInbox> {
  final _retry = RetryIdentity();
  late Future<dynamic> _inbox;
  bool _saving = false;
  String? _error;

  static const _states = {
    'pending_patient': 'Hasta onayı bekleniyor',
    'pending_expert': 'Yeni uzman onayı bekleniyor',
    'completed': 'Devir tamamlandı',
    'cancelled': 'Devir iptal edildi',
    'rejected': 'Devir reddedildi',
  };

  static const _labels = {
    'accept': 'Onayla',
    'reject': 'Reddet',
    'cancel': 'Devri iptal et',
  };

  @override
  void initState() {
    super.initState();
    _inbox = _load();
  }

  Future<dynamic> _load() =>
      context.read<Workspace>().api.request('GET', '/v1/care-transfers');

  Future<void> _respond(Json row, String action) async {
    final state = context.read<Workspace>();
    final isExpert = state.account?.isExpert ?? false;
    final closed = row['care_closed'] == true;
    final text = switch (action) {
      'accept' when isExpert =>
        'Onayınızdan sonra paylaşılan takip kayıtlarına erişebileceksiniz. Önceki uzmanın özel notları size açılmaz.',
      'accept' =>
        '${row['target_name']} devri de onaylarsa paylaşılan muayene, program, mesaj ve dosyalarınıza erişebilecek. Önceki uzman dosyaya erişemeyecek.',
      'reject' => 'İstek reddedilecek ve takip mevcut uzmanda kalacak.',
      _ => 'İstek iptal edilecek ve takip mevcut uzmanda kalacak.',
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_labels[action]!),
        content: Text(
          closed && action == 'accept'
              ? '$text Takip kapalı ve salt okunur kalacak.'
              : text,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_labels[action]!),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = <String, dynamic>{'decision': action};
    final success = await state.write(
      'POST',
      '/v1/care-transfers/${row['id']}/decision',
      body,
      key: _retry.key({'id': row['id'], ...body}),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = success ? null : state.error ?? 'Devir işlemi tamamlanamadı.';
      _inbox = _load();
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('Hasta devirleri'),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: FutureBuilder<dynamic>(
          future: _inbox,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) return Text(snapshot.error.toString());
            final items = records(snapshot.data);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (items.isEmpty) const Text('Henüz bir devir isteği yok.'),
                for (final row in items) ...[
                  const SizedBox(height: 12),
                  Text(
                    row['patient_name'] ?? row['clinic_name'],
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text('${row['source_name']} → ${row['target_name']}'),
                  if (row['care_closed'] == true) const Text('Kapalı takip'),
                  Text(
                    '${_states[row['status']] ?? 'Devir isteği'} · ${dayLabel(row['created_at'])}',
                  ),
                  Wrap(
                    children: [
                      for (final action in (row['actions'] as List).where(
                        _labels.containsKey,
                      ))
                        TextButton(
                          onPressed: _saving
                              ? null
                              : () => _respond(row, action as String),
                          child: Text(_labels[action]!),
                        ),
                    ],
                  ),
                  const Divider(),
                ],
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => setState(() => _inbox = _load()),
          child: const Text('Yenile'),
        ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Kapat'),
        ),
      ],
    ),
  );
}
