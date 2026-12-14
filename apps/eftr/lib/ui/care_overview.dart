import 'package:flutter/material.dart';
import '../domain/models.dart';
import 'feedback_history.dart';
import 'measurement_chart.dart';
import 'nutrition_forms.dart';
import 'theme.dart';

class CareOverview extends StatelessWidget {
  const CareOverview({
    super.key,
    required this.care,
    required this.isExpert,
    required this.onPrograms,
    required this.onMetric,
    required this.onMessages,
  });
  final Care care;
  final bool isExpert;
  final VoidCallback onPrograms, onMessages;
  final void Function(String? id, String? method) onMetric;

  @override
  Widget build(BuildContext context) {
    final visits = care.assessments.reversed.toList();
    final latest = visits.firstOrNull;
    final programs = care.programs
        .where((program) => program.data['active'] == true)
        .toList();
    final feedback = care.completions.reversed.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (care.metrics.isNotEmpty) ...[
          SectionTitle(
            'Ölçümler',
            action: TextButton(
              onPressed: () => onMetric(null, null),
              child: const Text('Tüm ölçümler'),
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, size) {
              final columns = size.maxWidth >= 900
                  ? 4
                  : size.maxWidth >= 720
                  ? 3
                  : size.maxWidth >= 500
                  ? 2
                  : 1;
              final count = care.metrics.length.clamp(1, columns);
              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: care.metrics
                    .map(
                      (metric) => SizedBox(
                        width: (size.maxWidth - 14 * (count - 1)) / count,
                        child: _MetricCard(
                          care: care,
                          metric: metric,
                          onOpen: onMetric,
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
          const SizedBox(height: 26),
        ],
        LayoutBuilder(
          builder: (context, size) {
            final wide = size.maxWidth >= 720;
            final sections = [
              _visit(context, latest),
              care.specialty == 'nutrition' && care.nutritionPlans.isNotEmpty
                  ? _mealPlan(context)
                  : _programs(context, programs),
            ];
            return Wrap(
              spacing: 18,
              runSpacing: 18,
              children: sections
                  .map(
                    (child) => SizedBox(
                      width: wide ? (size.maxWidth - 18) / 2 : size.maxWidth,
                      child: child,
                    ),
                  )
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 26),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle(
                'Muayene geçmişi',
                action: TextButton(
                  onPressed: () => onMetric(null, null),
                  child: const Text('Kayıtları aç'),
                ),
              ),
              if (visits.isEmpty) const EmptyState('Muayene kaydı yok', ''),
              ...visits
                  .take(3)
                  .map(
                    (visit) => Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            margin: const EdgeInsets.only(top: 5),
                            decoration: const BoxDecoration(
                              color: accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  dayLabel(visit['occurred_at']),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                if ((visit['shared_note'] as String? ?? '')
                                    .isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  Text(
                                    visit['shared_note'],
                                    style: const TextStyle(color: muted),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: records(visit['values']).map((
                                    reading,
                                  ) {
                                    final metric = care.metrics
                                        .where(
                                          (entry) =>
                                              entry['id'] ==
                                              reading['metric_id'],
                                        )
                                        .firstOrNull;
                                    return StatusTag(
                                      '${metric?['name'] ?? 'Ölçüm'}  ${numberLabel(reading['value'])}${reading['value'] == null ? '' : ' ${metric?['unit'] ?? ''}'}',
                                    );
                                  }).toList(),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle(
                'Son geri bildirimler',
                action: TextButton(
                  onPressed: onPrograms,
                  child: const Text('Programları aç'),
                ),
              ),
              if (feedback.isEmpty) const EmptyState('Geri bildirim yok', ''),
              ...feedback.map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        entry['state'] == 'completed'
                            ? Icons.check_circle_outline
                            : entry['state'] == 'partial'
                            ? Icons.timelapse
                            : Icons.remove_circle_outline,
                        size: 18,
                        color: entry['state'] == 'completed' ? accent : muted,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              historicalItem(care, entry)?['name'] ?? 'Görev',
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              '${dayLabel(entry['scheduled_on'])} · ${{'completed': 'Tamamlandı', 'partial': 'Kısmen yapıldı', 'unable': 'Yapılamadı'}[entry['state']]}${entry['pain'] == null ? '' : ' · Ağrı ${entry['pain']}/10'}',
                              style: const TextStyle(
                                color: muted,
                                fontSize: 11,
                              ),
                            ),
                            if ((entry['note'] as String? ?? '').isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  entry['note'],
                                  style: const TextStyle(color: muted),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (care.messages.isNotEmpty) ...[
          const SizedBox(height: 18),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionTitle(
                  'Son mesaj',
                  action: TextButton(
                    onPressed: onMessages,
                    child: const Text('Görüşmeyi aç'),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  care.messages.last['body'],
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Text(
                  dayLabel(care.messages.last['created_at']),
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _visit(BuildContext context, Json? visit) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Son muayene'),
        const SizedBox(height: 16),
        if (visit == null)
          const Text('Muayene kaydı yok', style: TextStyle(color: muted))
        else ...[
          Text(
            dayLabel(visit['occurred_at']),
            style: const TextStyle(color: muted, fontSize: 12),
          ),
          if ((visit['diagnosis'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              visit['diagnosis'],
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
          if ((visit['shared_note'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(visit['shared_note']),
          ],
          if (isExpert &&
              (visit['private_note'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: canvas,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.lock_outline, size: 13, color: muted),
                      SizedBox(width: 6),
                      Text(
                        'Özel uzman notu',
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(visit['private_note']),
                ],
              ),
            ),
          ],
        ],
      ],
    ),
  );

  Widget _mealPlan(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final plan =
        care.nutritionPlans.where((plan) {
          final start = DateTime.parse(plan['week_start']);
          return !today.isBefore(start) && today.difference(start).inDays < 7;
        }).firstOrNull ??
        care.nutritionPlans.first;
    final index = today
        .difference(DateTime.parse(plan['week_start']))
        .inDays
        .clamp(0, 6);
    final summary = records(
      plan['summary']['days'],
    ).where((entry) => entry['day'] == index).firstOrNull;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            'Öğün planı',
            action: TextButton(onPressed: onPrograms, child: const Text('Aç')),
          ),
          const SizedBox(height: 16),
          Text(
            plan['title'],
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            '${dayLabel(plan['week_start'])} haftası · Sürüm ${plan['revision']}',
            style: const TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 18),
          if (summary != null)
            NutrientStrip(
              Map<String, dynamic>.from(summary['totals']),
              compact: true,
            ),
          const SizedBox(height: 14),
          Text(
            '${plan['summary']['complete_days']}/7 gün planlandı',
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _programs(BuildContext context, List<Program> programs) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          care.closed
              ? 'Program geçmişi'
              : isExpert
              ? 'Programlar'
              : 'Bugünün programı',
          action: TextButton(onPressed: onPrograms, child: const Text('Aç')),
        ),
        const SizedBox(height: 16),
        if (programs.isEmpty)
          const Text('Program atanmadı', style: TextStyle(color: muted)),
        ...programs.map(
          (program) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                program.title,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '${program.items.length} görev · Sürüm ${program.revision}',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              ...program.items.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.circle_outlined, size: 14, color: muted),
                      const SizedBox(width: 9),
                      Expanded(child: Text(item['name'])),
                    ],
                  ),
                ),
              ),
              if (!isExpert &&
                  care.approved &&
                  !program.scheduled(DateTime.now()))
                const Text(
                  'Bugün planlanmamış',
                  style: TextStyle(color: muted, fontSize: 11),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.care,
    required this.metric,
    required this.onOpen,
  });
  final Care care;
  final Json metric;
  final void Function(String? id, String? method) onOpen;
  @override
  Widget build(BuildContext context) {
    final readings = care.assessments
        .expand((visit) => records(visit['values']))
        .where((entry) => entry['metric_id'] == metric['id'])
        .toList();
    final method = readings.lastOrNull?['method'] as String?;
    final points = method == null
        ? <MeasurementPoint>[]
        : measurementSeries(care, metric['id'], method);
    final latest = points.lastOrNull;
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            metric['name'],
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: latest?.value == null
                      ? '—'
                      : numberLabel(latest!.value),
                  style: const TextStyle(
                    fontSize: 29,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -1,
                  ),
                ),
                TextSpan(
                  text: ' ${metric['unit']}',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            latest == null
                ? 'Ölçüm yok'
                : '${dayLabel(latest.date.toIso8601String())} · ${latest.value == null ? 'Ölçülmedi' : method}',
            style: const TextStyle(color: muted, fontSize: 10),
          ),
          const SizedBox(height: 12),
          if (points.isNotEmpty)
            MeasurementChart(
              points: points,
              unit: metric['unit'],
              height: 130,
              minimum: metric['unit'] == '/10'
                  ? (metric['minimum'] as num?)?.toDouble()
                  : null,
              maximum: metric['unit'] == '/10'
                  ? (metric['maximum'] as num?)?.toDouble()
                  : null,
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => onOpen(metric['id'], method),
              child: const Text('Grafiği aç'),
            ),
          ),
        ],
      ),
    );
  }
}
