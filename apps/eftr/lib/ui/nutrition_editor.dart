import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../domain/models.dart';
import '../domain/nutrition.dart';
import '../state/workspace.dart';
import 'editors.dart';
import 'nutrition_forms.dart';
import 'theme.dart';
import 'care_dialog_guard.dart';

class MealDrag {
  const MealDrag(this.food, [this.entry]);
  final Json food;
  final MealDraft? entry;
}

Future<void> openNutritionEditor(
  BuildContext context,
  Care care, {
  Json? plan,
}) => nutritionDialog<void>(
  context,
  CareDialogGuard(
    careId: care.id,
    child: NutritionEditor(care: care, plan: plan),
  ),
  width: 1220,
);

class NutritionEditor extends StatefulWidget {
  const NutritionEditor({super.key, required this.care, this.plan});
  final Care care;
  final Json? plan;
  @override
  State<NutritionEditor> createState() => _NutritionEditorState();
}

class _NutritionEditorState extends State<NutritionEditor> {
  final title = TextEditingController(text: 'Haftalık beslenme planı');
  final search = TextEditingController();
  final searchFocus = FocusNode();
  final retry = RetryIdentity(), templateRetry = RetryIdentity();
  List<List<MealDraft>> days = List.generate(7, (_) => []);
  List<bool> complete = List.filled(7, false);
  List<Json> foods = [], templates = [];
  List<String> categories = [];
  Json? energy;
  int selectedDay = DateTime.now().weekday - 1;
  String selectedMeal = 'breakfast', category = '';
  late DateTime weekStart;
  bool loading = true, saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final now = DateUtils.dateOnly(DateTime.now());
    weekStart = now.subtract(Duration(days: now.weekday - 1));
    if (widget.plan case final Json plan) {
      title.text = plan['title'];
      weekStart = DateTime.parse(plan['week_start']);
      energy = plan['energy'] == null
          ? null
          : Map<String, dynamic>.from(plan['energy']);
      _loadDays(records(plan['days']), preserveComplete: true);
    }
    loadLibrary();
  }

  void _loadDays(List<Json> source, {bool preserveComplete = false}) {
    days = List.generate(7, (_) => []);
    complete = List.filled(7, false);
    for (final day in source) {
      final index = day['day'] as int;
      days[index] = records(day['entries']).map(MealDraft.fromJson).toList();
      complete[index] = preserveComplete && day['complete'] == true;
    }
  }

  @override
  void dispose() {
    title.dispose();
    search.dispose();
    searchFocus.dispose();
    super.dispose();
  }

  Future<void> loadLibrary() async {
    setState(() {
      loading = true;
      error = null;
    });
    final api = context.read<Workspace>().api;
    try {
      final values = await Future.wait([
        api.request(
          'GET',
          '/v1/foods?clinic_id=${widget.care.clinicId}&limit=1000',
        ),
        api.request(
          'GET',
          '/v1/clinics/${widget.care.clinicId}/meal-templates',
        ),
      ]);
      if (!mounted) return;
      setState(() {
        foods = records(values[0]['items']);
        categories = (values[0]['categories'] as List).cast<String>();
        templates = records(values[1]);
        loading = false;
      });
    } catch (exception) {
      if (mounted) {
        setState(() {
          error = exception.toString();
          loading = false;
        });
      }
    }
  }

  List<Json> get payloadDays => [
    for (int index = 0; index < 7; index++)
      {
        'day': index,
        'complete': complete[index],
        'entries': days[index].map((entry) => entry.input).toList(),
      },
  ];
  bool get validAmounts => days
      .expand((day) => day)
      .every(
        (entry) =>
            entry.grams > 0 && entry.grams <= 5000 && entry.grams.isFinite,
      );

  Future<void> save() async {
    if (title.text.trim().length < 2 ||
        !validAmounts ||
        !days.any((day) => day.isNotEmpty)) {
      setState(
        () =>
            error = 'Plan adını, besinleri ve gram miktarlarını kontrol edin.',
      );
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    final body = <String, dynamic>{
      'title': title.text.trim(),
      'week_start': dateOnly(weekStart),
      'days': payloadDays,
      'energy': energyInput(energy),
      'expected_revision': widget.plan?['revision'] ?? 0,
    };
    final state = context.read<Workspace>();
    final ok = await state.write(
      widget.plan == null ? 'POST' : 'PUT',
      widget.plan == null
          ? '/v1/relationships/${widget.care.id}/nutrition-plans'
          : '/v1/nutrition-plans/${widget.plan!['id']}',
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

  void addFood(Json food, String meal, [MealDraft? existing]) {
    setState(() {
      if (existing != null) {
        for (int index = 0; index < days.length; index++) {
          if (days[index].remove(existing)) complete[index] = false;
        }
        existing.meal = meal;
        days[selectedDay].add(existing);
      } else {
        days[selectedDay].add(MealDraft(food: food, meal: meal));
      }
      complete[selectedDay] = false;
      selectedMeal = meal;
    });
  }

  Future<void> customFood() async {
    final food = await nutritionDialog<Json>(
      context,
      FoodEditor(clinicId: widget.care.clinicId),
    );
    if (!mounted || food == null) return;
    setState(() {
      foods.insert(0, food);
      if (!categories.contains(food['category'])) {
        categories.add(food['category']);
      }
      search.clear();
      category = '';
    });
  }

  Future<void> editEnergy() async {
    final result = await nutritionDialog<Json>(
      context,
      EnergyEditor(care: widget.care, initial: energy),
    );
    if (mounted && result != null) setState(() => energy = result);
  }

  Future<void> chooseWeek() async {
    if (widget.plan != null) return;
    final date = await showDatePicker(
      context: context,
      initialDate: weekStart,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (date != null) {
      setState(
        () => weekStart = date.subtract(Duration(days: date.weekday - 1)),
      );
    }
  }

  Future<void> copyDay() async {
    if (days[selectedDay].isEmpty) return;
    final targets = <int>{
      for (int index = 0; index < 7; index++)
        if (index != selectedDay) index,
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Günü kopyala'),
          content: SizedBox(
            width: 330,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Seçilen günlerin mevcut öğünleri değişir. Kopyalar yeniden kontrol edilmek üzere açılır.',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (int index = 0; index < 7; index++)
                      if (index != selectedDay)
                        FilterChip(
                          label: Text(weekdayLabels[index]),
                          selected: targets.contains(index),
                          onSelected: (value) => update(
                            () => value
                                ? targets.add(index)
                                : targets.remove(index),
                          ),
                        ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: targets.isEmpty
                  ? null
                  : () => Navigator.pop(context, true),
              child: const Text('Kopyala'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      for (final target in targets) {
        days[target] = days[selectedDay].map((entry) => entry.copy()).toList();
        complete[target] = false;
      }
    });
  }

  Future<void> applyTemplate() async {
    if (templates.isEmpty) {
      setState(
        () => error =
            'Henüz hazır liste yok. Oluşturduğunuz planı liste olarak kaydedebilirsiniz.',
      );
      return;
    }
    final template = await showDialog<Json>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Hazır listeler'),
        children: templates
            .map(
              (template) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, template),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(template['title']),
                ),
              ),
            )
            .toList(),
      ),
    );
    if (template == null || !mounted) return;
    if (days.any((day) => day.isNotEmpty)) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Öğünler değiştirilsin mi?'),
          content: const Text(
            'Açık plandaki öğünlerin yerine hazır liste yüklenir. Enerji hesabı korunur.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Listeyi yükle'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _loadDays(records(template['days']));
      title.text = template['title'];
    });
  }

  Future<void> saveTemplate() async {
    if (!validAmounts || !days.any((day) => day.isNotEmpty)) {
      setState(() => error = 'Önce geçerli miktarlarla bir liste hazırlayın.');
      return;
    }
    final result = await showDialog<String>(
      context: context,
      builder: (_) => const TemplateNameDialog(),
    );
    if (result == null || !mounted) return;
    final body = <String, dynamic>{'title': result, 'days': payloadDays};
    try {
      final template = await context.read<Workspace>().api.request(
        'POST',
        '/v1/clinics/${widget.care.clinicId}/meal-templates',
        body: body,
        key: templateRetry.key(body),
      );
      if (mounted) {
        setState(
          () => templates.insert(0, Map<String, dynamic>.from(template)),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Hazır liste kaydedildi.')),
        );
      }
    } catch (exception) {
      if (mounted) setState(() => error = exception.toString());
    }
  }

  String normalize(String value) => value
      .toLowerCase()
      .replaceAll('ı', 'i')
      .replaceAll('ş', 's')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ö', 'o')
      .replaceAll('ç', 'c');

  Widget library({bool sheet = false, VoidCallback? refreshSheet}) {
    final query = normalize(
      search.text,
    ).split(' ').where((part) => part.isNotEmpty);
    final filtered = foods
        .where(
          (food) =>
              (category.isEmpty || food['category'] == category) &&
              query.every(
                (part) => normalize(
                  '${food['name']} ${food['source_description']}',
                ).contains(part),
              ),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Besin kütüphanesi',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text('${foods.length}', style: const TextStyle(color: muted)),
              if (sheet)
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            key: const ValueKey('food-search'),
            controller: search,
            focusNode: searchFocus,
            decoration: const InputDecoration(
              hintText: 'Besin veya yemek ara',
              prefixIcon: Icon(Icons.search, size: 18),
              isDense: true,
            ),
            onChanged: (_) {
              setState(() {});
              refreshSheet?.call();
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: DropdownButtonFormField<String>(
            key: ValueKey(category),
            initialValue: category,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Kategori',
              isDense: true,
            ),
            items: [
              const DropdownMenuItem(value: '', child: Text('Tüm besinler')),
              ...categories.map(
                (value) => DropdownMenuItem(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
            onChanged: (value) {
              setState(() => category = value!);
              refreshSheet?.call();
            },
          ),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : filtered.isEmpty
              ? const Center(
                  child: Text(
                    'Besin bulunamadı',
                    style: TextStyle(color: muted),
                  ),
                )
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final food = filtered[index];
                    final nutrient = food['nutrients'];
                    final row = Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: line)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  food['name'],
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w500,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '100 g · ${numberLabel(nutrient['kcal'])} kcal · P ${numberLabel(nutrient['protein_g'])} g',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: muted,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  food['source_kind'] == 'usda'
                                      ? 'USDA'
                                      : 'Uzman girişi',
                                  style: const TextStyle(
                                    fontSize: 9,
                                    color: accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Besin bilgisi',
                            onPressed: () => foodDetails(context, food),
                            icon: const Icon(Icons.info_outline, size: 16),
                            visualDensity: VisualDensity.compact,
                          ),
                          IconButton(
                            key: ValueKey('add-${food['id']}'),
                            tooltip: '${mealLabels[selectedMeal]} öğününe ekle',
                            onPressed: saving
                                ? null
                                : () {
                                    addFood(food, selectedMeal);
                                    if (sheet) Navigator.pop(context);
                                  },
                            icon: const Icon(Icons.add, size: 18),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    );
                    if (sheet) return row;
                    return Draggable<MealDrag>(
                      data: MealDrag(food),
                      maxSimultaneousDrags: saving ? 0 : 1,
                      feedback: Material(
                        elevation: 4,
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: 280,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(food['name']),
                          ),
                        ),
                      ),
                      childWhenDragging: Opacity(opacity: .35, child: row),
                      child: row,
                    );
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: OutlinedButton.icon(
            onPressed: saving
                ? null
                : () async {
                    if (sheet) Navigator.pop(context);
                    await customFood();
                  },
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Ürün / tarif ekle'),
          ),
        ),
      ],
    );
  }

  Future<void> mobileLibrary(String meal) async {
    setState(() => selectedMeal = meal);
    if (loading) await loadLibrary();
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, update) => SizedBox(
          height:
              (MediaQuery.sizeOf(context).height -
                  MediaQuery.viewInsetsOf(context).bottom) *
              .85,
          child: library(sheet: true, refreshSheet: () => update(() {})),
        ),
      ),
    );
  }

  Widget mealSection(String meal, bool wide) => DragTarget<MealDrag>(
    key: ValueKey('meal-target-$meal'),
    onWillAcceptWithDetails: (_) => !saving,
    onAcceptWithDetails: (details) =>
        addFood(details.data.food, meal, details.data.entry),
    builder: (context, candidates, rejected) => Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: candidates.isNotEmpty ? accentSurface : Colors.white,
        border: Border.all(
          color: selectedMeal == meal || candidates.isNotEmpty ? accent : line,
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => selectedMeal = meal),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      mealLabels[meal]!,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Besin ekle',
                    onPressed: saving
                        ? null
                        : () {
                            if (wide) {
                              setState(() => selectedMeal = meal);
                              searchFocus.requestFocus();
                            } else {
                              mobileLibrary(meal);
                            }
                          },
                    icon: const Icon(Icons.add, size: 18),
                  ),
                ],
              ),
            ),
          ),
          for (final entry in days[selectedDay].where(
            (entry) => entry.meal == meal,
          ))
            _MealRow(
              key: ValueKey(entry.localId),
              entry: entry,
              onChanged: () => setState(() => complete[selectedDay] = false),
              onRemove: () => setState(() {
                days[selectedDay].remove(entry);
                complete[selectedDay] = false;
              }),
            ),
          if (!days[selectedDay].any((entry) => entry.meal == meal))
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
              child: Text(
                wide ? 'Besin ekleyin veya buraya sürükleyin' : 'Besin ekleyin',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
            ),
        ],
      ),
    ),
  );

  Widget dayContent(bool wide) {
    final daysBar = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            for (int index = 0; index < 7; index++)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  key: ValueKey('nutrition-day-$index'),
                  selected: selectedDay == index,
                  label: Text(
                    '${weekdayLabels[index]} ${weekStart.add(Duration(days: index)).day}${complete[index] ? ' ✓' : ''}',
                  ),
                  onSelected: (_) => setState(() => selectedDay = index),
                ),
              ),
          ],
        ),
      ),
    );
    final meals = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        children: [for (final meal in mealLabels.keys) mealSection(meal, wide)],
      ),
    );
    if (!wide) {
      return SingleChildScrollView(child: Column(children: [daysBar, meals]));
    }
    return Column(
      children: [
        daysBar,
        Expanded(child: SingleChildScrollView(child: meals)),
      ],
    );
  }

  Widget footer(bool wide) {
    final completed = complete.where((value) => value).length;
    final dailyTotals = [
      for (final day in days) foodTotals(day.map((entry) => entry.snapshot)),
    ];
    final weekReady =
        completed == 7 && dailyTotals.every((totals) => totals['kcal'] != null);
    final weekly = weekReady && energy != null
        ? (energy!['maintenance_kcal'] as num).toDouble() * 7 -
              dailyTotals.fold<double>(
                0,
                (sum, totals) => sum + totals['kcal']!,
              )
        : null;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: line)),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NutrientStrip(dailyTotals[selectedDay], compact: !wide),
          const SizedBox(height: 12),
          Wrap(
            spacing: 18,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    key: const ValueKey('nutrition-day-complete'),
                    value: complete[selectedDay],
                    onChanged: saving || days[selectedDay].isEmpty
                        ? null
                        : (value) =>
                              setState(() => complete[selectedDay] = value!),
                  ),
                  const Flexible(child: Text('Gün planlandı')),
                ],
              ),
              Text(
                weekly == null
                    ? 'Hafta: $completed/7 gün planlandı${energy == null ? ' · Enerji hesabı eklenmedi' : ''}'
                    : 'Tahmini haftalık ${weekly >= 0 ? 'açık' : 'fazla'}: ${numberLabel(weekly.abs())} kcal',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              FilledButton(
                key: const ValueKey('save-nutrition-plan'),
                onPressed: saving ? null : save,
                child: Text(saving ? 'Kaydediliyor…' : 'Planı kaydet'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${widget.care.patient} · Öğün planı',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Kapat',
                onPressed: saving ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: title,
            key: const ValueKey('nutrition-plan-title'),
            enabled: !saving,
            maxLength: 150,
            decoration: const InputDecoration(
              labelText: 'Plan adı',
              counterText: '',
              isDense: true,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              TextButton.icon(
                onPressed: saving || widget.plan != null ? null : chooseWeek,
                icon: const Icon(Icons.calendar_today_outlined, size: 15),
                label: Text(
                  '${dayLabel(dateOnly(weekStart))} — ${dayLabel(dateOnly(weekStart.add(const Duration(days: 6))))}',
                ),
              ),
              TextButton(
                onPressed: saving ? null : applyTemplate,
                child: const Text('Hazır liste yükle'),
              ),
              TextButton(
                onPressed: saving ? null : saveTemplate,
                child: const Text('Liste olarak kaydet'),
              ),
              TextButton(
                onPressed: saving ? null : copyDay,
                child: const Text('Günü kopyala'),
              ),
              TextButton(
                onPressed: saving ? null : editEnergy,
                child: Text(
                  energy == null
                      ? 'Enerji hesabı'
                      : '${numberLabel(energy!['maintenance_kcal'])} kcal / gün',
                ),
              ),
            ],
          ),
        ),
        if (error != null)
          MaterialBanner(
            content: Text(error!),
            backgroundColor: const Color(0xfffff4e6),
            actions: [
              TextButton(
                onPressed: () => setState(() => error = null),
                child: const Text('Kapat'),
              ),
              if (foods.isEmpty)
                TextButton(onPressed: loadLibrary, child: const Text('Yenile')),
            ],
          ),
        const Divider(height: 1),
        Expanded(
          child: AbsorbPointer(
            absorbing: saving,
            child: LayoutBuilder(
              builder: (context, size) => size.maxWidth >= 850
                  ? Row(
                      children: [
                        SizedBox(
                          width: size.maxWidth >= 1100 ? 280 : 300,
                          child: library(),
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(child: dayContent(true)),
                        if (size.maxWidth >= 1100) ...[
                          const VerticalDivider(width: 1),
                          SizedBox(
                            width: 240,
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.fromLTRB(16, 24, 16, 0),
                                    child: Text(
                                      'Günlük Toplam',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  footer(true),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    )
                  : dayContent(false),
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, size) => size.maxWidth >= 1100
              ? const SizedBox.shrink()
              : footer(size.maxWidth >= 850),
        ),
      ],
    ),
  );
}

class _MealRow extends StatefulWidget {
  const _MealRow({
    super.key,
    required this.entry,
    required this.onChanged,
    required this.onRemove,
  });
  final MealDraft entry;
  final VoidCallback onChanged, onRemove;
  @override
  State<_MealRow> createState() => _MealRowState();
}

class _MealRowState extends State<_MealRow> {
  late final grams = TextEditingController(
    text: numberLabel(widget.entry.grams),
  );
  bool showNote = false;
  @override
  void dispose() {
    grams.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    return LongPressDraggable<MealDrag>(
      data: MealDrag(entry.food, entry),
      feedback: Material(
        elevation: 3,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(entry.food['name']),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 0, 10, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.drag_indicator, size: 16, color: muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    entry.food['name'],
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                ),
                IconButton(
                  tooltip: 'Besin bilgisi',
                  onPressed: () => foodDetails(context, entry.food),
                  icon: const Icon(Icons.info_outline, size: 16),
                ),
                IconButton(
                  tooltip: 'Öğünden çıkar',
                  onPressed: widget.onRemove,
                  icon: const Icon(Icons.close, size: 16),
                ),
              ],
            ),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 110,
                  child: TextField(
                    key: ValueKey('grams-${entry.localId}'),
                    controller: grams,
                    decoration: const InputDecoration(
                      labelText: 'Gram',
                      isDense: true,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (value) {
                      entry.grams =
                          double.tryParse(value.replaceAll(',', '.')) ?? 0;
                      widget.onChanged();
                    },
                  ),
                ),
                if (records(entry.food['portions']).isNotEmpty)
                  PopupMenuButton<Json>(
                    tooltip: 'Porsiyon seç',
                    onSelected: (portion) {
                      entry.grams = (portion['grams'] as num).toDouble();
                      grams.text = numberLabel(entry.grams);
                      widget.onChanged();
                    },
                    itemBuilder: (context) => records(entry.food['portions'])
                        .map(
                          (portion) => PopupMenuItem(
                            value: portion,
                            child: Text(
                              '1 ${portion['label']} · ${numberLabel(portion['grams'])} g',
                            ),
                          ),
                        )
                        .toList(),
                    child: const Padding(
                      padding: EdgeInsets.all(10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Porsiyon',
                            style: TextStyle(color: accent, fontSize: 12),
                          ),
                          Icon(Icons.arrow_drop_down, size: 18, color: accent),
                        ],
                      ),
                    ),
                  ),
                Text(
                  '${numberLabel((entry.food['nutrients']['kcal'] as num?) == null ? null : (entry.food['nutrients']['kcal'] as num) * entry.grams / 100)} kcal',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
                TextButton(
                  onPressed: () => setState(() => showNote = !showNote),
                  child: const Text('Not'),
                ),
              ],
            ),
            if (showNote || entry.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextFormField(
                  initialValue: entry.note,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Öğüne özel not',
                    isDense: true,
                  ),
                  onChanged: (value) {
                    entry.note = value;
                    widget.onChanged();
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
