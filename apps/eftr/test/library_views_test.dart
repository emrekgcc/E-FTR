import 'dart:convert';
import 'dart:io';
import 'package:eftr/data/api.dart';
import 'package:eftr/data/demo_accounts.dart';
import 'package:eftr/main.dart';
import 'package:eftr/domain/models.dart';
import 'package:eftr/domain/nutrition.dart';
import 'package:eftr/state/workspace.dart';
import 'package:eftr/ui/exercise_picker.dart';
import 'package:eftr/ui/nutrition_editor.dart';
import 'package:eftr/ui/nutrition_forms.dart';
import 'package:eftr/ui/home_screen.dart';
import 'package:eftr/ui/theme.dart';
import 'package:eftr/ui/web_link.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  final catalog = jsonDecode(
    File('../../services/api/eftr/data/foods_tr_500.json').readAsStringSync(),
  );
  final foods = records(catalog['foods']);
  final exercises = records(
    jsonDecode(
      File('../../services/api/eftr/data/exercises.json').readAsStringSync(),
    ),
  );
  final care = Care.fromJson({
    'id': 'care',
    'clinic_id': 'clinic',
    'patient_id': 'patient',
    'expert_id': 'expert',
    'patient_name': 'Örnek Danışan',
    'expert_name': 'Örnek Uzman',
    'clinic_name': 'Beslenme',
    'specialty': 'nutrition',
    'status': 'approved',
  });

  test('Nutrient scaling preserves zero and unknown values', () {
    final egg = foods.firstWhere((food) => food['id'] == 'usda-173424');
    final totals = foodTotals([
      {'food': egg, 'grams': 50},
    ]);
    expect(totals['kcal'], 77.5);
    expect(totals['protein_g'], 6.29);
    expect(totals['fiber_g'], 0);
    expect(
      foodTotals([
        {'food': egg, 'grams': 0},
      ])['kcal'],
      isNull,
    );
    final missing = {
      ...egg,
      'nutrients': {...egg['nutrients'], 'fiber_g': null},
    };
    expect(
      foodTotals([
        {'food': egg, 'grams': 50},
        {'food': missing, 'grams': 50},
      ])['fiber_g'],
      isNull,
    );
    expect(
      youtubeVideoUrl('https://youtu.be/24Qy51fu-TU'),
      'https://www.youtube.com/watch?v=24Qy51fu-TU',
    );
    expect(
      youtubeVideoUrl('https://youtube.com.evil.example/watch?v=24Qy51fu-TU'),
      isNull,
    );
    expect(youtubeVideoUrl('javascript:alert(1)'), isNull);
  });

  testWidgets('Template name controller survives dialog closing animation', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<String>(
                  context: context,
                  builder: (_) => const TemplateNameDialog(),
                );
              },
              child: const Text('Aç'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Aç'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Örnek liste');
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(result, 'Örnek liste');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Energy estimate accepts a whole age with decimal notation', (
    tester,
  ) async {
    Json? sent;
    final state = Workspace(
      Api(
        client: MockClient((request) async {
          sent = Map<String, dynamic>.from(jsonDecode(request.body));
          return http.Response('{"maintenance_kcal":2200}', 200);
        }),
      ),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => nutritionDialog(
                  context,
                  EnergyEditor(
                    care: care,
                    initial: const {
                      'method': 'mifflin_st_jeor',
                      'weight_kg': 70,
                      'height_cm': 170,
                      'age': 25,
                      'sex_coefficient': 'female',
                      'activity_factor': 1.5,
                      'eligibility_confirmed': true,
                    },
                  ),
                ),
                child: const Text('Aç'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Aç'));
    await tester.pumpAndSettle();
    final age = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == 'Yaş',
    );
    await tester.ensureVisible(age);
    await tester.enterText(age, '25,0');
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(sent?['age'], 25);
    expect(sent?['age'], isA<int>());
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('Account change clears an active notification', (tester) async {
    final state = Workspace(
      Api(client: MockClient((_) async => http.Response('{}', 200))),
      scenarios: [
        const DemoScenario(title: 'Örnek', summary: '', accounts: []),
      ],
    );
    state.account = const Account(
      id: 'expert',
      name: 'Örnek Uzman',
      email: 'expert@example.com',
      role: 'expert',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const EftrApp()),
    );
    await tester.pumpAndSettle();
    ScaffoldMessenger.of(
      tester.element(find.byType(HomeScreen)),
    ).showSnackBar(const SnackBar(content: Text('Hazır liste kaydedildi.')));
    await tester.pump(const Duration(milliseconds: 100));
    await state.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Örnek senaryolar'), findsOneWidget);
    expect(find.text('Hazır liste kaydedildi.'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    testWidgets('Meal library searches and scales portions at ${size.width}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final state = Workspace(
        Api(
          client: MockClient(
            (request) async => http.Response(
              jsonEncode(
                request.url.path == '/v1/foods'
                    ? {
                        'items': foods,
                        'categories': foods
                            .map((food) => food['category'])
                            .toSet()
                            .toList(),
                      }
                    : [],
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            ),
          ),
        ),
      );
      state.account = const Account(
        id: 'expert',
        name: 'Örnek Uzman',
        email: 'expert@example.com',
        role: 'expert',
      );
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: MaterialApp(
            theme: appTheme(),
            locale: const Locale('tr'),
            supportedLocales: const [Locale('tr')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: Scaffold(body: NutritionEditor(care: care)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (size.width < 850) {
        final add = find.descendant(
          of: find.byKey(const ValueKey('meal-target-breakfast')),
          matching: find.byTooltip('Besin ekle'),
        );
        await tester.ensureVisible(add);
        await tester.pumpAndSettle();
        await tester.tap(add);
        await tester.pumpAndSettle();
      }
      await tester.enterText(
        find.byKey(const ValueKey('food-search')),
        'haslanmis yumurta',
      );
      await tester.pumpAndSettle();
      final addEgg = find.byKey(const ValueKey('add-usda-173424'));
      expect(addEgg, findsOneWidget);
      await tester.tap(addEgg);
      await tester.pumpAndSettle();
      final grams = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'Gram',
      );
      await tester.ensureVisible(grams);
      await tester.pumpAndSettle();
      await tester.enterText(grams, '50');
      await tester.pumpAndSettle();
      expect(find.text('6,29 g'), findsOneWidget);
      expect(find.textContaining('Hafta: 0/7'), findsOneWidget);
      if (size.width >= 850) {
        final lunch = find.byKey(const ValueKey('meal-target-lunch'));
        await tester.ensureVisible(lunch);
        await tester.pumpAndSettle();
        final source = find
            .ancestor(
              of: addEgg,
              matching: find.byWidgetPredicate(
                (widget) => widget is Draggable<MealDrag>,
              ),
            )
            .first;
        await tester.dragFrom(
          tester.getCenter(source).translate(-30, 0),
          tester.getCenter(lunch) - tester.getCenter(source).translate(-30, 0),
        );
        await tester.pumpAndSettle();
        expect(find.text('18,87 g'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      state.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    testWidgets('Exercise picker fits and selects at ${size.width}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(body: ExercisePicker(library: exercises)),
        ),
      );
      await tester.pumpAndSettle();
      final select = find.byKey(const ValueKey('select-eftr-neck-rotation'));
      await tester.tap(select);
      await tester.pumpAndSettle();
      expect(find.text('1 hareket'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }
}
