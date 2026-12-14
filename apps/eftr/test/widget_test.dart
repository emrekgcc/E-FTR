import 'dart:convert';
import 'package:eftr/data/api.dart';
import 'package:eftr/domain/models.dart';
import 'package:eftr/main.dart';
import 'package:eftr/state/workspace.dart';
import 'package:eftr/ui/care_screen.dart';
import 'package:eftr/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('Unified login fits phone and desktop without a role gate', (
    tester,
  ) async {
    for (final size in [const Size(360, 780), const Size(1280, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final state = Workspace(
        Api(client: MockClient((_) async => http.Response('{}', 500))),
      );
      await tester.pumpWidget(
        ChangeNotifierProvider.value(value: state, child: const EftrApp()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Giriş yap'), findsOneWidget);
      expect(find.text('Hasta hesabı oluştur'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      state.dispose();
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  test('Dates, zero and gaps survive domain mapping', () {
    final care = Care.fromJson({
      'assessments': [
        {
          'occurred_at': '2026-11-01T10:00:00Z',
          'values': [
            {'metric_id': 'pain', 'method': 'A', 'value': 0},
          ],
        },
        {
          'occurred_at': '2026-11-08T10:00:00Z',
          'values': [
            {'metric_id': 'pain', 'method': 'A', 'value': null},
          ],
        },
        {
          'occurred_at': '2026-11-20T10:00:00Z',
          'values': [
            {'metric_id': 'pain', 'method': 'B', 'value': 5},
          ],
        },
      ],
    });
    final series = measurementSeries(care, 'pain', 'A');
    expect(series.map((e) => e.value), [0.0, null]);
    expect(series.last.date.difference(series.first.date).inDays, 7);
    final program = Program.fromJson({
      'active': true,
      'starts_on': '2026-11-01',
      'ends_on': '2026-11-30',
      'weekdays': [1],
    });
    expect(program.scheduled(DateTime(2026, 11, 2)), isTrue);
    expect(program.scheduled(DateTime(2026, 11, 3)), isFalse);
    expect(program.scheduled(DateTime(2026, 12, 7)), isFalse);
  });

  testWidgets('Care views fit a phone with large text and an empty record', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    final state = Workspace(
      Api(client: MockClient((_) async => http.Response('[]', 200))),
    );
    state.account = const Account(
      id: 'p',
      name: 'Deniz Örnek',
      email: 'p@example.com',
      role: 'patient',
    );
    final care = Care.fromJson({
      'id': 'care',
      'clinic_id': 'clinic',
      'patient_id': 'p',
      'expert_id': 'e',
      'clinic_name': 'Denge Fizyoterapi',
      'patient_name': 'Deniz Örnek',
      'expert_name': 'Selin Örnek',
      'specialty': 'physiotherapy',
      'status': 'approved',
    });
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
            ).copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: Scaffold(body: CareScreen(care: care)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Ölçümler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ölçümler'));
    await tester.pumpAndSettle();
    expect(find.text('Henüz ölçüt tanımlanmamış.'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
    'Closed care keeps messages and files visible without write actions',
    (tester) async {
      await initializeDateFormatting('tr');
      var requests = 0;
      final state = Workspace(
        Api(
          client: MockClient((_) async {
            requests++;
            return http.Response('[]', 200);
          }),
        ),
      );
      state.account = const Account(
        id: 'patient',
        name: 'Örnek Hasta',
        email: 'p@example.com',
        role: 'patient',
      );
      final care = Care.fromJson({
        'id': 'care',
        'status': 'closed',
        'specialty': 'physiotherapy',
        'clinic_name': 'Örnek Klinik',
        'patient_name': 'Örnek Hasta',
        'patient_id': 'patient',
        'expert_name': 'Örnek Uzman',
        'expert_id': 'expert',
        'messages': [
          {
            'id': 'message',
            'sender_id': 'expert',
            'body': 'Geçmiş mesaj',
            'created_at': '2026-12-05T10:00:00Z',
          },
        ],
        'attachments': [
          {'id': 'file', 'filename': 'ornek.pdf', 'size': 1024},
        ],
      });
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: MaterialApp(
            home: Scaffold(body: CareScreen(care: care, initialTab: 3)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kapalı takip · Salt okunur'), findsOneWidget);
      expect(find.text('Geçmiş mesaj'), findsOneWidget);
      expect(find.text('Gönder'), findsNothing);
      final files = find.byKey(const ValueKey('care-tab-4'));
      await tester.ensureVisible(files);
      await tester.tap(files);
      await tester.pumpAndSettle();
      expect(find.text('ornek.pdf'), findsOneWidget);
      expect(find.text('Dosya ekle'), findsNothing);
      expect(find.text('Takibi yeniden aç'), findsNothing);
      expect(requests, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      state.dispose();
    },
  );

  test('Server errors are readable and remote HTTP is refused', () async {
    final api = Api(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'detail': 'Program değişti.'}),
          409,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    await expectLater(
      api.request('GET', '/test'),
      throwsA(isA<ApiFailure>().having((e) => e.status, 'status', 409)),
    );
    api.close();
    final insecure = Api(baseUrl: 'http://example.com');
    await expectLater(
      insecure.request('GET', '/test'),
      throwsA(isA<ApiFailure>()),
    );
    insecure.close();
  });
}
