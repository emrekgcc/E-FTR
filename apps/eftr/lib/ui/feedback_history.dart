import 'package:flutter/material.dart';
import '../domain/models.dart';
import 'measurement_chart.dart';
import 'theme.dart';

Json? historicalItem(Care care, Json completion) {
  final program = care.programs
      .where((p) => p.id == completion['program_id'])
      .firstOrNull;
  if (program == null) return null;
  final snapshot = records(program.data['history'])
      .where((entry) => entry['revision'] == completion['program_revision'])
      .firstOrNull;
  return records(
    snapshot?['items'] ?? program.data['items'],
  ).where((item) => item['id'] == completion['item_id']).firstOrNull;
}

class FeedbackHistory extends StatefulWidget {
  const FeedbackHistory({super.key, required this.care});
  final Care care;
  @override
  State<FeedbackHistory> createState() => _FeedbackHistoryState();
}

class _FeedbackHistoryState extends State<FeedbackHistory> {
  String? selection;
  String group(Json entry) =>
      '${entry['program_id']}/${entry['item_id']}/${entry['body_area']}';
  @override
  Widget build(BuildContext context) {
    final care = widget.care;
    final groups = <String, Json>{};
    for (final entry in care.completions) {
      groups[group(entry)] = entry;
    }
    if (groups.isEmpty) return const SizedBox.shrink();
    final key = groups.containsKey(selection) ? selection! : groups.keys.first;
    final entries =
        care.completions.where((entry) => group(entry) == key).toList()..sort(
          (a, b) => (a['scheduled_on'] as String).compareTo(b['scheduled_on']),
        );
    final last = DateTime.parse(entries.last['scheduled_on']);
    final first = DateTime.parse(entries.first['scheduled_on']);
    final start = first.isBefore(last.subtract(const Duration(days: 29)))
        ? last.subtract(const Duration(days: 29))
        : first;
    final points = <MeasurementPoint>[];
    for (
      DateTime day = start;
      !day.isAfter(last);
      day = day.add(const Duration(days: 1))
    ) {
      final record = entries
          .where((entry) => entry['scheduled_on'] == dateOnly(day))
          .firstOrNull;
      points.add(
        MeasurementPoint(
          day,
          (record?['pain'] as num?)?.toDouble(),
          'Hasta bildirimi',
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle(
              'Uygulama sonrası ağrı',
              subtitle:
                  'Her görev ve bölge ayrı izlenir. Değerler hastanın kendi bildirimidir.',
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              key: ValueKey(key),
              initialValue: key,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Görev ve bölge'),
              items: groups.entries
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(
                        '${historicalItem(care, entry.value)?['name'] ?? 'Geçmiş görev'} · ${(entry.value['body_area'] as String).isEmpty ? 'Bölge belirtilmedi' : entry.value['body_area']}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => selection = value),
            ),
            const SizedBox(height: 16),
            MeasurementChart(
              points: points,
              unit: '/10',
              minimum: 0,
              maximum: 10,
            ),
            const Text(
              'Son kayıtla biten en fazla 30 gün gösterilir. Geri bildirim veya ağrı değeri olmayan günler boş bırakılır; 0 ağrısız bildirimdir.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
