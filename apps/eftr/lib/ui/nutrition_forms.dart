import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../domain/models.dart';
import '../domain/nutrition.dart';
import '../state/workspace.dart';
import 'editors.dart';
import 'theme.dart';
import 'web_link.dart';

Future<T?> nutritionDialog<T>(
  BuildContext context,
  Widget child, {
  double width = 640,
}) => showDialog<T>(
  context: context,
  barrierDismissible: false,
  builder: (context) => Dialog(
    insetPadding: const EdgeInsets.all(12),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width, maxHeight: 850),
      child: child,
    ),
  ),
);

class NutrientStrip extends StatelessWidget {
  const NutrientStrip(this.totals, {super.key, this.compact = false});
  final Map<String, dynamic> totals;
  final bool compact;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: compact ? 12 : 24,
    runSpacing: 8,
    children: [
      for (final field in nutrientLabels.keys)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              nutrientLabels[field]!,
              style: const TextStyle(color: muted, fontSize: 11),
            ),
            Text(
              '${totals[field] == null ? '—' : numberLabel(totals[field] as num)}${field == 'kcal' || totals[field] == null ? '' : ' g'}',
              style: TextStyle(
                fontSize: compact ? 12 : 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
    ],
  );
}

class TemplateNameDialog extends StatefulWidget {
  const TemplateNameDialog({super.key});
  @override
  State<TemplateNameDialog> createState() => _TemplateNameDialogState();
}

class _TemplateNameDialogState extends State<TemplateNameDialog> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Hazır liste olarak kaydet'),
    content: SizedBox(
      width: 400,
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Liste adı'),
              maxLength: 150,
              validator: (value) => (value?.trim().length ?? 0) < 2
                  ? 'En az iki karakterlik bir ad girin.'
                  : null,
            ),
            const Text(
              'Klinik içinde tekrar kullanılabilir. Hastaya ait notlar ve enerji hesabı şablona alınmaz.',
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Vazgeç'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, name.text.trim());
          }
        },
        child: const Text('Kaydet'),
      ),
    ],
  );
}

Future<void> foodDetails(BuildContext context, Json food) => showDialog(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(food['name']),
    content: SizedBox(
      width: 500,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              food['source_kind'] == 'usda'
                  ? 'USDA · 100 g yenebilir kısım'
                  : 'Uzman girişi · 100 g',
            ),
            const SizedBox(height: 16),
            NutrientStrip(Map<String, dynamic>.from(food['nutrients'])),
            const SizedBox(height: 20),
            Text(food['source_description'] ?? ''),
            const SizedBox(height: 12),
            Text(
              food['source_version'] ?? '',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
            if (food['source_kind'] == 'usda')
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'ABD referans gıdasıdır; Türkiye ürün analizi değildir. Karbonhidrat toplam değerdir ve lifi içerir.',
                ),
              ),
            if (food['energy_method'] == 'macro_4_4_9')
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'Enerji, girilen makrolardan 4/4/9 yöntemiyle tahmin edilmiştir.',
                ),
              ),
            if ((food['recipe'] as String? ?? '').isNotEmpty) ...[
              const Divider(height: 28),
              const Text(
                'Yapılışı',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(food['recipe']),
            ],
            if ((food['source_url'] as String? ?? '').isNotEmpty)
              WebLink(food['source_url'], 'Kaynak kaydı'),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Kapat'),
      ),
    ],
  ),
);

class FoodEditor extends StatefulWidget {
  const FoodEditor({super.key, required this.clinicId});
  final String clinicId;
  @override
  State<FoodEditor> createState() => _FoodEditorState();
}

