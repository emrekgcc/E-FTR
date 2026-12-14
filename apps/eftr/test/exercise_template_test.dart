import 'dart:convert';

import 'package:eftr/data/api.dart';
import 'package:eftr/domain/models.dart';
import 'package:eftr/state/workspace.dart';
import 'package:eftr/ui/editors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

void main() {
  setUpAll(() => initializeDateFormatting('tr'));

  testWidgets(
    'FTR template opens an editable draft and saves only reusable fields',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const route = '/v1/clinics/clinic/exercise-templates';
      Json? posted;
      final state = Workspace(
        Api(
          client: MockClient((request) async {
            final payload = switch ((request.method, request.url.path)) {
              ('GET', route) => {
                'items': [
                  {
                    'id': 'template',
                    'title': 'Boyun örneği',
                    'item_count': 1,
                    'can_delete': false,
                  },
                ],
                'next_offset': null,
              },
              ('GET', '$route/template') => {
                'id': 'template',
                'title': 'Boyun örneği',
                'weekdays': [1, 3],
                'items': [
                  {
                    'exercise_id': 'eftr-neck-rotation',
                    'name': 'Boyun rotasyonu',
                    'description': 'Kütüphanedeki örnek açıklama.',
                    'sets': 2,
                    'repetitions': 8,
                  },
                ],
              },
              _ => [],
            };
            if (request.method == 'POST') {
              expect(request.url.path, route);
              posted = Map<String, dynamic>.from(jsonDecode(request.body));
            }
            return http.Response(
              jsonEncode(payload),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
      addTearDown(state.dispose);
      final care = Care.fromJson({
        'id': 'care',
        'patient_id': 'patient',
        'patient_name': 'Örnek Hasta',
        'clinic_id': 'clinic',
        'clinic_name': 'Örnek Klinik',
        'specialty': 'physiotherapy',
        'status': 'approved',
      });
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: MaterialApp(
            home: Scaffold(body: ProgramEditor(care: care)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Önceki taslak');
      await tester.tap(find.text('Şablondan başla'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Boyun örneği'));
      await tester.pumpAndSettle();
      expect(find.text('Şablonu taslağa yükle'), findsOneWidget);
      await tester.tap(find.text('Yükle'));
      await tester.pumpAndSettle();
      expect(find.text('Boyun örneği'), findsOneWidget);
      expect(find.text('Önceki taslak'), findsNothing);

      await tester.tap(find.text('Şablon olarak kaydet'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        'Genel rutin',
      );
      await tester.tap(find.text('Şablonu kaydet'));
      await tester.pumpAndSettle();
      expect(posted, {
        'title': 'Genel rutin',
        'weekdays': [1, 3],
        'items': [
          {
            'exercise_id': 'eftr-neck-rotation',
            'sets': 2,
            'repetitions': 8,
            'duration_seconds': null,
          },
        ],
      });
      expect(tester.takeException(), isNull);
    },
  );
}
