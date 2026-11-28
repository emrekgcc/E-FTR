import 'package:eftr/data/api.dart';
import 'package:eftr/domain/models.dart';
import 'package:eftr/main.dart';
import 'package:eftr/state/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
    'Populated phone view preserves historical task names and zero pain',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      final state = Workspace(
        Api(client: MockClient((_) async => http.Response('[]', 200))),
      );
      state.account = const Account(
        id: 'patient',
        name: 'Deniz Örnek',
        email: 'p@example.com',
        role: 'patient',
      );
      final item = <String, dynamic>{
        'id': 'item',
        'name': 'Güncel hareket',
        'description': 'Uzmanın açıklaması',
        'sets': 2,
        'repetitions': 8,
        'note': '',
      };
      state.selected = Care.fromJson({
        'id': 'care',
        'status': 'approved',
        'clinic_id': 'clinic',
        'clinic_name': 'Denge Fizyoterapi',
        'patient_id': 'patient',
        'expert_id': 'expert',
        'patient_name': 'Deniz Örnek',
        'expert_name': 'Selin Örnek',
        'specialty': 'physiotherapy',
        'programs': [
          {
            'id': 'program',
            'title': 'Ev programı',
            'kind': 'exercise',
            'active': true,
            'revision': 2,
            'starts_on': '2026-01-01',
            'ends_on': '2027-01-01',
            'weekdays': [1, 2, 3, 4, 5, 6, 7],
            'items': [item],
            'note': '',
            'history': [
              {
                'revision': 1,
                'title': 'Ev programı',
                'starts_on': '2026-01-01',
                'ends_on': '2027-01-01',
                'items': [
                  {...item, 'name': 'Eski hareket'},
                ],
              },
              {
                'revision': 2,
                'title': 'Ev programı',
                'starts_on': '2026-01-01',
                'ends_on': '2027-01-01',
                'items': [item],
              },
            ],
          },
        ],
        'completions': [
          {
            'id': 'completion',
            'program_id': 'program',
            'item_id': 'item',
            'program_revision': 1,
            'scheduled_on': '2026-11-21',
            'state': 'partial',
            'pain': 0,
            'body_area': 'Boyun',
            'note': '',
          },
        ],
        'metrics': [
          {
            'id': 'pain',
            'name': 'Hareket sırasında ağrı',
            'unit': '/10',
            'body_area': 'Boyun',
            'side': 'none',
            'minimum': 0,
            'maximum': 10,
          },
        ],
        'assessments': [
          {
            'id': 'visit',
            'occurred_at': '2026-11-21T10:00:00Z',
            'values': [
              {
                'metric_id': 'pain',
                'value': 0,
                'method': 'Hasta bildirimi',
                'device': '',
              },
            ],
            'diagnosis': '',
            'shared_note': 'Örnek takip notu',
          },
        ],
      });
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: const EftrApp(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const ValueKey('care-tab-1')));
      await tester.tap(find.byKey(const ValueKey('care-tab-1')));
      await tester.pumpAndSettle();
      expect(find.text('Güncel hareket'), findsOneWidget);
      expect(find.text('Eski hareket'), findsOneWidget);
      await tester.ensureVisible(find.text('Uygulama sonrası ağrı'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final measurements = find.byKey(const ValueKey('care-tab-2'));
      await tester.ensureVisible(measurements);
      await tester.pumpAndSettle();
      await tester.tap(measurements);
      await tester.pumpAndSettle();
      expect(find.text('Hareket sırasında ağrı: 0 /10'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      state.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
