import '../data/api.dart';
import 'models.dart';

const mealLabels = {
  'breakfast': 'Kahvaltı',
  'morning_snack': 'Ara öğün 1',
  'lunch': 'Öğle',
  'afternoon_snack': 'Ara öğün 2',
  'dinner': 'Akşam',
  'evening_snack': 'Gece',
};
const weekdayLabels = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
const nutrientLabels = {
  'kcal': 'kcal',
  'protein_g': 'Protein',
  'carbohydrate_g': 'Karbonhidrat',
  'fat_g': 'Yağ',
  'fiber_g': 'Lif',
};

Map<String, double?> foodTotals(Iterable<Json> entries) {
  final rows = entries.toList();
  return {
    for (final field in nutrientLabels.keys)
      field:
          rows.isEmpty ||
              rows.any(
                (entry) =>
                    entry['food']['nutrients'][field] == null ||
                    (entry['grams'] as num) <= 0 ||
                    !(entry['grams'] as num).isFinite,
              )
          ? null
          : rows.fold<double>(
              0,
              (sum, entry) =>
                  sum +
                  (entry['food']['nutrients'][field] as num).toDouble() *
                      (entry['grams'] as num).toDouble() /
                      100,
            ),
  };
}

Json? energyInput(Json? energy) => energy == null
    ? null
    : {
        for (final field in [
          'method',
          'maintenance_kcal',
          'weight_kg',
          'height_cm',
          'age',
          'sex_coefficient',
          'activity_factor',
          'eligibility_confirmed',
          'note',
        ])
          if (energy.containsKey(field)) field: energy[field],
      };

class MealDraft {
  MealDraft({
    required this.food,
    required this.meal,
    this.grams = 100,
    this.note = '',
  });
  factory MealDraft.fromJson(Json entry) => MealDraft(
    food: Map<String, dynamic>.from(entry['food']),
    meal: entry['meal'],
    grams: (entry['grams'] as num).toDouble(),
    note: entry['note'] ?? '',
  );
  final String localId = mutationId();
  final Json food;
  String meal, note;
  double grams;
  Json get snapshot => {
    'food': food,
    'grams': grams,
    'meal': meal,
    'note': note,
  };
  Json get input => {
    'food_id': food['id'],
    'grams': grams,
    'meal': meal,
    'note': note,
  };
  MealDraft copy() =>
      MealDraft(food: food, meal: meal, grams: grams, note: note);
}