class _FoodEditorState extends State<FoodEditor> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      weight = TextEditingController(text: '100'),
      recipe = TextEditingController();
  final fields = {
    for (final key in nutrientLabels.keys) key: TextEditingController(),
  };
  final retry = RetryIdentity();
  bool saving = false;
  String? error;
  double? parse(String value) => double.tryParse(value.replaceAll(',', '.'));
  @override
  void dispose() {
    for (final controller in [name, weight, recipe, ...fields.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    final body = {
      'name': name.text.trim(),
      'basis_grams': parse(weight.text),
      'recipe': recipe.text.trim(),
      'nutrients': {
        for (final entry in fields.entries) entry.key: parse(entry.value.text),
      },
    };
    try {
      final result = await context.read<Workspace>().api.request(
        'POST',
        '/v1/clinics/${widget.clinicId}/foods',
        body: body,
        key: retry.key(body),
      );
      if (mounted) Navigator.pop(context, Map<String, dynamic>.from(result));
    } catch (exception) {
      if (mounted) {
        setState(() {
          saving = false;
          error = exception.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'Ürün / tarif ekle',
    onSave: save,
    saving: saving,
    error: error,
    child: Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: StatusTag('Uzman girişi'),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Ürün veya tarif adı'),
            maxLength: 160,
            validator: (value) =>
                (value?.trim().length ?? 0) < 2 ? 'Adını girin.' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: weight,
            decoration: const InputDecoration(
              labelText: 'Değerlerin ait olduğu ağırlık / g',
              helperText:
                  'Tarifte pişmiş toplam ağırlığı kullanın. Değerler 100 g’a çevrilir.',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) => (parse(value ?? '') ?? 0) <= 0
                ? 'Geçerli bir ağırlık girin.'
                : null,
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 14,
            runSpacing: 18,
            children: fields.entries
                .map(
                  (entry) => SizedBox(
                    width: 225,
                    child: TextFormField(
                      controller: entry.value,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: entry.key == 'kcal'
                            ? 'Enerji / kcal'
                            : '${nutrientLabels[entry.key]} / g',
                        helperText: entry.key == 'kcal'
                            ? 'Boşsa makrolardan tahmin edilir'
                            : entry.key == 'fiber_g'
                            ? 'Bilinmiyorsa boş bırakın'
                            : entry.key == 'carbohydrate_g'
                            ? 'Lif dahil toplam karbonhidrat'
                            : null,
                      ),
                      validator: (value) {
                        if ((value ?? '').isEmpty &&
                            ['kcal', 'fiber_g'].contains(entry.key)) {
                          return null;
                        }
                        final number = parse(value ?? '');
                        return number == null || number < 0 || !number.isFinite
                            ? '0 veya pozitif bir sayı girin.'
                            : null;
                      },
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: recipe,
            maxLines: 6,
            maxLength: 8000,
            decoration: const InputDecoration(
              labelText: 'Malzemeler ve yapılışı / isteğe bağlı',
            ),
          ),
        ],
      ),
    ),
  );
}

class EnergyEditor extends StatefulWidget {
  const EnergyEditor({super.key, required this.care, this.initial});
  final Care care;
  final Json? initial;
  @override
  State<EnergyEditor> createState() => _EnergyEditorState();
}

class _EnergyEditorState extends State<EnergyEditor> {
  final form = GlobalKey<FormState>();
  final fields = {
    for (final key in [
      'maintenance_kcal',
      'weight_kg',
      'height_cm',
      'age',
      'activity_factor',
      'note',
    ])
      key: TextEditingController(),
  };
  String method = 'manual';
  String? sex;
  bool eligible = false, saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null) {
      method = initial['method'];
      sex = initial['sex_coefficient'];
      eligible = initial['eligibility_confirmed'] == true;
      for (final field in fields.entries) {
        field.value.text = initial[field.key]?.toString() ?? '';
      }
    } else {
      fields['height_cm']!.text =
          widget.care.data['height_cm']?.toString() ?? '';
      final metric = widget.care.metrics
          .where(
            (entry) =>
                entry['unit'] == 'kg' &&
                (entry['name'] as String).toLowerCase().contains(
                  RegExp('ağırlık|kilo'),
                ),
          )
          .firstOrNull;
      if (metric != null) {
        final readings = widget.care.assessments
            .expand((visit) => records(visit['values']))
            .where(
              (entry) =>
                  entry['metric_id'] == metric['id'] && entry['value'] != null,
            );
        fields['weight_kg']!.text =
            readings.lastOrNull?['value']?.toString() ?? '';
      }
    }
  }

  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    if (method == 'mifflin_st_jeor' && (!eligible || sex == null)) {
      setState(
        () => error = 'Denklem katsayısını ve uygunluk onayını tamamlayın.',
      );
      return;
    }
    final body = <String, dynamic>{
      'method': method,
      'note': fields['note']!.text.trim(),
    };
    for (final field
        in method == 'manual'
            ? ['maintenance_kcal']
            : ['weight_kg', 'height_cm', 'age', 'activity_factor']) {
      body[field] = field == 'age'
          ? double.parse(fields[field]!.text.replaceAll(',', '.')).toInt()
          : double.parse(fields[field]!.text.replaceAll(',', '.'));
    }
    if (method != 'manual') {
      body['sex_coefficient'] = sex;
      body['eligibility_confirmed'] = eligible;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final result = await context.read<Workspace>().api.request(
        'POST',
        '/v1/relationships/${widget.care.id}/energy-estimate',
        body: body,
      );
      if (mounted) Navigator.pop(context, Map<String, dynamic>.from(result));
    } catch (exception) {
      if (mounted) {
        setState(() {
          saving = false;
          error = exception.toString();
        });
      }
    }
  }

  Widget field(String key, String label, double min, double max) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: fields[key],
      decoration: InputDecoration(labelText: label),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: (value) {
        final number = double.tryParse((value ?? '').replaceAll(',', '.'));
        return number == null ||
                !number.isFinite ||
                number < min ||
                number > max ||
                (key == 'age' && number != number.roundToDouble())
            ? '$min–$max arasında bir değer girin.'
            : null;
      },
    ),
  );

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'Kilo koruma enerjisi',
    onSave: save,
    saving: saving,
    error: error,
    child: Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            initialValue: method,
            decoration: const InputDecoration(labelText: 'Yöntem'),
            items: const [
              DropdownMenuItem(
                value: 'manual',
                child: Text('Uzmanın belirlediği değer'),
              ),
              DropdownMenuItem(
                value: 'mifflin_st_jeor',
                child: Text('Mifflin–St Jeor tahmini'),
              ),
            ],
            onChanged: (value) => setState(() => method = value!),
          ),
          const SizedBox(height: 22),
          if (method == 'manual')
            field(
              'maintenance_kcal',
              'Kilo koruma enerjisi / kcal-gün',
              1,
              10000,
            )
          else ...[
            field('weight_kg', 'Güncel ağırlık / kg', 30, 300),
            field('height_cm', 'Boy / cm', 100, 250),
            field('age', 'Yaş', 19, 78),
            DropdownButtonFormField<String>(
              initialValue: sex,
              decoration: const InputDecoration(
                labelText: 'Denklem için cinsiyet katsayısı',
              ),
              items: const [
                DropdownMenuItem(
                  value: 'female',
                  child: Text('Kadın katsayısı −161'),
                ),
                DropdownMenuItem(
                  value: 'male',
                  child: Text('Erkek katsayısı +5'),
                ),
              ],
              onChanged: (value) => setState(() => sex = value),
            ),
            const SizedBox(height: 16),
            field('activity_factor', 'Aktivite çarpanı / uzman seçimi', 1, 2.5),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: eligible,
              onChanged: (value) => setState(() => eligible = value!),
              title: const Text(
                '19–78 yaşında, gebe/emzirmeyen ve bu denkleme uygun bir yetişkin için kullanıyorum.',
              ),
            ),
            const WebLink(
              'https://pubmed.ncbi.nlm.nih.gov/2305711/',
              'Denklemin araştırması',
            ),
          ],
          const SizedBox(height: 16),
          TextFormField(
            controller: fields['note'],
            maxLength: 1000,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Plan notu / hastaya görünür',
            ),
          ),
          const Text(
            'Haftalık fark, planlanan öğünlerle tahmini kilo koruma enerjisinin karşılaştırmasıdır.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}
