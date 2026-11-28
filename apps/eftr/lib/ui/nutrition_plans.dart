import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../domain/models.dart';
import '../domain/nutrition.dart';
import '../state/workspace.dart';
import 'nutrition_editor.dart';
import 'nutrition_forms.dart';
import 'theme.dart';
import 'web_link.dart';

class NutritionPlans extends StatelessWidget {
  const NutritionPlans({super.key, required this.care, required this.isExpert});
  final Care care;
  final bool isExpert;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(
        'Öğün planları',
        action: isExpert
            ? FilledButton.icon(
                onPressed: () => openNutritionEditor(context, care),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Öğün planı hazırla'),
              )
            : null,
      ),
      const SizedBox(height: 16),
      if (care.nutritionPlans.isEmpty)
        const Text('Öğün planı atanmadı', style: TextStyle(color: muted)),
      for (final plan in care.nutritionPlans)
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: NutritionPlanCard(
            key: ValueKey(plan['id']),
            plan: plan,
            onEdit: isExpert
                ? () => openNutritionEditor(context, care, plan: plan)
                : null,
          ),
        ),
      const SizedBox(height: 28),
    ],
  );
}

class NutritionPlanCard extends StatefulWidget {
  const NutritionPlanCard({
    super.key,
    required this.plan,
    this.onEdit,
    this.history = true,
  });
  final Json plan;
  final VoidCallback? onEdit;
  final bool history;
  @override
  State<NutritionPlanCard> createState() => _NutritionPlanCardState();
}

class _NutritionPlanCardState extends State<NutritionPlanCard> {
  late int selectedDay;
  @override
  void initState() {
    super.initState();
    selectedDay = DateUtils.dateOnly(
      DateTime.now(),
    ).difference(DateTime.parse(widget.plan['week_start'])).inDays.clamp(0, 6);
  }

  Future<void> history() async {
    final api = context.read<Workspace>().api;
    final request = api.request(
      'GET',
      '/v1/nutrition-plans/${widget.plan['id']}/history',
    );
    await showDialog(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: SizedBox(
          width: 900,
          height: 780,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Öğün planı sürümleri',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: FutureBuilder(
                  future: request,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(snapshot.error.toString()),
                        ),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return ListView(
                      padding: const EdgeInsets.all(16),
                      children: records(snapshot.data)
                          .map(
                            (version) => Padding(
                              padding: const EdgeInsets.only(bottom: 18),
                              child: NutritionPlanCard(
                                plan: version,
                                history: false,
                              ),
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final start = DateTime.parse(plan['week_start']);
    final day = records(
      plan['days'],
    ).where((day) => day['day'] == selectedDay).firstOrNull;
    final entries = records(day?['entries']);
    final summary = Map<String, dynamic>.from(plan['summary']);
    final deficit = summary['weekly_deficit_kcal'] as num?;
    final energy = plan['energy'] as Map?;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            plan['title'],
            subtitle:
                '${dayLabel(plan['week_start'])} — ${dayLabel(dateOnly(start.add(const Duration(days: 6))))} · Sürüm ${plan['revision']}',
            action: widget.onEdit == null
                ? null
                : TextButton.icon(
                    onPressed: widget.onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Düzenle'),
                  ),
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (int index = 0; index < 7; index++)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      selected: selectedDay == index,
                      onSelected: (_) => setState(() => selectedDay = index),
                      label: Text(
                        '${weekdayLabels[index]} ${start.add(Duration(days: index)).day}',
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          for (final meal in mealLabels.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Text(
                meal.value,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ),
            if (!entries.any((entry) => entry['meal'] == meal.key))
              const Text(
                'Planlanmadı',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            for (final entry in entries.where(
              (entry) => entry['meal'] == meal.key,
            ))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(entry['food']['name']),
                          if ((entry['note'] as String? ?? '').isNotEmpty)
                            Text(
                              entry['note'],
                              style: const TextStyle(
                                color: muted,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${numberLabel(entry['grams'])} g',
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    IconButton(
                      tooltip: 'Besin ve tarif bilgisi',
                      onPressed: () => foodDetails(
                        context,
                        Map<String, dynamic>.from(entry['food']),
                      ),
                      icon: const Icon(Icons.info_outline, size: 16),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
          ],
          const Divider(height: 32),
          const Text(
            'Gün toplamı',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          NutrientStrip(foodTotals(entries)),
          const Divider(height: 32),
          if (energy != null)
            Text(
              'Kilo koruma enerjisi: ${numberLabel(energy['maintenance_kcal'])} kcal / gün',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          const SizedBox(height: 7),
          Text(
            deficit == null
                ? 'Haftalık fark hesaplanmadı · ${summary['complete_days']}/7 gün planlandı${energy == null ? ' · Enerji hesabı yok' : ''}'
                : 'Tahmini haftalık ${deficit >= 0 ? 'açık' : 'fazla'}: ${numberLabel(deficit.abs())} kcal',
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          if (deficit != null)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Planlanan öğünlere göre tahmin; gerçekleşen tüketim veya kesin kilo kaybı değildir.',
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ),
          if (energy != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                energy['source'] ?? '',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
            ),
          if ((energy?['note'] as String? ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(energy!['note']),
            ),
          if ((energy?['source_url'] as String? ?? '').isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: WebLink(energy!['source_url'], 'Hesaplama kaynağı'),
            ),
          if (widget.history && (plan['revision'] as int) > 1)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: history,
                icon: const Icon(Icons.history, size: 16),
                label: const Text('Önceki sürümler'),
              ),
            ),
        ],
      ),
    );
  }
}
