import 'dart:convert';
import 'dart:io';
import 'package:eftr/data/api.dart';
import 'package:eftr/main.dart' as app;
import 'package:eftr/ui/editors.dart';
import 'package:eftr/ui/exercise_picker.dart';
import 'package:eftr/ui/nutrition_editor.dart';
import 'package:eftr/ui/nutrition_plans.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  const accountFile = String.fromEnvironment('DEMO_ACCOUNTS_FILE');
  const baseUrl = String.fromEnvironment('API_BASE_URL');
  const review = int.fromEnvironment('REVIEW_SECONDS');

  testWidgets(
    'Dietitian plans meals and physiotherapist assigns a sourced movement',
    (tester) async {
      if (accountFile.isEmpty || baseUrl.isEmpty) {
        fail('Bağımsız örnek ortamı belirtilmeli.');
      }
      final manifest = jsonDecode(await File(accountFile).readAsString());
      Future<void> waitFor(Finder finder, {bool absent = false}) async {
        for (int index = 0; index < 120; index++) {
          await tester.pump(const Duration(milliseconds: 150));
          await Future<void>.delayed(const Duration(milliseconds: 80));
          if (absent
              ? finder.evaluate().isEmpty
              : finder.evaluate().isNotEmpty) {
            break;
          }
        }
        expect(finder, absent ? findsNothing : findsWidgets);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> selectAccount(String email) async {
        await waitFor(find.byKey(ValueKey('demo-$email')));
        await tap(find.byKey(ValueKey('demo-$email')));
        await waitFor(find.byTooltip('Örnek hesabı değiştir'));
      }

      Finder field(String label) => find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == label,
      );
      final api = Api(baseUrl: baseUrl);
      final account = manifest['scenarios'][1]['accounts'][0];
      final login = await api.request(
        'POST',
        '/v1/auth/login',
        body: {'email': account['email'], 'password': account['password']},
      );
      api.token = login['token'];
      final cares = await api.request('GET', '/v1/relationships') as List;
      final elifCare = cares.firstWhere(
        (care) => care['patient_name'] == 'Elif Demir',
      );
      final before = await api.request(
        'GET',
        '/v1/relationships/${elifCare['id']}',
      );
      final beforePlan = before['nutrition_plans'].first;
      final todayIndex = DateTime.now().weekday - 1;
      final beforeTotal =
          (beforePlan['summary']['days'] as List).firstWhere(
                (day) => day['day'] == todayIndex,
              )['totals']['kcal']
              as num;

      await app.main([
        '--local-api-port=${Uri.parse(baseUrl).port}',
        '--demo-accounts=$accountFile',
      ]);
      await selectAccount('arda@example.com');
      await tap(find.text('Elif Demir').last);
      await waitFor(find.text('Son muayene'));
      await tap(find.byKey(const ValueKey('care-tab-1')));
      final edit = find.descendant(
        of: find.byType(NutritionPlanCard).first,
        matching: find.text('Düzenle'),
      );
      await tap(edit);
      await waitFor(find.byType(NutritionEditor));
      await waitFor(find.byKey(const ValueKey('food-search')));
      await tester.enterText(
        find.byKey(const ValueKey('food-search')),
        'haslanmis yumurta',
      );
      await tester.pumpAndSettle();
      await waitFor(find.byKey(const ValueKey('add-usda-173424')));
      final source = find
          .ancestor(
            of: find.byKey(const ValueKey('add-usda-173424')),
            matching: find.byWidgetPredicate(
              (widget) => widget is Draggable<MealDrag>,
            ),
          )
          .first;
      final breakfast = find.byKey(const ValueKey('meal-target-breakfast'));
      final breakfastHeader = find.descendant(
        of: breakfast,
        matching: find.text('Kahvaltı'),
      );
      await tester.ensureVisible(breakfastHeader);
      await tester.pumpAndSettle();
      final origin = tester.getCenter(source).translate(-30, 0);
      await tester.dragFrom(origin, tester.getCenter(breakfastHeader) - origin);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Checkbox>(
              find.byKey(const ValueKey('nutrition-day-complete')),
            )
            .value,
        isFalse,
      );
      if (review > 0) {
        await tester.runAsync(
          () => Future<void>.delayed(Duration(seconds: review)),
        );
      }
      await tap(find.byKey(const ValueKey('nutrition-day-complete')));
      await tap(find.byKey(const ValueKey('save-nutrition-plan')));
      await waitFor(find.byType(NutritionEditor), absent: true);
      final saved = await api.request(
        'GET',
        '/v1/relationships/${elifCare['id']}',
      );
      final savedPlan = saved['nutrition_plans'].first;
      expect(savedPlan['revision'], 2);
      final savedTotal =
          (savedPlan['summary']['days'] as List).firstWhere(
                (day) => day['day'] == todayIndex,
              )['totals']['kcal']
              as num;
      expect(savedTotal.toDouble(), closeTo(beforeTotal.toDouble() + 155, .02));
      expect(savedPlan['summary']['complete_days'], 7);

      await tap(
        find.descendant(
          of: find.byType(NutritionPlanCard).first,
          matching: find.text('Düzenle'),
        ),
      );
      await waitFor(find.byType(NutritionEditor));
      await tap(find.text('Liste olarak kaydet'));
      final listName = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'Liste adı',
      );
      await tester.enterText(listName, 'Native kontrol listesi');
      await tap(find.text('Kaydet').last);
      await waitFor(listName, absent: true);
      final templates =
          await api.request(
                'GET',
                '/v1/clinics/${elifCare['clinic_id']}/meal-templates',
              )
              as List;
      expect(
        templates.any(
          (template) => template['title'] == 'Native kontrol listesi',
        ),
        isTrue,
      );
      await tap(
        find.descendant(
          of: find.byType(NutritionEditor),
          matching: find.byTooltip('Kapat'),
        ),
      );
      await api.request('POST', '/v1/auth/logout');
      api.close();

      await tap(find.byTooltip('Örnek hesabı değiştir'));
      await selectAccount('elif@example.com');
      await tap(find.text('Rota Beslenme').last);
      await waitFor(find.text('Son muayene'));
      await tap(find.byKey(const ValueKey('care-tab-1')));
      expect(find.byType(NutritionPlanCard), findsOneWidget);
      expect(find.text('Öğün planı hazırla'), findsNothing);
      expect(tester.takeException(), isNull);

      await tap(find.byTooltip('Örnek hesabı değiştir'));
      await selectAccount('selin@example.com');
      await tap(find.text('Deniz Yılmaz').last);
      await waitFor(find.text('Son muayene'));
      await tap(find.byKey(const ValueKey('care-tab-1')));
      await tap(find.text('Program hazırla'));
      await waitFor(find.byKey(const ValueKey('open-exercise-library')));
      await tap(find.byKey(const ValueKey('open-exercise-library')));
      await waitFor(find.byType(ExercisePicker));
      await tap(find.byKey(const ValueKey('select-eftr-neck-rotation')));
      if (review > 0) {
        await tester.runAsync(
          () => Future<void>.delayed(Duration(seconds: review)),
        );
      }
      await tap(find.byKey(const ValueKey('confirm-exercises')));
      await waitFor(find.byType(ExercisePicker), absent: true);
      await tester.enterText(
        field('Program adı'),
        'Kaynaklı hareket · native örnek',
      );
      await tap(find.text('Kaydet').last);
      await waitFor(find.byType(ProgramEditor), absent: true);
      expect(find.text('YouTube videosu'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
