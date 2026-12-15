import 'dart:convert';
import 'package:eftr/data/api.dart';
import 'package:eftr/domain/models.dart';
import 'package:eftr/main.dart';
import 'package:eftr/state/workspace.dart';
import 'package:eftr/ui/account_sessions_dialog.dart';
import 'package:eftr/ui/care_screen.dart';
import 'package:eftr/ui/clinic_team_screen.dart';
import 'package:eftr/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
    'Session dialog closes another device and keeps the current one',
    (tester) async {
      var revoked = false;
      final state = Workspace(
        Api(
          client: MockClient((request) async {
            if (request.method == 'DELETE') {
              expect(request.url.path, '/v1/auth/sessions/other');
              revoked = true;
              return http.Response('{"ok":true}', 200);
            }
            expect(request.url.path, '/v1/auth/sessions');
            return http.Response(
              jsonEncode([
                {
                  'id': 'current',
                  'current': true,
                  'platform': 'windows',
                  'expires_at': '2026-12-15T10:00:00Z',
                },
                if (!revoked)
                  {
                    'id': 'other',
                    'current': false,
                    'platform': 'android',
                    'expires_at': '2026-12-15T11:00:00Z',
                  },
              ]),
              200,
            );
          }),
        ),
      );
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showAccountSessions(context),
                  child: const Text('Oturumları göster'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Oturumları göster'));
      await tester.pumpAndSettle();
      expect(find.text('Windows'), findsOneWidget);
      expect(find.text('Android'), findsOneWidget);
      await tester.tap(find.byTooltip('Bu oturumu kapat'));
      await tester.pumpAndSettle();
      expect(revoked, isTrue);
      expect(find.text('Windows'), findsOneWidget);
      expect(find.text('Android'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      state.dispose();
    },
  );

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

  testWidgets(
    'Password recovery keeps sign-in optional and checks confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var requested = false;
      var changed = false;
      const email = 'kurmaca@example.com';
      const code = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
      const newPassword = 'KurmacaParola123';
      final state = Workspace(
        Api(
          client: MockClient((request) async {
            switch (request.url.path) {
              case '/v1/auth/email-actions':
                return http.Response('{"available":true}', 200);
              case '/v1/auth/password-reset/request':
                expect(jsonDecode(request.body), {'email': email});
                requested = true;
                return http.Response('{"ok":true}', 202);
              case '/v1/auth/password-reset/confirm':
                expect(jsonDecode(request.body), {
                  'code': code,
                  'password': newPassword,
                });
                changed = true;
                return http.Response('{"ok":true}', 200);
              default:
                fail('Unexpected request to ${request.url.path}');
            }
          }),
        ),
      );
      await tester.pumpWidget(
        ChangeNotifierProvider.value(value: state, child: const EftrApp()),
      );
      await tester.pumpAndSettle();
      final recovery = find.text('Parolamı unuttum');
      await tester.ensureVisible(recovery);
      await tester.tap(recovery);
      await tester.pumpAndSettle();

      final dialog = find.byType(AlertDialog);
      final fields = find.descendant(
        of: dialog,
        matching: find.byType(TextFormField),
      );
      await tester.enterText(fields.first, email);
      await tester.tap(find.text('Kod gönder'));
      await tester.pumpAndSettle();
      expect(requested, isTrue);
      await tester.enterText(fields.at(1), code);
      await tester.enterText(fields.at(2), newPassword);
      await tester.enterText(fields.at(3), 'KurmacaBaska123');
      await tester.tap(find.text('Parolayı değiştir'));
      await tester.pumpAndSettle();
      expect(changed, isFalse);
      expect(find.text('Parolalar eşleşmiyor.'), findsOneWidget);

      await tester.enterText(fields.at(3), newPassword);
      await tester.tap(find.text('Parolayı değiştir'));
      await tester.pumpAndSettle();
      expect(changed, isTrue);
      expect(state.account, isNull);
      expect(
        find.text('Parolanız değişti. Yeniden giriş yapın.'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      state.dispose();
    },
  );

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

  testWidgets('Patient can request a closed FTR archive with attachments', (
    tester,
  ) async {
    var requested = false;
    final state =
        Workspace(
            Api(
              client: MockClient((request) async {
                expect(request.url.path, '/v1/relationships/care/export');
                expect(request.method, 'POST');
                expect(jsonDecode(request.body), {'include_attachments': true});
                requested = true;
                return http.Response('{"detail":"Kurgu sinir hatasi."}', 413);
              }),
            ),
          )
          ..account = const Account(
            id: 'patient',
            name: 'Kurmaca Hasta',
            email: 'hasta@example.com',
            role: 'patient',
          );
    final care = Care.fromJson({
      'id': 'care',
      'clinic_id': 'clinic',
      'clinic_name': 'Kurmaca FTR',
      'patient_id': 'patient',
      'expert_id': 'expert',
      'patient_name': 'Kurmaca Hasta',
      'expert_name': 'Kurmaca Uzman',
      'specialty': 'physiotherapy',
      'status': 'closed',
    });
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(
          home: Scaffold(body: CareScreen(care: care)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Takibi dışa aktar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ek dosyaları dahil et'));
    await tester.tap(find.text('Arşivi hazırla'));
    await tester.pumpAndSettle();
    expect(requested, isTrue);
    expect(find.text('Kurgu sinir hatasi.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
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

  testWidgets('An expert accepts a clinic invite using the signed-in account', (
    tester,
  ) async {
    Json? sent;
    final state = Workspace(
      Api(
        client: MockClient((request) async {
          final response = switch (request.url.path) {
            '/v1/clinics/team/accept' => {
              'id': 'clinic',
              'name': 'Örnek Klinik',
            },
            '/v1/clinics' => [
              {
                'id': 'clinic',
                'name': 'Örnek Klinik',
                'specialty': 'physiotherapy',
                'is_owner': false,
              },
            ],
            '/v1/auth/me' => {
              'id': 'expert',
              'name': 'Örnek Uzman',
              'email': 'e@example.com',
              'role': 'expert',
            },
            _ => [],
          };
          if (request.method == 'POST') {
            expect(request.url.path, '/v1/clinics/team/accept');
            expect(request.headers['idempotency-key'], isNotEmpty);
            sent = Map<String, dynamic>.from(jsonDecode(request.body));
          }
          return http.Response(
            jsonEncode(response),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    );
    state.account = const Account(
      id: 'expert',
      name: 'Örnek Uzman',
      email: 'e@example.com',
      role: 'expert',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showExistingExpertInvite(context),
                child: const Text('Daveti aç'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Daveti aç'));
    await tester.pumpAndSettle();
    expect(find.textContaining('e@example.com'), findsOneWidget);
    const invitation = 'kurmaca-uzman-davet-kodu';
    await tester.enterText(find.byType(TextFormField), invitation);
    await tester.tap(find.text('Daveti kabul et'));
    await tester.pumpAndSettle();
    expect(sent, {'invitation': invitation});
    expect(state.account?.id, 'expert');
    expect(state.clinics.single['id'], 'clinic');
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('The clinic owner can revoke the currently listed invitation', (
    tester,
  ) async {
    await initializeDateFormatting('tr');
    const invitation = {
      'email': 'example-expert@example.com',
      'expires_at': '2026-12-17T10:00:00+00:00',
    };
    var revoked = false;
    final state = Workspace(
      Api(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/revoke')) {
            expect(request.method, 'POST');
            expect(jsonDecode(request.body), invitation);
            revoked = true;
          }
          final response = request.url.path.endsWith('/invitations') && !revoked
              ? [invitation]
              : [];
          return http.Response(jsonEncode(response), 200);
        }),
      ),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const MaterialApp(
          home: ClinicTeamScreen(
            clinic: {'id': 'clinic', 'name': 'Örnek Klinik', 'is_owner': true},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final revoke = find.byTooltip('Daveti iptal et');
    await tester.scrollUntilVisible(
      revoke,
      140,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(revoke);
    await tester.pumpAndSettle();
    expect(find.text('Davet iptal edilsin mi?'), findsOneWidget);
    await tester.tap(find.text('Daveti iptal et'));
    await tester.pumpAndSettle();
    expect(revoked, isTrue);
    expect(find.text(invitation['email']!), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('Clinic owner confirms a departure with a reason', (
    tester,
  ) async {
    const owner = Account(
      id: 'owner',
      name: 'Örnek Uzman',
      email: 'o@example.com',
      role: 'expert',
    );
    var removed = false;
    final state = Workspace(
      Api(
        client: MockClient((request) async {
          final Object result;
          if (request.url.path.endsWith('/team/remove')) {
            expect(jsonDecode(request.body), {
              'expert_id': 'member',
              'reason': 'Kurmaca ayrılık',
            });
            removed = true;
            result = {'ok': true};
          } else if (request.url.path.endsWith('/team') && !removed) {
            result = [
              {'id': 'member', 'name': 'Örnek Üye', 'email': 'm@example.com'},
            ];
          } else if (request.url.path == '/v1/auth/me') {
            result = {
              'id': owner.id,
              'name': owner.name,
              'email': owner.email,
              'role': owner.role,
            };
          } else {
            result = [];
          }
          return http.Response(
            jsonEncode(result),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    )..account = owner;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const MaterialApp(
          home: ClinicTeamScreen(
            clinic: {'id': 'clinic', 'name': 'Örnek Klinik', 'is_owner': true},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ekip üyeliğini kaldır'));
    await tester.pumpAndSettle();
    expect(removed, isFalse);
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      ),
      'Kurmaca ayrılık',
    );
    await tester.tap(
      find.widgetWithText(FilledButton, 'Ekip üyeliğini kaldır'),
    );
    await tester.pumpAndSettle();
    expect(removed, isTrue);
    expect(find.text('Örnek Üye'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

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
