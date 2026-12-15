import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../domain/models.dart';
import '../state/workspace.dart';

Future<void> showAccountSessions(BuildContext context) {
  final state = context.read<Workspace>();
  return showDialog<void>(
    context: context,
    builder: (_) => _AccountSessionsDialog(state: state),
  );
}

class _AccountSessionsDialog extends StatefulWidget {
  const _AccountSessionsDialog({required this.state});
  final Workspace state;

  @override
  State<_AccountSessionsDialog> createState() => _AccountSessionsDialogState();
}

class _AccountSessionsDialogState extends State<_AccountSessionsDialog> {
  static const platforms = {
    'android': 'Android',
    'ios': 'iOS',
    'windows': 'Windows',
    'macos': 'macOS',
    'linux': 'Linux',
    'web': 'Tarayıcı',
  };
  List<Json> sessions = [];
  bool busy = true;
  String? error;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh({String? revoke}) async {
    setState(() {
      busy = true;
      error = null;
    });
    final api = widget.state.api;
    try {
      if (revoke != null) {
        await api.request('DELETE', '/v1/auth/sessions/$revoke');
      }
      final result = await api.request('GET', '/v1/auth/sessions');
      if (mounted) setState(() => sessions = records(result));
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String timeLabel(BuildContext context, Object? value) {
    final parsed = value is String ? DateTime.tryParse(value)?.toLocal() : null;
    if (parsed == null) return '';
    final locale = MaterialLocalizations.of(context);
    final time = locale.formatTimeOfDay(TimeOfDay.fromDateTime(parsed));
    return '${locale.formatMediumDate(parsed)} · $time';
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Açık oturumlar'),
    scrollable: true,
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null) ...[
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(
              onPressed: busy ? null : () => refresh(),
              child: const Text('Yenile'),
            ),
          ],
          for (final session in sessions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                platforms[session['platform']] ?? 'Cihaz bilgisi yok',
              ),
              subtitle: Text(
                [
                  if (session['current'] == true) 'Bu oturum',
                  if (session['created_at'] != null)
                    'Açılış ${timeLabel(context, session['created_at'])}',
                  'Bitiş ${timeLabel(context, session['expires_at'])}',
                ].join('\n'),
              ),
              trailing: session['current'] == true
                  ? null
                  : IconButton(
                      tooltip: 'Bu oturumu kapat',
                      onPressed: busy
                          ? null
                          : () => refresh(revoke: session['id'] as String),
                      icon: const Icon(Icons.logout),
                    ),
            ),
          if (!busy && error == null && sessions.isEmpty)
            const Text('Açık oturum yok.'),
        ],
      ),
    ),
    actions: [
      if (sessions.any((session) => session['current'] != true))
        TextButton(
          onPressed: busy ? null : () => refresh(revoke: 'others'),
          child: const Text('Diğer tüm oturumları kapat'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Kapat'),
      ),
    ],
  );
}
