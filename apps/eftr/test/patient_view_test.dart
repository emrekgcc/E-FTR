import 'dart:convert';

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
  const patient = {
    'id': 'patient',
    'name': 'Kurmaca Hasta',
    'email': 'patient@example.com',
    'role': 'patient',
  };
  Json relationship(String id, String status) => {
    'id': id,
    'status': status,
    'clinic_id': 'clinic-$id',
    'clinic_name': 'Kurmaca Klinik $id',
    'patient_id': 'patient',
    'patient_name': patient['name'],
    'expert_id': 'expert-$id',
    'expert_name': 'Kurmaca Uzman $id',
    'specialty': 'physiotherapy',
    'current_exercise_count': 0,
  };
  http.Response jsonResponse(Object value) =>
      http.Response.bytes(utf8.encode(jsonEncode(value)), 200);

  testWidgets(
    'Patient sees pending and rejected requests and receives an approval alert',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var approved = false;
      List<Json> data() => [
        relationship('a', approved ? 'approved' : 'pending'),
        relationship('b', 'rejected'),
      ];
      final state =
          Workspace(
              Api(
                client: MockClient(
                  (request) async => jsonResponse(switch (request.url.path) {
                    '/v1/relationships' => data(),
                    '/v1/clinics' => [],
                    '/v1/auth/me' => patient,
                    _ => {},
                  }),
                ),
              ),
            )
            ..account = Account.fromJson(patient)
            ..relationships = data().map(Care.fromJson).toList();
      addTearDown(state.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(value: state, child: const EftrApp()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Onay bekliyor'), findsOneWidget);
      expect(find.text('Reddedildi'), findsOneWidget);
      expect(find.text('Kod ile katıl'), findsOneWidget);
      approved = true;
      await state.refresh();
      await tester.pumpAndSettle();
      expect(find.text('Katılım isteğiniz onaylandı.'), findsOneWidget);
      expect(find.text('Aktif takiplerim'), findsOneWidget);
      expect(find.text('Reddedildi'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Phone conversation keeps the composer accessible while the keyboard is open',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final care = {
        ...relationship('a', 'approved'),
        'messages': [
          for (var index = 0; index < 40; index++)
            {
              'id': 'm$index',
              'sender_id': 'expert-a',
              'body': 'Kurmaca mesaj $index',
              'created_at': '2026-12-19T10:00:00Z',
            },
        ],
      };
      final state =
          Workspace(
              Api(
                client: MockClient(
                  (request) async => jsonResponse(switch (request.url.path) {
                    '/v1/relationships' => [care],
                    '/v1/relationships/a' => care,
                    '/v1/clinics' => [],
                    '/v1/auth/me' => patient,
                    _ => {},
                  }),
                ),
              ),
            )
            ..account = Account.fromJson(patient)
            ..relationships = [Care.fromJson(care)];
      addTearDown(state.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(value: state, child: const EftrApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mesajlar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Konuşmayı aç'));
      await tester.pumpAndSettle();
      final input = find.byKey(const ValueKey('message-composer'));
      final messageTab = tester.getRect(
        find.byKey(const ValueKey('care-tab-3')),
      );
      expect(messageTab.left, greaterThanOrEqualTo(0));
      expect(messageTab.right, lessThanOrEqualTo(312));
      expect(find.text('Kurmaca mesaj 39'), findsOneWidget);
      expect(input, findsOneWidget);
      await tester.enterText(input, 'Kurmaca yanıt taslağı');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      await tester.pumpAndSettle();
      expect(tester.getRect(input).bottom, lessThanOrEqualTo(340));
      expect(find.text('Kurmaca yanıt taslağı'), findsOneWidget);
      expect(find.text('Gönder'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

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
