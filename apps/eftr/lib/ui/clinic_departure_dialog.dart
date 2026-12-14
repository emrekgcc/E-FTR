import 'package:flutter/material.dart';

Future<String?> requestClinicDeparture(
  BuildContext context, {
  required String expertName,
  required bool leaving,
}) {
  final form = GlobalKey<FormState>();
  String reason = '';
  final title = leaving ? 'Klinikten ayrıl' : 'Ekip üyeliğini kaldır';
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      scrollable: true,
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              leaving
                  ? 'Bu kliniğin çalışma alanına erişiminiz kapanacak.'
                  : '$expertName bu kliniğin çalışma alanına erişemeyecek.',
            ),
            const SizedBox(height: 8),
            const Text(
              'Uzmanın devredilmemiş takibi veya bekleyen hasta isteği varsa işlem yapılamaz.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              autofocus: true,
              decoration: const InputDecoration(labelText: 'İşlem gerekçesi'),
              maxLines: 3,
              maxLength: 1000,
              validator: (value) => (value?.trim().length ?? 0) < 3
                  ? 'İşlemin gerekçesini yazın.'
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
          child: Text(title),
        ),
      ],
    ),
  );
}
