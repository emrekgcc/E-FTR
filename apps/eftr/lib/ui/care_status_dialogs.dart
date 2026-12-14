import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../domain/models.dart';
import '../state/workspace.dart';
import 'care_dialog_guard.dart';
import 'theme.dart';

Future<String?> requestCareStatusReason(BuildContext context, bool closing) {
  final form = GlobalKey<FormState>();
  String reason = '';
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(closing ? 'Takibi kapat' : 'Takibi yeniden aç'),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              closing
                  ? 'Hasta ve ilgili uzman geçmişi görmeye devam eder. Yeni mesaj, program, muayene ve geri bildirim eklenemez.'
                  : 'Hasta ve uzman yeniden kayıt ekleyebilir. Eski programların tarihleri korunur.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              autofocus: true,
              maxLines: 3,
              maxLength: 1000,
              decoration: const InputDecoration(labelText: 'İşlemin nedeni'),
              validator: (value) => (value?.trim().length ?? 0) < 3
                  ? 'İşlem nedenini yazın.'
                  : null,
              onSaved: (value) => reason = value!.trim(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            form.currentState!.save();
            Navigator.pop(context, reason);
          },
          child: Text(closing ? 'Takibi kapat' : 'Yeniden aç'),
        ),
      ],
    ),
  );
}

Future<void> showCareStatusHistory(BuildContext context, Care care) {
  final history = context.read<Workspace>().api.request(
    'GET',
    '/v1/relationships/${care.id}/status-history',
  );
  return showDialog<void>(
    context: context,
    builder: (context) => CareDialogGuard(
      careId: care.id,
      child: AlertDialog(
        title: const Text('Takip durumu geçmişi'),
        scrollable: true,
        content: SizedBox(
          width: 440,
          child: FutureBuilder<dynamic>(
            future: history,
            builder: (context, snapshot) {
              if (snapshot.hasError) return Text(snapshot.error.toString());
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final event in records(snapshot.data))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        event['status'] == 'closed'
                            ? 'Takip kapatıldı'
                            : 'Takip yeniden açıldı',
                      ),
                      subtitle: Text(
                        '${dayLabel(event['changed_at'])} · ${event['expert_name']}'
                        '${event['reason'] == null ? '' : "\n${event['reason']}"}',
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Kapat'),
          ),
        ],
      ),
    ),
  );
}
