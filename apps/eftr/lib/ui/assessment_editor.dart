import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../domain/models.dart';
import '../state/workspace.dart';
import 'editors.dart';
import 'care_dialog_guard.dart';
import 'theme.dart';

class AssessmentEditor extends StatefulWidget {
  const AssessmentEditor({super.key, required this.care, this.previous});
  final Care care;
  final Json? previous;
  @override
  State<AssessmentEditor> createState() => _AssessmentEditorState();
}

class _AssessmentEditorState extends State<AssessmentEditor> {
  final form = GlobalKey<FormState>();
  final retry = RetryIdentity();
  final shared = TextEditingController(),
      private = TextEditingController(),
      diagnosis = TextEditingController(),
      reason = TextEditingController();
  final values = <String, TextEditingController>{},
      methods = <String, TextEditingController>{},
      devices = <String, TextEditingController>{};
  DateTime date = DateTime.now();
  bool saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    final previous = widget.previous;
    final previousReadings = {
      for (final reading in records(previous?['values']))
        reading['metric_id']: reading,
    };
    if (previous != null) {
      date = DateTime.parse(previous['occurred_at']).toLocal();
      shared.text = previous['shared_note'] ?? '';
      private.text = previous['private_note'] ?? '';
      diagnosis.text = previous['diagnosis'] ?? '';
    }
    for (final metric in widget.care.metrics) {
      final reading = previousReadings[metric['id']];
      values[metric['id']] = TextEditingController(
        text: reading?['value']?.toString(),
      );
      methods[metric['id']] = TextEditingController(text: reading?['method']);
      devices[metric['id']] = TextEditingController(text: reading?['device']);
    }
  }

  @override
  void dispose() {
    for (final c in [
      shared,
      private,
      diagnosis,
      reason,
      ...values.values,
      ...methods.values,
      ...devices.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    if (values.values.every((controller) => controller.text.trim().isEmpty)) {
      setState(
        () => error =
            'En az bir ölçüm girin. Boş alanlar sıfır olarak kaydedilmez.',
      );
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    final readings = <Json>[];
    for (final metric in widget.care.metrics) {
      final id = metric['id'] as String;
      if (methods[id]!.text.trim().isNotEmpty) {
        readings.add({
          'metric_id': id,
          'value': double.tryParse(
            values[id]!.text.trim().replaceAll(',', '.'),
          ),
          'method': methods[id]!.text.trim(),
          'device': devices[id]!.text.trim(),
        });
      }
    }
    final previous = widget.previous;
    final body = <String, dynamic>{
      'occurred_at': date.toUtc().toIso8601String(),
      'values': readings,
      'shared_note': shared.text.trim(),
      'private_note': private.text.trim(),
      'diagnosis': diagnosis.text.trim(),
      if (previous != null) ...{
        'expected_revision': previous['revision'] ?? 1,
        'reason': reason.text.trim(),
      },
    };
    final state = context.read<Workspace>();
    final ok = await state.write(
      previous == null ? 'POST' : 'PUT',
      previous == null
          ? '/v1/relationships/${widget.care.id}/assessments'
          : '/v1/assessments/${previous['id']}',
      body,
      key: retry.key(body),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        saving = false;
        error = state.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: widget.previous == null ? 'Muayene kaydı' : 'Muayeneyi düzelt',
    onSave: save,
    saving: saving,
    error: error,
    child: Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.care.patient,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final result = await showDatePicker(
                context: context,
                initialDate: date,
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
              );
              if (result != null && mounted) {
                setState(() {
                  date = DateTime(
                    result.year,
                    result.month,
                    result.day,
                    date.hour,
                    date.minute,
                  );
                });
              }
            },
            icon: const Icon(Icons.event_outlined),
            label: Text(dayLabel(dateOnly(date))),
          ),
          if (widget.previous != null) ...[
            const SizedBox(height: 16),
            TextFormField(
              controller: reason,
              maxLength: 1000,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Düzeltme nedeni',
                helperText:
                    'Önceki kayıt ve gerekçe, uzman geçmişinde saklanır.',
              ),
              validator: (value) => (value?.trim().length ?? 0) < 3
                  ? 'Düzeltmenin nedenini yazın.'
                  : null,
            ),
          ],
          const SizedBox(height: 22),
          for (final metric in widget.care.metrics) ...[
            Panel(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${metric['name']} · ${metric['unit']}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if ((metric['body_area'] as String).isNotEmpty)
                    Text(
                      '${metric['body_area']} · ${{'none': 'Taraf yok', 'left': 'Sol', 'right': 'Sağ', 'both': 'İki taraf'}[metric['side']]}',
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: values[metric['id']],
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Değer / ${metric['unit']}',
                      helperText: 'Ölçülmediyse boş bırakın.',
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) return null;
                      final n = double.tryParse(value.replaceAll(',', '.'));
                      if (n == null || !n.isFinite) {
                        return 'Geçerli bir sayı girin.';
                      }
                      if ((metric['minimum'] != null &&
                              n < metric['minimum']) ||
                          (metric['maximum'] != null &&
                              n > metric['maximum'])) {
                        return 'Tanımlanan ölçüm aralığı dışında.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: methods[metric['id']],
                    maxLength: 150,
                    decoration: const InputDecoration(
                      labelText: 'Ölçüm yöntemi',
                      hintText: 'Örn. gonyometre veya hasta bildirimi',
                    ),
                    validator: (value) =>
                        values[metric['id']]!.text.trim().isNotEmpty &&
                            (value?.trim().isEmpty ?? true)
                        ? 'Ölçüm yöntemini belirtin.'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: devices[metric['id']],
                    maxLength: 150,
                    decoration: const InputDecoration(
                      labelText: 'Cihaz / isteğe bağlı',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          TextFormField(
            controller: diagnosis,
            maxLines: 2,
            maxLength: 2000,
            decoration: const InputDecoration(
              labelText: 'Bu takibe ait tanı / isteğe bağlı',
              helperText: 'Bu alan ilgili hastaya görünür.',
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: shared,
            maxLines: 3,
            maxLength: 8000,
            decoration: const InputDecoration(
              labelText: 'Hastayla paylaşılan muayene notu',
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: private,
            maxLines: 3,
            maxLength: 8000,
            decoration: const InputDecoration(
              labelText: 'Özel uzman notu',
              helperText: 'Hasta ekranına gönderilmez.',
            ),
          ),
        ],
      ),
    ),
  );
}

class AssessmentContents extends StatelessWidget {
  const AssessmentContents({
    super.key,
    required this.record,
    required this.metrics,
    required this.showPrivate,
  });

  final Json record;
  final List<Json> metrics;
  final bool showPrivate;

  @override
  Widget build(BuildContext context) {
    final privateNote = record['private_note'] as String? ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final reading in records(record['values']))
          _reading(
            reading,
            metrics.where((m) => m['id'] == reading['metric_id']).firstOrNull,
          ),
        if ((record['diagnosis'] as String).isNotEmpty) ...[
          const Divider(),
          Text('Tanı: ${record['diagnosis']}'),
        ],
        if ((record['shared_note'] as String).isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(record['shared_note'] as String),
        ],
        if (showPrivate && privateNote.isNotEmpty) ...[
          const Divider(),
          const Text('Özel uzman notu', style: TextStyle(color: muted)),
          const SizedBox(height: 6),
          Text(privateNote),
        ],
      ],
    );
  }

  Widget _reading(Json reading, Json? definition) {
    final value = reading['value'] as num?;
    final unit = value == null ? '' : ' ${definition?['unit'] ?? ''}';
    final device = reading['device'] as String? ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${definition?['name'] ?? 'Ölçüm'}: ${numberLabel(value)}$unit',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          Text(
            '${reading['method']}${device.isEmpty ? '' : ' · $device'}',
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

Future<void> showAssessmentCorrections(
  BuildContext context,
  Care care,
  Json visit,
) {
  final corrections = context.read<Workspace>().api.request(
    'GET',
    '/v1/assessments/${visit['id']}/corrections',
  );
  return showDialog<void>(
    context: context,
    builder: (context) => CareDialogGuard(
      careId: care.id,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Düzeltme geçmişi'),
        content: SizedBox(
          width: 560,
          child: FutureBuilder<dynamic>(
            future: corrections,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(snapshot.error.toString());
              }
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              final entries = records(snapshot.data);
              if (entries.isEmpty) return const Text('Henüz düzeltme yok.');
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final entry in entries)
                    ExpansionTile(
                      title: Text(
                        'Sürüm ${entry['revision']} · ${entry['expert_name']}',
                      ),
                      subtitle: Text(
                        '${dayLabel(entry['corrected_at'])} · '
                        '${DateFormat.Hm().format(DateTime.parse(entry['corrected_at']).toLocal())}',
                      ),
                      childrenPadding: const EdgeInsets.all(12),
                      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Düzeltme nedeni: ${entry['reason']}'),
                        const SizedBox(height: 8),
                        Text(
                          'Önceki muayene · ${dayLabel(entry['previous']['occurred_at'])}',
                        ),
                        const SizedBox(height: 8),
                        AssessmentContents(
                          record: Map<String, dynamic>.from(entry['previous']),
                          metrics: care.metrics,
                          showPrivate: true,
                        ),
                      ],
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

class MetricEditor extends StatefulWidget {
  const MetricEditor({super.key, required this.care});
  final Care care;
  @override
  State<MetricEditor> createState() => _MetricEditorState();
}

class _MetricEditorState extends State<MetricEditor> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      unit = TextEditingController(),
      area = TextEditingController(),
      minimum = TextEditingController(),
      maximum = TextEditingController();
  String side = 'none';
  bool saving = false;
  String? error;
  @override
  void dispose() {
    for (final c in [name, unit, area, minimum, maximum]) {
      c.dispose();
    }
    super.dispose();
  }

  String? numeric(String? value) => value == null || value.trim().isEmpty
      ? null
      : double.tryParse(value.replaceAll(',', '.'))?.isFinite != true
      ? 'Geçerli sayı girin.'
      : null;
  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    final min = double.tryParse(minimum.text.replaceAll(',', '.')),
        max = double.tryParse(maximum.text.replaceAll(',', '.'));
    if (min != null && max != null && min >= max) {
      setState(() => error = 'Alt sınır üst sınırdan küçük olmalıdır.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    final state = context.read<Workspace>();
    final ok = await state
        .write('POST', '/v1/relationships/${widget.care.id}/metrics', {
          'name': name.text.trim(),
          'unit': unit.text.trim(),
          'body_area': area.text.trim(),
          'side': side,
          'minimum': min,
          'maximum': max,
        });
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        saving = false;
        error = state.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'Yeni ölçüt tanımla',
    onSave: save,
    saving: saving,
    error: error,
    child: Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Ölçüt bu kliniğin takiplerinde kullanılabilir. Aynı kavram için yöntem ve birimi tutarlı kullanın.',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: name,
            maxLength: 150,
            decoration: const InputDecoration(labelText: 'Ölçüt adı'),
            validator: (v) =>
                (v?.trim().length ?? 0) < 2 ? 'Ölçüt adını girin.' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: unit,
            maxLength: 25,
            decoration: const InputDecoration(
              labelText: 'Birim',
              hintText: 'kg, %, °, /10',
            ),
            validator: (v) =>
                v?.trim().isEmpty != false ? 'Birim gerekli.' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: area,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Vücut bölgesi / isteğe bağlı',
            ),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: side,
            decoration: const InputDecoration(labelText: 'Taraf'),
            items: const [
              DropdownMenuItem(value: 'none', child: Text('Taraf yok')),
              DropdownMenuItem(value: 'left', child: Text('Sol')),
              DropdownMenuItem(value: 'right', child: Text('Sağ')),
              DropdownMenuItem(value: 'both', child: Text('İki taraf')),
            ],
            onChanged: (value) => setState(() => side = value!),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: minimum,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            decoration: const InputDecoration(
              labelText: 'İzin verilen en küçük değer / isteğe bağlı',
            ),
            validator: numeric,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: maximum,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            decoration: const InputDecoration(
              labelText: 'İzin verilen en büyük değer / isteğe bağlı',
            ),
            validator: numeric,
          ),
          const SizedBox(height: 16),
          const Text(
            'Bunlar kayıt doğrulama sınırlarıdır. Sağlıklı aralık veya otomatik klinik yorum oluşturmaz.',
            style: TextStyle(color: muted),
          ),
        ],
      ),
    ),
  );
}
